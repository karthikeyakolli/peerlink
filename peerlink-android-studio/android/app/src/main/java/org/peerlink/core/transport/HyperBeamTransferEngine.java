package org.peerlink.core.transport;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.EOFException;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.SocketException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.channels.FileChannel;
import java.nio.charset.StandardCharsets;
import java.nio.file.AtomicMoveNotSupportedException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Deque;
import java.util.List;
import java.util.Objects;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.ThreadFactory;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.atomic.AtomicReference;
import java.util.concurrent.locks.ReentrantReadWriteLock;

import org.peerlink.core.transport.HyperBeamFrameCodec.Frame;
import org.peerlink.core.transport.HyperBeamFrameCodec.FrameType;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * Native Java/Android multi-stream HyperBeam transfer engine speaking PLHB/1.
 *
 * <p>Reuses {@link HyperBeamFrameCodec} for 16-byte big-endian framing and
 * {@link HyperBeamResumeBitmask} for crash-safe 1-bit-per-chunk resume tracking.
 * Received files are verified by full SHA-256 before atomic promotion from
 * {@code .part} to final path and are never auto-executed.
 */
public final class HyperBeamTransferEngine implements AutoCloseable {

    private static final Logger log = LoggerFactory.getLogger(HyperBeamTransferEngine.class);
    public static final int SOCKET_BUFFER_BYTES = 4 * 1024 * 1024;
    public static final long DEFAULT_STORAGE_RESERVE_BYTES = 64L * 1024L * 1024L;
    private static final String INSUFFICIENT_STORAGE_MESSAGE = "Insufficient storage space";
    private static final String SERVER_BUSY_MESSAGE = "Server busy";
    private static final int DEFAULT_CONNECT_TIMEOUT_MS = 10_000;
    private static final int DEFAULT_READ_TIMEOUT_MS = 30_000;
    private static final int IO_BUFFER_BYTES = 64 * 1024;
    private static final int DEFAULT_ACK_WINDOW_SIZE = 4;
    private static final int MAX_FILE_NAME_BYTES = 1024;
    private static final int MAX_SHA256_HEX_BYTES = 128;

    private final AtomicBoolean running = new AtomicBoolean(false);
    private final AtomicLong nonceCounter = new AtomicLong(1);
    private final AtomicReference<TransferSession> activeSession = new AtomicReference<>();
    private final Object sessionCreationLock = new Object();

    private volatile ServerSocket serverSocket;
    private volatile File saveDirectory;
    private volatile ExecutorService connectionPool;
    private volatile Thread acceptThread;

    @FunctionalInterface
    public interface ProgressListener {
        void onProgress(long bytesTransferred, long totalBytes, int chunksCompleted, int totalChunks);
    }

    public static final class TransferResult {
        private final String fileName;
        private final long fileSize;
        private final int totalChunks;
        private final int chunksSent;
        private final long bytesSent;
        private final String sha256Hex;
        private final int streamsUsed;

        public TransferResult(
                String fileName,
                long fileSize,
                int totalChunks,
                int chunksSent,
                long bytesSent,
                String sha256Hex,
                int streamsUsed) {
            this.fileName = fileName;
            this.fileSize = fileSize;
            this.totalChunks = totalChunks;
            this.chunksSent = chunksSent;
            this.bytesSent = bytesSent;
            this.sha256Hex = sha256Hex;
            this.streamsUsed = streamsUsed;
        }

        public String getFileName() {
            return fileName;
        }

        public long getFileSize() {
            return fileSize;
        }

        public int getTotalChunks() {
            return totalChunks;
        }

        public int getChunksSent() {
            return chunksSent;
        }

        public long getBytesSent() {
            return bytesSent;
        }

        public String getSha256Hex() {
            return sha256Hex;
        }

        public int getStreamsUsed() {
            return streamsUsed;
        }
    }

    private static final class PendingChunk {
        final int chunkIndex;
        final int length;

        PendingChunk(int chunkIndex, int length) {
            this.chunkIndex = chunkIndex;
            this.length = length;
        }
    }

    private static final class InsufficientStorageException extends IOException {
        InsufficientStorageException(String message) {
            super(message);
        }
    }

    private static final class TransferSession implements AutoCloseable {
        final String fileName;
        final File partFile;
        final File resumeFile;
        final File finalFile;
        final long fileSize;
        final int chunkSize;
        final int totalChunks;
        final String expectedSha256Hex;
        final HyperBeamResumeBitmask bitmask;
        final InetAddress ownerAddress;
        private final FileChannel fileChannel;
        private final ReentrantReadWriteLock channelLock = new ReentrantReadWriteLock();
        private final Object bitmaskLock = new Object();
        private volatile boolean closed = false;

        TransferSession(
                String fileName,
                File partFile,
                File resumeFile,
                File finalFile,
                long fileSize,
                int chunkSize,
                int totalChunks,
                String expectedSha256Hex,
                HyperBeamResumeBitmask bitmask,
                InetAddress ownerAddress) throws IOException {
            this.fileName = fileName;
            this.partFile = partFile;
            this.resumeFile = resumeFile;
            this.finalFile = finalFile;
            this.fileSize = fileSize;
            this.chunkSize = chunkSize;
            this.totalChunks = totalChunks;
            this.expectedSha256Hex = expectedSha256Hex;
            this.bitmask = bitmask;
            this.ownerAddress = ownerAddress;
            this.fileChannel = FileChannel.open(
                    partFile.toPath(),
                    StandardOpenOption.CREATE,
                    StandardOpenOption.READ,
                    StandardOpenOption.WRITE);
            if (bitmask.completedCount() == 0 && this.fileChannel.size() > fileSize) {
                this.fileChannel.truncate(fileSize);
            }
        }

