package org.peerlink.app;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.net.Socket;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Random;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;

import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;
import org.peerlink.core.transport.HyperBeamFrameCodec;
import org.peerlink.core.transport.HyperBeamFrameCodec.Frame;
import org.peerlink.core.transport.HyperBeamFrameCodec.FrameType;
import org.peerlink.core.transport.HyperBeamResumeBitmask;
import org.peerlink.core.transport.HyperBeamTransferEngine;
import org.peerlink.core.transport.HyperBeamTransferEngine.TransferResult;

/**
 * Live TCP loopback tests for {@link HyperBeamTransferEngine}.
 */
public class HyperBeamTransferEngineTest {

    @Rule
    public TemporaryFolder tempFolder = new TemporaryFolder();

    @Test
    public void multiStreamLoopbackTransferMatchesExactBytesAndCleansArtifacts() throws Exception {
        int fileSize = 1_258_291; // ~1.2 MB (5 chunks of 256 KB)
        File sourceFile = createPseudoRandomFile("payload_1_2mb.bin", fileSize, 0x504C4842L);
        File receiveDir = tempFolder.newFolder("rx_multi");

        String expectedSha256 = HyperBeamTransferEngine.computeSha256Hex(sourceFile);
        AtomicLong lastReportedBytes = new AtomicLong(0);
        AtomicInteger callbacks = new AtomicInteger(0);

        try (HyperBeamTransferEngine engine = new HyperBeamTransferEngine()) {
            engine.startServer(0, receiveDir);
            int port = engine.getBoundPort();
            assertTrue("Expected ephemeral bound port > 0", port > 0);

            TransferResult result = engine.sendFile(
                    "127.0.0.1",
                    port,
                    sourceFile,
                    4,
                    (bytesDone, totalBytes, chunksDone, totalChunks) -> {
                        assertEquals(fileSize, totalBytes);
                        lastReportedBytes.set(bytesDone);
                        callbacks.incrementAndGet();
                    });

            assertEquals(5, result.getTotalChunks());
            assertEquals(5, result.getChunksSent());
            assertEquals(fileSize, result.getBytesSent());
            assertEquals(4, result.getStreamsUsed());
            assertEquals(expectedSha256, result.getSha256Hex());
            assertEquals(fileSize, lastReportedBytes.get());
            assertTrue("Expected progress callbacks", callbacks.get() > 0);

            File receivedFile = new File(receiveDir, sourceFile.getName());
            File partFile = new File(receiveDir, sourceFile.getName() + ".part");
            File resumeFile = new File(receiveDir, sourceFile.getName() + ".resume");

            assertTrue("Received file should exist", receivedFile.exists());
            assertFalse(".part file should be cleaned up", partFile.exists());
            assertFalse(".resume file should be cleaned up", resumeFile.exists());

            assertEquals(expectedSha256, HyperBeamTransferEngine.computeSha256Hex(receivedFile));
            assertArrayEquals(Files.readAllBytes(sourceFile.toPath()), Files.readAllBytes(receivedFile.toPath()));
        }
    }

    @Test
    public void resumeSkipsPreCompletedChunksAndVerifiesFullSha256() throws Exception {
        int fileSize = 1_258_291; // ~1.2 MB (5 chunks of 256 KB)
        int chunkSize = HyperBeamFrameCodec.adaptiveChunkSize(fileSize);
        int totalChunks = (fileSize + chunkSize - 1) / chunkSize;
        assertEquals(5, totalChunks);

        File sourceFile = createPseudoRandomFile("resume_test.bin", fileSize, 0x1337C0DEL);
        byte[] allBytes = Files.readAllBytes(sourceFile.toPath());
        String expectedSha256 = HyperBeamTransferEngine.computeSha256Hex(sourceFile);

        File receiveDir = tempFolder.newFolder("rx_resume");
        File partFile = new File(receiveDir, sourceFile.getName() + ".part");
        File resumeFile = new File(receiveDir, sourceFile.getName() + ".resume");

        // Pre-populate first 2 chunks into .part and mark chunks 0 and 1 complete in .resume
        try (FileOutputStream fos = new FileOutputStream(partFile)) {
            fos.write(allBytes, 0, chunkSize * 2);
        }
        HyperBeamResumeBitmask bitmask = new HyperBeamResumeBitmask(totalChunks);
        bitmask.markComplete(0);
        bitmask.markComplete(1);
        Files.write(resumeFile.toPath(), bitmask.toBytes());

        try (HyperBeamTransferEngine engine = new HyperBeamTransferEngine()) {
            engine.startServer(0, receiveDir);
            int port = engine.getBoundPort();

            TransferResult result = engine.sendFile("127.0.0.1", port, sourceFile, 4, null);

            assertEquals(totalChunks, result.getTotalChunks());
            assertTrue("Expected fewer chunks sent on resume: sent=" + result.getChunksSent(),
                    result.getChunksSent() < result.getTotalChunks());
            assertEquals(3, result.getChunksSent());
            assertEquals(fileSize - (chunkSize * 2L), result.getBytesSent());

            File receivedFile = new File(receiveDir, sourceFile.getName());
            assertTrue("Received file should exist after resume", receivedFile.exists());
            assertFalse(".part file should be cleaned up", partFile.exists());
            assertFalse(".resume file should be cleaned up", resumeFile.exists());
            assertEquals(expectedSha256, HyperBeamTransferEngine.computeSha256Hex(receivedFile));
            assertArrayEquals(allBytes, Files.readAllBytes(receivedFile.toPath()));
        }
    }