        boolean isClosed() {
            return closed;
        }

        boolean isOwnedBy(InetAddress remoteAddress) {
            if (ownerAddress == null || remoteAddress == null) {
                return false;
            }
            return ownerAddress.equals(remoteAddress);
        }

        boolean writeChunk(int chunkIndex, byte[] data) throws IOException {
            if (chunkIndex < 0 || chunkIndex >= totalChunks) {
                return false;
            }
            long offset = (long) chunkIndex * chunkSize;
            long expectedLength = Math.min(chunkSize, fileSize - offset);
            if (offset < 0 || offset + data.length > fileSize || data.length != expectedLength) {
                return false;
            }

            // Read lock allows multiple worker threads to perform concurrent positional
            // FileChannel.write calls without blocking on a shared file pointer.
            channelLock.readLock().lock();
            try {
                if (closed) {
                    return false;
                }
                writeFullyPositional(fileChannel, ByteBuffer.wrap(data), offset);
            } finally {
                channelLock.readLock().unlock();
            }

            synchronized (bitmaskLock) {
                if (closed) {
                    return false;
                }
                byte[] updatedBits = bitmask.toBytes();
                int byteIndex = chunkIndex / 8;
                updatedBits[byteIndex] |= (byte) (1 << (chunkIndex % 8));
                persistResumeBitmask(resumeFile, updatedBits);
                bitmask.markComplete(chunkIndex);
            }
            return true;
        }

        byte[] bitmaskBytes() {
            synchronized (bitmaskLock) {
                return bitmask.toBytes();
            }
        }

        boolean verifyAndCommit() throws IOException {
            channelLock.writeLock().lock();
            try {
                if (closed) {
                    return false;
                }
                synchronized (bitmaskLock) {
                    if (!bitmask.isAllComplete()) {
                        return false;
                    }
                }
                try {
                    fileChannel.force(true);
                } finally {
                    closed = true;
                    fileChannel.close();
                }
            } finally {
                channelLock.writeLock().unlock();
            }

            if (partFile.length() != fileSize) {
                deleteFileQuietly(partFile);
                deleteResumeFileQuietly(resumeFile);
                return false;
            }
            String actualSha256 = computeSha256Hex(partFile);
            if (!actualSha256.equalsIgnoreCase(expectedSha256Hex)) {
                deleteFileQuietly(partFile);
                deleteResumeFileQuietly(resumeFile);
                return false;
            }

            moveAtomically(partFile.toPath(), finalFile.toPath());
            deleteResumeFileQuietly(resumeFile);
            return true;
        }

        private static void deleteFileQuietly(File file) {
            if (file != null && file.exists()) {
                //noinspection ResultOfMethodCallIgnored
                file.delete();
            }
        }

        private static void deleteResumeFileQuietly(File resumeFile) {
            if (resumeFile != null && resumeFile.exists()) {
                //noinspection ResultOfMethodCallIgnored
                resumeFile.delete();
            }
        }

        @Override
        public void close() {
            channelLock.writeLock().lock();
            try {
                if (!closed) {
                    closed = true;
                    try {
                        fileChannel.close();
                    } catch (IOException ignored) {
                    }
                }
            } finally {
                channelLock.writeLock().unlock();
            }
        }
    }

    /**
     * Sanitizes a remote-supplied file name by stripping any directory prefixes
     * and rejecting empty names, {@code .}, {@code ..}, null bytes, control chars,
     * and drive letters.
     */
    public static String sanitizeFileName(String raw) {
        if (raw == null) {
            throw new IllegalArgumentException("File name must not be null");
        }
        if (raw.indexOf('\0') >= 0) {
            throw new IllegalArgumentException("File name must not contain null bytes");
        }
        String normalized = raw.replace('\\', '/');
        int lastSlash = normalized.lastIndexOf('/');
        String base = (lastSlash >= 0) ? normalized.substring(lastSlash + 1) : normalized;
        if (base.isEmpty() || base.trim().isEmpty()) {
            throw new IllegalArgumentException("File name must not be empty");
        }
        if (".".equals(base) || "..".equals(base)) {
            throw new IllegalArgumentException("File name must not be '.' or '..'");
        }
        if (base.endsWith(".") || base.endsWith(" ")) {
            throw new IllegalArgumentException("File name must not end with '.' or space");
        }
        if (base.indexOf(':') >= 0) {
            throw new IllegalArgumentException("File name must not contain drive letter or ':'");
        }
        for (int i = 0; i < base.length(); i++) {
            char c = base.charAt(i);
            if (c < 0x20 || c == 0x7F || c == '<' || c == '>' || c == '"' || c == '|' || c == '?' || c == '*') {
                throw new IllegalArgumentException("File name contains forbidden character");
            }
        }
        int dotIndex = base.indexOf('.');
        String stem = (dotIndex >= 0) ? base.substring(0, dotIndex) : base;
        if (isWindowsReservedName(stem)) {
            throw new IllegalArgumentException("File name uses a reserved Windows device name: " + stem);
        }
        return base;
    }

    private static boolean isWindowsReservedName(String stem) {
        String upper = stem.toUpperCase(java.util.Locale.ROOT);
        switch (upper) {
            case "CON":
            case "PRN":
            case "AUX":
            case "NUL":
                return true;
            default:
                if (upper.length() == 4
                        && (upper.startsWith("COM") || upper.startsWith("LPT"))) {
                    char digit = upper.charAt(3);
                    return digit >= '1' && digit <= '9';
                }
                return false;
        }
    }

    /**
     * Checks whether {@code usableBytes} can accommodate {@code fileSize} while
     * preserving {@code reserveBytes} of free headroom.
     *
     * <p>Returns {@code true} if {@code usableBytes <= 0} (filesystem free space
     * is unavailable/unreported) so transfers are not falsely rejected on virtual
     * or restricted filesystems.
     */
    public static boolean hasSufficientSpace(long fileSize, long usableBytes, long reserveBytes) {
        if (fileSize < 0) {
            return false;
        }
        if (usableBytes <= 0) {
            return true;
        }
        long effectiveReserve = Math.max(0L, reserveBytes);
        if (usableBytes < effectiveReserve) {
            return false;
        }
        return fileSize <= (usableBytes - effectiveReserve);
    }

    /**
     * Checks whether {@code dir} has enough usable space for {@code fileSize}
     * plus {@code reserveBytes}.
     */
    public static boolean hasSufficientStorage(File dir, long fileSize, long reserveBytes) {
        if (dir == null) {
            return false;
        }
        return hasSufficientSpace(fileSize, dir.getUsableSpace(), reserveBytes);
    }

    /**
     * Starts the PLHB/1 TCP receiver server on {@code port} (supports {@code 0} for ephemeral).
     */
    public synchronized void startServer(int port, File saveDir) throws IOException {
        Objects.requireNonNull(saveDir, "saveDir must not be null");
        if (running.get()) {
            throw new IllegalStateException("HyperBeam server is already running");
        }
        if (!saveDir.exists() && !saveDir.mkdirs()) {
            throw new IOException("Failed to create save directory: " + saveDir.getAbsolutePath());
        }
        this.saveDirectory = saveDir.getCanonicalFile();

        ServerSocket ss = new ServerSocket();
        try {
            ss.setReuseAddress(true);
            ss.setReceiveBufferSize(SOCKET_BUFFER_BYTES);
        } catch (SocketException ignored) {
        }
        ss.bind(new InetSocketAddress("0.0.0.0", port));
        this.serverSocket = ss;

        int poolSize = Math.max(4, Runtime.getRuntime().availableProcessors() * 2);
        this.connectionPool = Executors.newFixedThreadPool(poolSize, newNamedDaemonFactory("HyperBeam-Server-Worker-"));
        this.running.set(true);

        Thread accepter = new Thread(this::acceptLoop, "HyperBeam-Server-Accept");
        accepter.setDaemon(true);
        this.acceptThread = accepter;
        accepter.start();
    }

    public int getBoundPort() {
        ServerSocket ss = this.serverSocket;
        return (ss != null && !ss.isClosed()) ? ss.getLocalPort() : -1;
    }

    public boolean isRunning() {
        return running.get();
    }