    @Test
    public void sanitizeFileNameStripsTraversalAndRejectsUnsafeInputs() {
        assertEquals("evil.exe", HyperBeamTransferEngine.sanitizeFileName("../../Windows/System32/evil.exe"));
        assertEquals("report.pdf", HyperBeamTransferEngine.sanitizeFileName("C:\\Users\\Alice\\report.pdf"));
        assertEquals("safe.bin", HyperBeamTransferEngine.sanitizeFileName("safe.bin"));

        String[] rejected = {"", "   ", ".", "..", "a/b/..", "a/b/.", "a/b/", "bad\0name.bin", "C:", "C:evil.exe"};
        for (String input : rejected) {
            try {
                String out = HyperBeamTransferEngine.sanitizeFileName(input);
                fail("Expected IllegalArgumentException for input '" + input + "', got '" + out + "'");
            } catch (IllegalArgumentException expected) {
                // Expected rejection
            }
        }
    }

    @Test
    public void sha256MismatchRejectsCommitAndDoesNotRenamePartFile() throws Exception {
        int fileSize = 600_000; // 3 chunks of 256 KB
        int chunkSize = HyperBeamFrameCodec.adaptiveChunkSize(fileSize);
        int totalChunks = (fileSize + chunkSize - 1) / chunkSize;
        File sourceFile = createPseudoRandomFile("corrupt_manifest.bin", fileSize, 0xBAD5A25L);
        byte[] allBytes = Files.readAllBytes(sourceFile.toPath());
        String wrongSha256 = "0".repeat(64);
        assertFalse(wrongSha256.equalsIgnoreCase(HyperBeamTransferEngine.computeSha256Hex(sourceFile)));

        File receiveDir = tempFolder.newFolder("rx_sha_mismatch");
        File finalFile = new File(receiveDir, sourceFile.getName());
        File partFile = new File(receiveDir, sourceFile.getName() + ".part");

        try (HyperBeamTransferEngine engine = new HyperBeamTransferEngine()) {
            engine.startServer(0, receiveDir);
            int port = engine.getBoundPort();

            try (Socket socket = new Socket("127.0.0.1", port);
                 DataInputStream in = new DataInputStream(new BufferedInputStream(socket.getInputStream()));
                 DataOutputStream out = new DataOutputStream(new BufferedOutputStream(socket.getOutputStream()))) {

                long nonce = 1;
                byte[] manifest = encodeManifest(sourceFile.getName(), fileSize, chunkSize, totalChunks, wrongSha256);
                writeTestFrame(out, new Frame(FrameType.MANIFEST, nonce++, manifest));

                Frame accept = readTestFrame(in);
                assertEquals(FrameType.ACCEPT, accept.getType());

                for (int i = 0; i < totalChunks; i++) {
                    int offset = i * chunkSize;
                    int len = Math.min(chunkSize, fileSize - offset);
                    ByteBuffer chunkBuf = ByteBuffer.allocate(4 + len).order(ByteOrder.BIG_ENDIAN);
                    chunkBuf.putInt(i);
                    chunkBuf.put(allBytes, offset, len);
                    writeTestFrame(out, new Frame(FrameType.CHUNK_DATA, nonce++, chunkBuf.array()));

                    Frame ack = readTestFrame(in);
                    assertEquals(FrameType.CHUNK_ACK, ack.getType());
                    ByteBuffer ackBuf = ByteBuffer.wrap(ack.getPayload()).order(ByteOrder.BIG_ENDIAN);
                    assertEquals(i, ackBuf.getInt());
                    assertEquals(1, ackBuf.get());
                }

                writeTestFrame(out, new Frame(FrameType.COMPLETE, nonce++, new byte[0]));
                Frame completeAck = readTestFrame(in);
                assertEquals(FrameType.COMPLETE, completeAck.getType());
                assertTrue("Expected COMPLETE response payload", completeAck.getPayloadLength() >= 1);
                assertEquals("Server must reject commit on SHA-256 mismatch", 0, completeAck.getPayload()[0]);
            }

            assertFalse("Final file must NOT exist after SHA-256 mismatch", finalFile.exists());
            assertTrue(".part file must remain on disk after rejected commit", partFile.exists());
        }
    }