    public synchronized void stopServer() {
        running.set(false);

        ServerSocket ss = this.serverSocket;
        this.serverSocket = null;
        if (ss != null) {
            try {
                ss.close();
            } catch (IOException ignored) {
            }
        }

        TransferSession session = activeSession.getAndSet(null);
        if (session != null) {
            session.close();
        }

        ExecutorService pool = this.connectionPool;
        this.connectionPool = null;
        if (pool != null) {
            pool.shutdownNow();
            try {
                pool.awaitTermination(2, TimeUnit.SECONDS);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }

        Thread accepter = this.acceptThread;
        this.acceptThread = null;
        if (accepter != null && accepter != Thread.currentThread()) {
            try {
                accepter.join(1_000);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }
    }

    @Override
    public void close() {
        stopServer();
    }

    private void acceptLoop() {
        while (running.get()) {
            try {
                ServerSocket ss = this.serverSocket;
                if (ss == null || ss.isClosed()) {
                    break;
                }
                Socket socket = ss.accept();
                configureSocket(socket);
                ExecutorService pool = this.connectionPool;
                if (pool != null && !pool.isShutdown()) {
                    pool.submit(() -> handleConnection(socket));
                } else {
                    safeClose(socket);
                }
            } catch (SocketException e) {
                if (!running.get()) {
                    break;
                }
            } catch (IOException e) {
                if (!running.get()) {
                    break;
                }
            }
        }
    }

    private void handleConnection(Socket socket) {
        try (Socket s = socket;
             DataInputStream in = new DataInputStream(new BufferedInputStream(s.getInputStream(), IO_BUFFER_BYTES));
             DataOutputStream out = new DataOutputStream(new BufferedOutputStream(s.getOutputStream(), IO_BUFFER_BYTES))) {

            s.setSoTimeout(DEFAULT_READ_TIMEOUT_MS);
            final InetAddress remoteAddress = s.getInetAddress();

            while (running.get()) {
                Frame frame;
                try {
                    frame = readFrame(in);
                } catch (EOFException e) {
                    break;
                }

                switch (frame.getType()) {
                    case MANIFEST -> {
                        TransferSession session;
                        synchronized (sessionCreationLock) {
                            TransferSession existing = activeSession.get();
                            if (existing != null && !existing.isClosed()) {
                                byte[] reason = SERVER_BUSY_MESSAGE.getBytes(StandardCharsets.UTF_8);
                                writeFrame(out, new Frame(FrameType.CANCEL_FILE, nextNonce(), reason));
                                return;
                            }
                            try {
                                session = openOrResumeSession(frame.getPayload(), remoteAddress);
                            } catch (InsufficientStorageException e) {
                                byte[] reason = INSUFFICIENT_STORAGE_MESSAGE.getBytes(StandardCharsets.UTF_8);
                                writeFrame(out, new Frame(FrameType.CANCEL_FILE, nextNonce(), reason));
                                return;
                            }
                            activeSession.set(session);
                        }
                        byte[] acceptPayload = encodeAcceptPayload(session.totalChunks, session.bitmaskBytes());
                        writeFrame(out, new Frame(FrameType.ACCEPT, nextNonce(), acceptPayload));
                    }
                    case CHUNK_DATA -> {
                        TransferSession session = activeSession.get();
                        ByteBuffer buf = ByteBuffer.wrap(frame.getPayload()).order(ByteOrder.BIG_ENDIAN);
                        if (buf.remaining() < 4) {
                            writeFrame(out, new Frame(FrameType.CHUNK_ACK, nextNonce(), encodeChunkAckPayload(-1, false)));
                            break;
                        }
                        int chunkIndex = buf.getInt();
                        byte[] chunkBytes = new byte[buf.remaining()];
                        buf.get(chunkBytes);
                        boolean ok = false;
                        if (session != null && session.isOwnedBy(remoteAddress)) {
                            ok = session.writeChunk(chunkIndex, chunkBytes);
                        } else if (session != null) {
                            log.debug("Rejecting CHUNK_DATA from non-owner address {}", remoteAddress);
                        }
                        writeFrame(out, new Frame(FrameType.CHUNK_ACK, nextNonce(), encodeChunkAckPayload(chunkIndex, ok)));
                    }
                    case COMPLETE -> {
                        TransferSession session = activeSession.get();
                        boolean ok = false;
                        if (session != null && session.isOwnedBy(remoteAddress)) {
                            try {
                                ok = session.verifyAndCommit();
                            } finally {
                                activeSession.compareAndSet(session, null);
                                session.close();
                            }
                        } else if (session != null) {
                            log.debug("Rejecting COMPLETE from non-owner address {}", remoteAddress);
                        }
                        writeFrame(out, new Frame(FrameType.COMPLETE, nextNonce(), encodeCompletePayload(ok)));
                        return;
                    }
                    case HELLO -> writeFrame(out, new Frame(FrameType.HELLO, nextNonce(), frame.getPayload()));
                    case LINK_PROBE -> writeFrame(out, new Frame(FrameType.LINK_PROBE, nextNonce(), frame.getPayload()));
                    case CANCEL_FILE, CANCEL_ALL -> {
                        TransferSession session = activeSession.get();
                        if (session != null && session.isOwnedBy(remoteAddress)) {
                            if (activeSession.compareAndSet(session, null)) {
                                session.close();
                            }
                        } else if (session != null) {
                            log.debug("Ignoring {} from non-owner address {}", frame.getType(), remoteAddress);
                        }
                        return;
                    }
                    default -> {
                        // Ignore unexpected client-side frames safely.
                    }
                }
            }
        } catch (IOException | RuntimeException e) {
            log.debug("HyperBeam connection closed with error: {}", e.getMessage());
        }
    }

    private TransferSession openOrResumeSession(byte[] manifestPayload, InetAddress ownerAddress) throws IOException {
        ByteBuffer buf = ByteBuffer.wrap(manifestPayload).order(ByteOrder.BIG_ENDIAN);
        int nameLen = readBoundedLength(buf, MAX_FILE_NAME_BYTES, "nameLen");
        byte[] nameBytes = new byte[nameLen];
        buf.get(nameBytes);
        String safeName = sanitizeFileName(new String(nameBytes, StandardCharsets.UTF_8));

        if (buf.remaining() < 8 + 4 + 4 + 4) {
            throw new IOException("Truncated MANIFEST payload");
        }
        long fileSize = buf.getLong();
        int chunkSize = buf.getInt();
        int totalChunks = buf.getInt();
        int shaLen = readBoundedLength(buf, MAX_SHA256_HEX_BYTES, "sha256Len");
        byte[] shaBytes = new byte[shaLen];
        buf.get(shaBytes);
        String sha256Hex = new String(shaBytes, StandardCharsets.UTF_8);

        if (fileSize < 0) {
            throw new IOException("Negative fileSize in MANIFEST: " + fileSize);
        }
        if (chunkSize <= 0 || chunkSize > HyperBeamFrameCodec.MAX_PAYLOAD_BYTES - 4) {
            throw new IOException("Invalid chunkSize in MANIFEST: " + chunkSize);
        }
        int expectedChunks = computeTotalChunks(fileSize, chunkSize);
        if (totalChunks != expectedChunks) {
            throw new IOException("totalChunks mismatch: got " + totalChunks + ", expected " + expectedChunks);
        }

        File dir = this.saveDirectory;
        File finalFile = new File(dir, safeName).getCanonicalFile();
        File partFile = new File(dir, safeName + ".part").getCanonicalFile();
        File resumeFile = new File(dir, safeName + ".resume").getCanonicalFile();

        Path dirPath = dir.toPath();
        if (!finalFile.toPath().startsWith(dirPath)
                || !partFile.toPath().startsWith(dirPath)
                || !resumeFile.toPath().startsWith(dirPath)) {
            throw new SecurityException("Resolved path escapes save directory");
        }

        if (!hasSufficientStorage(dir, fileSize, DEFAULT_STORAGE_RESERVE_BYTES)) {
            throw new InsufficientStorageException(INSUFFICIENT_STORAGE_MESSAGE);
        }

        HyperBeamResumeBitmask bitmask = loadOrCreateBitmask(partFile, resumeFile, fileSize, totalChunks);
        return new TransferSession(safeName, partFile, resumeFile, finalFile, fileSize, chunkSize, totalChunks, sha256Hex, bitmask, ownerAddress);
    }

    /**
     * Sends {@code file} to a PLHB/1 HyperBeam server using up to {@code parallelStreams}
     * concurrent TCP data connections, skipping chunks already marked complete in {@code ACCEPT}.
     */
    public TransferResult sendFile(
            String host,
            int port,
            File file,
            int parallelStreams,
            ProgressListener listener) throws IOException {
        Objects.requireNonNull(host, "host must not be null");
        Objects.requireNonNull(file, "file must not be null");
        if (!file.isFile()) {
            throw new IOException("File does not exist or is not a regular file: " + file.getAbsolutePath());
        }

        String safeName = sanitizeFileName(file.getName());
        long fileSize = file.length();
        int chunkSize = HyperBeamFrameCodec.adaptiveChunkSize(fileSize);
        int totalChunks = computeTotalChunks(fileSize, chunkSize);
        String sha256Hex = computeSha256Hex(file);

        try (Socket controlSocket = openConfiguredSocket(host, port);
             DataInputStream controlIn = new DataInputStream(new BufferedInputStream(controlSocket.getInputStream(), IO_BUFFER_BYTES));
             DataOutputStream controlOut = new DataOutputStream(new BufferedOutputStream(controlSocket.getOutputStream(), IO_BUFFER_BYTES))) {

            byte[] manifestPayload = encodeManifestPayload(safeName, fileSize, chunkSize, totalChunks, sha256Hex);
            writeFrame(controlOut, new Frame(FrameType.MANIFEST, nextNonce(), manifestPayload));

            Frame acceptFrame = readFrame(controlIn);
            if (acceptFrame.getType() == FrameType.CANCEL_FILE) {
                String reason = new String(acceptFrame.getPayload(), StandardCharsets.UTF_8);
                throw new IOException("Transfer rejected by receiver: " + reason);
            }
            if (acceptFrame.getType() != FrameType.ACCEPT) {
                throw new IOException("Expected ACCEPT frame, got " + acceptFrame.getType());
            }
            HyperBeamResumeBitmask remoteBitmask = decodeAcceptPayload(acceptFrame.getPayload(), totalChunks);
            List<Integer> missing = remoteBitmask.missingChunks();

            long initialBytes = completedBytes(remoteBitmask, fileSize, chunkSize);
            AtomicLong bytesTransferred = new AtomicLong(initialBytes);
            AtomicInteger chunksCompleted = new AtomicInteger(remoteBitmask.completedCount());
            AtomicInteger chunksSent = new AtomicInteger(0);
            AtomicLong bytesSent = new AtomicLong(0);

            int streamsUsed = 0;
            if (!missing.isEmpty()) {
                streamsUsed = Math.max(1, Math.min(Math.max(1, parallelStreams), missing.size()));
                ConcurrentLinkedQueue<Integer> workQueue = new ConcurrentLinkedQueue<>(missing);
                AtomicReference<Throwable> firstError = new AtomicReference<>();

                ExecutorService workers = Executors.newFixedThreadPool(streamsUsed, newNamedDaemonFactory("HyperBeam-Client-Worker-"));
                List<Future<?>> futures = new ArrayList<>(streamsUsed);
                try (FileChannel sourceChannel = FileChannel.open(file.toPath(), StandardOpenOption.READ)) {
                    for (int w = 0; w < streamsUsed; w++) {
                        futures.add(workers.submit(() -> {
                            try (Socket workerSocket = openConfiguredSocket(host, port);
                                 DataInputStream win = new DataInputStream(new BufferedInputStream(workerSocket.getInputStream(), IO_BUFFER_BYTES));
                                 DataOutputStream wout = new DataOutputStream(new BufferedOutputStream(workerSocket.getOutputStream(), IO_BUFFER_BYTES))) {

                                sendChunksWithSlidingWindow(
                                        sourceChannel,
                                        fileSize,
                                        chunkSize,
                                        totalChunks,
                                        workQueue,
                                        wout,
                                        win,
                                        DEFAULT_ACK_WINDOW_SIZE,
                                        firstError,
                                        chunksSent,
                                        bytesSent,
                                        bytesTransferred,
                                        chunksCompleted,
                                        listener);
                            } catch (Throwable t) {
                                firstError.compareAndSet(null, t);
                                workers.shutdownNow();
                            }
                        }));
                    }

                    for (Future<?> f : futures) {
                        try {
                            f.get();
                        } catch (InterruptedException e) {
                            Thread.currentThread().interrupt();
                            throw new IOException("Interrupted waiting for HyperBeam worker", e);
                        } catch (ExecutionException e) {
                            firstError.compareAndSet(null, e.getCause());
                        }
                    }
                } finally {
                    workers.shutdownNow();
                }

                Throwable err = firstError.get();
                if (err != null) {
                    if (err instanceof IOException ioe) {
                        throw ioe;
                    }
                    throw new IOException("HyperBeam multi-stream transfer failed", err);
                }
            } else if (listener != null) {
                listener.onProgress(fileSize, fileSize, totalChunks, totalChunks);
            }

            writeFrame(controlOut, new Frame(FrameType.COMPLETE, nextNonce(), new byte[0]));
            Frame completeAck = readFrame(controlIn);
            if (completeAck.getType() != FrameType.COMPLETE || completeAck.getPayloadLength() < 1 || completeAck.getPayload()[0] != 1) {
                throw new IOException("Receiver rejected COMPLETE verification");
            }

            return new TransferResult(safeName, fileSize, totalChunks, chunksSent.get(), bytesSent.get(), sha256Hex, streamsUsed);
        }
    }

    private void sendChunksWithSlidingWindow(
            FileChannel sourceChannel,
            long fileSize,
            int chunkSize,
            int totalChunks,
            ConcurrentLinkedQueue<Integer> workQueue,
            DataOutputStream wout,
            DataInputStream win,
            int windowSize,
            AtomicReference<Throwable> firstError,
            AtomicInteger chunksSent,
            AtomicLong bytesSent,
            AtomicLong bytesTransferred,
            AtomicInteger chunksCompleted,
            ProgressListener listener) throws IOException {
        int maxInFlight = Math.max(1, windowSize);
        Deque<PendingChunk> inFlight = new ArrayDeque<>(maxInFlight);

        while (firstError.get() == null) {
            while (inFlight.size() < maxInFlight && firstError.get() == null) {
                Integer chunkIndex = workQueue.poll();
                if (chunkIndex == null) {
                    break;
                }
                long offset = (long) chunkIndex * chunkSize;
                int len = (int) Math.min(chunkSize, fileSize - offset);
                byte[] chunkData = new byte[len];
                readFullyPositional(sourceChannel, ByteBuffer.wrap(chunkData), offset);

                byte[] payload = encodeChunkDataPayload(chunkIndex, chunkData);
                byte[] encoded = new Frame(FrameType.CHUNK_DATA, nextNonce(), payload).encode();
                wout.write(encoded);
                inFlight.addLast(new PendingChunk(chunkIndex, len));
            }

            if (inFlight.isEmpty()) {
                break;
            }
            wout.flush();

            PendingChunk pending = inFlight.removeFirst();
            awaitChunkAck(win, pending.chunkIndex);

            chunksSent.incrementAndGet();
            bytesSent.addAndGet(pending.length);
            long totalDone = bytesTransferred.addAndGet(pending.length);
            int doneChunks = chunksCompleted.incrementAndGet();
            if (listener != null) {
                listener.onProgress(totalDone, fileSize, doneChunks, totalChunks);
            }
        }
    }

    private static void awaitChunkAck(DataInputStream win, int expectedChunkIndex) throws IOException {
        Frame ack = readFrame(win);
        if (ack.getType() != FrameType.CHUNK_ACK) {
            throw new IOException("Expected CHUNK_ACK, got " + ack.getType());
        }
        ByteBuffer ackBuf = ByteBuffer.wrap(ack.getPayload()).order(ByteOrder.BIG_ENDIAN);
        if (ackBuf.remaining() < 5) {
            throw new IOException("Truncated CHUNK_ACK payload");
        }
        int ackIndex = ackBuf.getInt();
        byte ackOk = ackBuf.get();
        if (ackIndex != expectedChunkIndex || ackOk != 1) {
            throw new IOException("CHUNK_ACK failed for chunk " + expectedChunkIndex + " (ackIndex=" + ackIndex + ", ok=" + ackOk + ")");
        }
    }

    private static void writeFullyPositional(FileChannel channel, ByteBuffer buffer, long offset) throws IOException {
        long position = offset;
        while (buffer.hasRemaining()) {
            int written = channel.write(buffer, position);
            if (written < 0) {
                throw new IOException("Unexpected EOF during positional FileChannel write at offset " + position);
            }
            position += written;
        }
    }

    private static void readFullyPositional(FileChannel channel, ByteBuffer buffer, long offset) throws IOException {
        long position = offset;
        while (buffer.hasRemaining()) {
            int read = channel.read(buffer, position);
            if (read < 0) {
                throw new EOFException("Unexpected EOF during positional FileChannel read at offset " + position);
            }
            position += read;
        }
    }

    private long nextNonce() {
        return nonceCounter.getAndIncrement();
    }

    private static Socket openConfiguredSocket(String host, int port) throws IOException {
        Socket socket = new Socket();
        configureSocket(socket);
        socket.connect(new InetSocketAddress(host, port), DEFAULT_CONNECT_TIMEOUT_MS);
        socket.setSoTimeout(DEFAULT_READ_TIMEOUT_MS);
        return socket;
    }

    private static void configureSocket(Socket socket) {
        try {
            socket.setTcpNoDelay(true);
        } catch (SocketException ignored) {
        }
        try {
            socket.setSendBufferSize(SOCKET_BUFFER_BYTES);
        } catch (SocketException ignored) {
        }
        try {
            socket.setReceiveBufferSize(SOCKET_BUFFER_BYTES);
        } catch (SocketException ignored) {
        }
    }

    private static void writeFrame(DataOutputStream out, Frame frame) throws IOException {
        byte[] encoded = frame.encode();
        out.write(encoded);
        out.flush();
    }

    private static Frame readFrame(DataInputStream in) throws IOException {
        byte[] header = new byte[HyperBeamFrameCodec.HEADER_SIZE];
        in.readFully(header);
        ByteBuffer hb = ByteBuffer.wrap(header).order(ByteOrder.BIG_ENDIAN);
        long payloadLength = Integer.toUnsignedLong(hb.getInt(4));
        if (payloadLength > HyperBeamFrameCodec.MAX_PAYLOAD_BYTES) {
            throw new IOException("PLHB/1 payload exceeds MAX_PAYLOAD_BYTES: " + payloadLength);
        }
        byte[] fullFrame = new byte[HyperBeamFrameCodec.HEADER_SIZE + (int) payloadLength];
        System.arraycopy(header, 0, fullFrame, 0, HyperBeamFrameCodec.HEADER_SIZE);
        if (payloadLength > 0) {
            in.readFully(fullFrame, HyperBeamFrameCodec.HEADER_SIZE, (int) payloadLength);
        }
        return Frame.decode(fullFrame);
    }

    private static byte[] encodeManifestPayload(
            String fileName,
            long fileSize,
            int chunkSize,
            int totalChunks,
            String sha256Hex) {
        byte[] nameBytes = fileName.getBytes(StandardCharsets.UTF_8);
        byte[] shaBytes = sha256Hex.getBytes(StandardCharsets.UTF_8);
        ByteBuffer buf = ByteBuffer.allocate(4 + nameBytes.length + 8 + 4 + 4 + 4 + shaBytes.length)
                .order(ByteOrder.BIG_ENDIAN);
        buf.putInt(nameBytes.length);
        buf.put(nameBytes);
        buf.putLong(fileSize);
        buf.putInt(chunkSize);
        buf.putInt(totalChunks);
        buf.putInt(shaBytes.length);
        buf.put(shaBytes);
        return buf.array();
    }

    private static byte[] encodeAcceptPayload(int totalChunks, byte[] bitmaskBytes) {
        ByteBuffer buf = ByteBuffer.allocate(4 + bitmaskBytes.length).order(ByteOrder.BIG_ENDIAN);
        buf.putInt(totalChunks);
        buf.put(bitmaskBytes);
        return buf.array();
    }

    private static HyperBeamResumeBitmask decodeAcceptPayload(byte[] payload, int expectedChunks) throws IOException {
        ByteBuffer buf = ByteBuffer.wrap(payload).order(ByteOrder.BIG_ENDIAN);
        if (buf.remaining() < 4) {
            throw new IOException("Truncated ACCEPT payload");
        }
        int totalChunks = buf.getInt();
        if (totalChunks != expectedChunks) {
            throw new IOException("ACCEPT totalChunks mismatch: got " + totalChunks + ", expected " + expectedChunks);
        }
        byte[] bits = new byte[buf.remaining()];
        buf.get(bits);
        return HyperBeamResumeBitmask.fromBytes(totalChunks, bits);
    }

    private static byte[] encodeChunkDataPayload(int chunkIndex, byte[] chunkBytes) {
        ByteBuffer buf = ByteBuffer.allocate(4 + chunkBytes.length).order(ByteOrder.BIG_ENDIAN);
        buf.putInt(chunkIndex);
        buf.put(chunkBytes);
        return buf.array();
    }

    private static byte[] encodeChunkAckPayload(int chunkIndex, boolean ok) {
        ByteBuffer buf = ByteBuffer.allocate(5).order(ByteOrder.BIG_ENDIAN);
        buf.putInt(chunkIndex);
        buf.put((byte) (ok ? 1 : 0));
        return buf.array();
    }

    private static byte[] encodeCompletePayload(boolean ok) {
        return new byte[]{(byte) (ok ? 1 : 0)};
    }

    private static int readBoundedLength(ByteBuffer buf, int maxLen, String fieldName) throws IOException {
        if (buf.remaining() < 4) {
            throw new IOException("Truncated " + fieldName);
        }
        int len = buf.getInt();
        if (len < 0 || len > maxLen || len > buf.remaining()) {
            throw new IOException("Invalid " + fieldName + ": " + len);
        }
        return len;
    }

    private static int computeTotalChunks(long fileSize, int chunkSize) throws IOException {
        if (fileSize == 0) {
            return 0;
        }
        long chunks = (fileSize - 1L) / chunkSize + 1L;
        if (chunks > Integer.MAX_VALUE) {
            throw new IOException("File requires too many chunks: " + chunks);
        }
        return (int) chunks;
    }

    private static long completedBytes(HyperBeamResumeBitmask bitmask, long fileSize, int chunkSize) {
        long total = 0;
        int n = bitmask.getTotalChunks();
        for (int i = 0; i < n; i++) {
            if (bitmask.isComplete(i)) {
                long offset = (long) i * chunkSize;
                total += Math.min(chunkSize, fileSize - offset);
            }
        }
        return total;
    }

    private static HyperBeamResumeBitmask loadOrCreateBitmask(
            File partFile,
            File resumeFile,
            long fileSize,
            int totalChunks) {
        int expectedBytes = (int) (((long) totalChunks + 7L) / 8L);
        if (partFile.exists()
                && partFile.length() <= fileSize
                && resumeFile.exists()
                && resumeFile.length() >= expectedBytes) {
            try {
                byte[] bits = Files.readAllBytes(resumeFile.toPath());
                return HyperBeamResumeBitmask.fromBytes(totalChunks, bits);
            } catch (IOException | IllegalArgumentException ignored) {
                // Corrupt resume metadata; fall back to clean bitmask.
            }
        }
        return new HyperBeamResumeBitmask(totalChunks);
    }

    private static void persistResumeBitmask(File resumeFile, byte[] bits) throws IOException {
        File tmpFile = new File(resumeFile.getParentFile(), resumeFile.getName() + ".tmp");
        try {
            try (FileOutputStream fos = new FileOutputStream(tmpFile, false)) {
                fos.write(bits);
                fos.flush();
                fos.getFD().sync();
            }
            moveAtomically(tmpFile.toPath(), resumeFile.toPath());
        } catch (IOException e) {
            if (tmpFile.exists()) {
                //noinspection ResultOfMethodCallIgnored
                tmpFile.delete();
            }
            throw e;
        }
    }

    private static void moveAtomically(Path source, Path target) throws IOException {
        try {
            Files.move(source, target, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
        } catch (AtomicMoveNotSupportedException e) {
            Files.move(source, target, StandardCopyOption.REPLACE_EXISTING);
        }
    }

    public static String computeSha256Hex(File file) throws IOException {
        MessageDigest digest;
        try {
            digest = MessageDigest.getInstance("SHA-256");
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 unavailable", e);
        }
        byte[] buffer = new byte[IO_BUFFER_BYTES];
        try (FileInputStream fis = new FileInputStream(file)) {
            int read;
            while ((read = fis.read(buffer)) != -1) {
                digest.update(buffer, 0, read);
            }
        }
        byte[] hash = digest.digest();
        char[] hex = new char[hash.length * 2];
        final char[] digits = "0123456789abcdef".toCharArray();
        for (int i = 0; i < hash.length; i++) {
            int v = hash[i] & 0xFF;
            hex[i * 2] = digits[v >>> 4];
            hex[i * 2 + 1] = digits[v & 0x0F];
        }
        return new String(hex);
    }

    /**
     * Runs a quick HKDF-SHA256 + AES-256-GCM round-trip and tamper-rejection sanity check.
     */
    public static boolean isCryptoReady() {
        byte[] ikm = "PLHB/1-self-test-ikm".getBytes(StandardCharsets.UTF_8);
        byte[] salt = new byte[]{
                0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08,
                0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F, 0x10
        };
        byte[] info = "peerlink-hb-v1".getBytes(StandardCharsets.UTF_8);
        byte[] aad = new byte[]{'P', 'L', 'H', 'B', 0x01};
        byte[] plaintext = "HyperBeam-GCM-OK".getBytes(StandardCharsets.UTF_8);
        byte[] key = null;
        byte[] decrypted = null;
        try {
            key = HyperBeamCrypto.deriveSubkey(ikm, salt, info);
            byte[] nonce = HyperBeamCrypto.deriveNonce(1L, 1L);
            byte[] ciphertext = HyperBeamCrypto.encrypt(key, nonce, plaintext, aad);
            decrypted = HyperBeamCrypto.decrypt(key, nonce, ciphertext, aad);
            if (!Arrays.equals(plaintext, decrypted)) {
                return false;
            }
            ciphertext[0] ^= 0x01;
            try {
                HyperBeamCrypto.decrypt(key, nonce, ciphertext, aad);
                return false;
            } catch (GeneralSecurityException expected) {
                return true;
            }
        } catch (GeneralSecurityException | RuntimeException e) {
            log.warn("HyperBeam crypto self-test failed", e);
            return false;
        } finally {
            if (key != null) {
                Arrays.fill(key, (byte) 0);
            }
            if (decrypted != null) {
                Arrays.fill(decrypted, (byte) 0);
            }
        }
    }

    private static ThreadFactory newNamedDaemonFactory(String prefix) {
        AtomicInteger idx = new AtomicInteger(1);
        return r -> {
            Thread t = new Thread(r, prefix + idx.getAndIncrement());
            t.setDaemon(true);
            return t;
        };
    }

    private static void safeClose(Socket socket) {
        if (socket != null) {
            try {
                socket.close();
            } catch (IOException ignored) {
            }
        }
    }
}