    @Test
    public void hasSufficientSpaceHandlesReserveBoundariesAndEdgeCases() {
        long reserve = HyperBeamTransferEngine.DEFAULT_STORAGE_RESERVE_BYTES;
        assertEquals(64L * 1024L * 1024L, reserve);

        // Zero reserve
        assertTrue(HyperBeamTransferEngine.hasSufficientSpace(1024L, 1024L, 0L));
        assertFalse(HyperBeamTransferEngine.hasSufficientSpace(1025L, 1024L, 0L));

        // With reserve
        assertTrue(HyperBeamTransferEngine.hasSufficientSpace(100L, 100L + reserve, reserve));
        assertFalse(HyperBeamTransferEngine.hasSufficientSpace(101L, 100L + reserve, reserve));
        assertFalse(HyperBeamTransferEngine.hasSufficientSpace(1L, reserve - 1L, reserve));

        // Unknown / unreported usable space should not falsely reject
        assertTrue(HyperBeamTransferEngine.hasSufficientSpace(Long.MAX_VALUE, 0L, reserve));
        assertTrue(HyperBeamTransferEngine.hasSufficientSpace(1024L, -1L, reserve));

        // Negative fileSize rejected
        assertFalse(HyperBeamTransferEngine.hasSufficientSpace(-1L, 10_000L, 0L));

        // Negative reserve clamped to 0
        assertTrue(HyperBeamTransferEngine.hasSufficientSpace(500L, 500L, -100L));
        assertFalse(HyperBeamTransferEngine.hasSufficientSpace(501L, 500L, -100L));
    }

    @Test
    public void manifestExceedingUsableSpaceReturnsCancelFileWithoutCreatingPartFile() throws Exception {
        File receiveDir = tempFolder.newFolder("rx_disk_full");
        long usable = receiveDir.getUsableSpace();
        if (usable <= 0L) {
            return; // Usable space unreported on this filesystem
        }

        long oversizedBytes = usable + 1L;
        int chunkSize = HyperBeamFrameCodec.adaptiveChunkSize(oversizedBytes);
        int totalChunks = (int) ((oversizedBytes + chunkSize - 1L) / chunkSize);
        String fileName = "too_big.bin";
        String sha256Hex = "a".repeat(64);
        File partFile = new File(receiveDir, fileName + ".part");

        try (HyperBeamTransferEngine engine = new HyperBeamTransferEngine()) {
            engine.startServer(0, receiveDir);
            int port = engine.getBoundPort();

            try (Socket socket = new Socket("127.0.0.1", port);
                 DataInputStream in = new DataInputStream(new BufferedInputStream(socket.getInputStream()));
                 DataOutputStream out = new DataOutputStream(new BufferedOutputStream(socket.getOutputStream()))) {

                byte[] manifest = encodeManifest(fileName, oversizedBytes, chunkSize, totalChunks, sha256Hex);
                writeTestFrame(out, new Frame(FrameType.MANIFEST, 1L, manifest));

                Frame response = readTestFrame(in);
                assertEquals(FrameType.CANCEL_FILE, response.getType());
                assertEquals(
                        "Insufficient storage space",
                        new String(response.getPayload(), StandardCharsets.UTF_8));
            }

            assertFalse(".part file must NOT be created when storage is insufficient", partFile.exists());
        }
    }

    private static byte[] encodeManifest(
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

    private static void writeTestFrame(DataOutputStream out, Frame frame) throws IOException {
        out.write(frame.encode());
        out.flush();
    }

    private static Frame readTestFrame(DataInputStream in) throws IOException {
        byte[] header = new byte[HyperBeamFrameCodec.HEADER_SIZE];
        in.readFully(header);
        ByteBuffer hb = ByteBuffer.wrap(header).order(ByteOrder.BIG_ENDIAN);
        int payloadLength = hb.getInt(4);
        byte[] full = new byte[HyperBeamFrameCodec.HEADER_SIZE + payloadLength];
        System.arraycopy(header, 0, full, 0, HyperBeamFrameCodec.HEADER_SIZE);
        if (payloadLength > 0) {
            in.readFully(full, HyperBeamFrameCodec.HEADER_SIZE, payloadLength);
        }
        return Frame.decode(full);
    }

    private File createPseudoRandomFile(String name, int sizeBytes, long seed) throws IOException {
        File file = tempFolder.newFile(name);
        byte[] data = new byte[sizeBytes];
        new Random(seed).nextBytes(data);
        Files.write(file.toPath(), data);
        return file;
    }
}
