package org.peerlink.core.transfer;

import com.google.protobuf.ByteString;
import org.peerlink.core.transport.PeerSession;
import org.peerlink.protocol.v1.*;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.FileTime;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.function.Consumer;

/**
 * Sender-side transfer protocol engine operating exclusively over an authenticated PeerSession.
 * Reads and prepares local content, transmits protocol messages across the active session/transport,
 * verifies acknowledgements returned by the remote receiver, and handles network retries.
 * Does NOT invoke receiver-side handlers or access the receiver filesystem directly.
 */
public class TransferSessionSender {

    private static final Logger log = LoggerFactory.getLogger(TransferSessionSender.class);

    private static final int DEFAULT_CHUNK_TIMEOUT_MS = 15000;
    private static final int DEFAULT_OFFER_TIMEOUT_MS = 45000;
    private static final int DEFAULT_COMMIT_TIMEOUT_MS = 60000;
    private static final int PIPELINE_WINDOW_SIZE = 12;

    private static final class InFlightChunk {
        final int itemIndex;
        final long chunkIndex;
        final long offsetBytes;
        final byte[] data;
        final boolean isLast;
        final String sha256;
        final CompletableFuture<TransferChunkAck> ackFuture;

        InFlightChunk(int itemIndex, long chunkIndex, long offsetBytes, byte[] data,
                      boolean isLast, String sha256, CompletableFuture<TransferChunkAck> ackFuture) {
            this.itemIndex = itemIndex;
            this.chunkIndex = chunkIndex;
            this.offsetBytes = offsetBytes;
            this.data = data;
            this.isLast = isLast;
            this.sha256 = sha256;
            this.ackFuture = ackFuture;
        }
    }

    private final PeerSession session;
    private final TransferSessionCoordinator coordinator;
    private final BandwidthLimiter bandwidthLimiter;
    private final int maxChunkRetries;

    private final TransferProgressTracker externalTracker;

    public TransferSessionSender(PeerSession session,
                                 TransferSessionCoordinator coordinator,
                                 BandwidthLimiter bandwidthLimiter,
                                 int maxChunkRetries) {
        this(session, coordinator, bandwidthLimiter, maxChunkRetries, null);
    }

    public TransferSessionSender(PeerSession session,
                                 TransferSessionCoordinator coordinator,
                                 BandwidthLimiter bandwidthLimiter,
                                 int maxChunkRetries,
                                 TransferProgressTracker tracker) {
        this.session = session;
        this.coordinator = coordinator;
        this.bandwidthLimiter = bandwidthLimiter != null ? bandwidthLimiter : new BandwidthLimiter(0);
        this.maxChunkRetries = Math.max(1, maxChunkRetries);
        this.externalTracker = tracker;
    }

    public TransferCompletedReceipt send(
            TransferManifest manifest,
            List<Path> sourcePaths,
            Consumer<TransferProgress> progressCallback) throws Exception {

        String transferId = manifest.getTransferId();
        String remotePeerId = session.getRemotePeer().getPeerId().getValue();

        // 1. Session State and Identity Verification
        if (session.getState() != SessionState.SESSION_STATE_ESTABLISHED) {
            throw new IllegalStateException("Cannot initiate send: PeerSession is not established (" + session.getState() + ")");
        }

        if (!manifest.getReceiverPeerId().getValue().equals(remotePeerId)) {
            throw new IllegalArgumentException(String.format(
                    "Recipient Peer ID in manifest (%s) does not match authenticated remote peer (%s)",
                    manifest.getReceiverPeerId().getValue(), remotePeerId));
        }

        TransferProgressTracker tracker = externalTracker != null
                ? externalTracker
                : new TransferProgressTracker(transferId, manifest.getTotalBytes(), manifest.getItemsCount(), progressCallback);
        if (externalTracker == null) {
            tracker.start();
        }

        try {
            // 2. Offer & Preflight Negotiation over Session
            log.info("Sending TransferOffer [{}] to peer [{}]", transferId, remotePeerId);
            TransferOffer offer = TransferOffer.newBuilder()
                    .setManifest(manifest)
                    .setTimestampUtcMs(System.currentTimeMillis())
                    .build();

            CompletableFuture<TransferResponse> offerFuture = coordinator.registerPendingOffer(transferId);
            TransferWireMessage offerWire = TransferWireMessage.newBuilder().setOffer(offer).build();
            session.sendPayloadAsync(offerWire.toByteArray());

            TransferResponse response = offerFuture.get(DEFAULT_OFFER_TIMEOUT_MS, TimeUnit.MILLISECONDS);
            if (!response.getAccepted()) {
                tracker.fail("Transfer offer rejected: " + response.getRejectionReason());
                throw new PreflightException(
                        PreflightException.PreflightErrorCode.DESTINATION_UNAVAILABLE,
                        "Transfer offer rejected by receiver: " + response.getRejectionReason());
            }

            // 3. Chunks Transmission
            tracker.updateState(TransferState.TRANSFER_STATE_TRANSFERRING);
            int chunkSizeBytes = manifest.getChunkSizeBytes();
            byte[] buffer = new byte[chunkSizeBytes];

            for (int i = 0; i < manifest.getItemsCount(); i++) {
                if (tracker.isCancelled()) {
                    notifyReceiverCancelled(transferId, tracker.getCancelReason());
                    throw new IllegalStateException("Transfer cancelled during transmission: " + tracker.getCancelReason());
                }
                if (tracker.isPaused()) {
                    log.info("Transfer {} is paused; exiting chunk loop cleanly", transferId);
                    return null;
                }

                TransferItem item = manifest.getItems(i);
                tracker.setCurrentItem(i, item.getRelativePath());

                if (item.getIsDirectory()) {
                    continue;
                }

                Path sourceFile = findSourceFileForRelativePath(sourcePaths, item.getRelativePath());
                validateSourceFile(sourceFile, item);

                long fileSize = item.getFileSizeBytes();
                long offset = 0;
                long chunkIndex = 0;

                if (fileSize == 0) {
                    String emptySha = item.getSha256Hex().isEmpty()
                            ? FileManifestBuilder.calculateSha256Hex(new byte[0])
                            : item.getSha256Hex();
                    sendChunkWithRetry(transferId, i, 0, 0, new byte[0], true, emptySha);
                } else {
                    java.util.ArrayDeque<InFlightChunk> inFlight = new java.util.ArrayDeque<>(PIPELINE_WINDOW_SIZE);
                    try (FileInputStream fis = new FileInputStream(sourceFile.toFile())) {
                        while (offset < fileSize) {
                            if (tracker.isCancelled()) {
                                notifyReceiverCancelled(transferId, tracker.getCancelReason());
                                throw new IllegalStateException("Transfer cancelled during transmission: " + tracker.getCancelReason());
                            }
                            if (tracker.isPaused()) {
                                log.info("Transfer {} is paused; exiting chunk loop cleanly", transferId);
                                return null;
                            }

                            int toRead = (int) Math.min(chunkSizeBytes, fileSize - offset);
                            int read = fis.read(buffer, 0, toRead);
                            if (read <= 0) {
                                break;
                            }

                            byte[] chunkData = new byte[read];
                            System.arraycopy(buffer, 0, chunkData, 0, read);

                            bandwidthLimiter.consume(read);
                            boolean isLast = (offset + read >= fileSize);
                            String chunkSha = FileManifestBuilder.calculateSha256Hex(chunkData);

                            inFlight.addLast(dispatchChunkAsync(transferId, i, chunkIndex, offset, chunkData, isLast, chunkSha));

                            offset += read;
                            chunkIndex++;

                            if (inFlight.size() >= PIPELINE_WINDOW_SIZE) {
                                awaitOrRetryInFlight(transferId, inFlight.removeFirst(), tracker);
                            }
                        }
                        while (!inFlight.isEmpty()) {
                            awaitOrRetryInFlight(transferId, inFlight.removeFirst(), tracker);
                        }
                    }
                }
            }

            // 4. Signal Commit to Receiver over Session
            log.info("All chunks sent for transfer [{}]. Signaling commit to peer [{}]", transferId, remotePeerId);
            TransferCommitSignal commit = TransferCommitSignal.newBuilder()
                    .setTransferId(transferId)
                    .build();

            CompletableFuture<TransferCompletedReceipt> receiptFuture = coordinator.registerPendingReceipt(transferId);
            TransferWireMessage commitWire = TransferWireMessage.newBuilder().setCommit(commit).build();
            session.sendPayloadAsync(commitWire.toByteArray());

            TransferCompletedReceipt receipt = receiptFuture.get(DEFAULT_COMMIT_TIMEOUT_MS, TimeUnit.MILLISECONDS);
            if (!receipt.getSuccess()) {
                tracker.fail(receipt.getErrorMessage());
                throw new IOException("Remote receiver reported transfer failure: " + receipt.getErrorMessage());
            }

            tracker.complete();
            log.info("Transfer [{}] completed successfully over session [{}]. Committed {} bytes.",
                    transferId, session.getSessionId().getValue(), receipt.getTotalBytesTransferred());
            return receipt;

        } catch (Exception e) {
            tracker.fail(e.getMessage());
            throw e;
        }
    }

    public TransferCompletedReceipt sendResume(
            TransferManifest manifest,
            List<Path> sourcePaths,
            Consumer<TransferProgress> progressCallback) throws Exception {

        String transferId = manifest.getTransferId();
        String remotePeerId = session.getRemotePeer().getPeerId().getValue();

        if (session.getState() != SessionState.SESSION_STATE_ESTABLISHED) {
            throw new IllegalStateException("Cannot initiate send resume: PeerSession is not established (" + session.getState() + ")");
        }

        if (!manifest.getReceiverPeerId().getValue().equals(remotePeerId)) {
            throw new IllegalArgumentException(String.format(
                    "Recipient Peer ID in manifest (%s) does not match authenticated remote peer (%s)",
                    manifest.getReceiverPeerId().getValue(), remotePeerId));
        }

        TransferProgressTracker tracker = externalTracker != null
                ? externalTracker
                : new TransferProgressTracker(transferId, manifest.getTotalBytes(), manifest.getItemsCount(), progressCallback);
        if (externalTracker == null) {
            tracker.start();
        }

        try {
            log.info("Sending TransferResumeOffer [{}] to peer [{}]", transferId, remotePeerId);
            TransferResumeOffer offer = TransferResumeOffer.newBuilder()
                    .setTransferId(transferId)
                    .setOperationId(manifest.getOperationId())
                    .setManifest(manifest)
                    .setResumeTimestampUtcMs(System.currentTimeMillis())
                    .build();

            CompletableFuture<TransferResumeState> resumeFuture = coordinator.registerPendingResumeState(transferId);
            TransferWireMessage wire = TransferWireMessage.newBuilder().setResumeOffer(offer).build();
            session.sendPayloadAsync(wire.toByteArray());

            TransferResumeState resumeState = resumeFuture.get(DEFAULT_OFFER_TIMEOUT_MS, TimeUnit.MILLISECONDS);
            if (!resumeState.getCanResume()) {
                tracker.fail("Resume rejected: " + resumeState.getMessage());
                throw new IOException("Remote receiver rejected transfer resume: " + resumeState.getMessage());
            }

            java.util.Set<Long> ackedChunks = new java.util.HashSet<>(resumeState.getAckedChunkIndicesList());
            log.info("Resume accepted for transfer [{}]. Receiver has {} acked chunks ({} bytes staged)",
                    transferId, ackedChunks.size(), resumeState.getBytesAlreadyStaged());

            if (resumeState.getBytesAlreadyStaged() > 0) {
                tracker.addBytes(resumeState.getBytesAlreadyStaged());
            }

            tracker.updateState(TransferState.TRANSFER_STATE_TRANSFERRING);
            int chunkSizeBytes = manifest.getChunkSizeBytes();
            byte[] buffer = new byte[chunkSizeBytes];

            for (int i = 0; i < manifest.getItemsCount(); i++) {
                if (tracker.isCancelled()) {
                    notifyReceiverCancelled(transferId, tracker.getCancelReason());
                    throw new IllegalStateException("Transfer cancelled during transmission: " + tracker.getCancelReason());
                }
                if (tracker.isPaused()) {
                    log.info("Transfer {} is paused; exiting resume chunk loop cleanly", transferId);
                    return null;
                }

                TransferItem item = manifest.getItems(i);
                tracker.setCurrentItem(i, item.getRelativePath());

                if (item.getIsDirectory()) {
                    continue;
                }

                Path sourceFile = findSourceFileForRelativePath(sourcePaths, item.getRelativePath());
                validateSourceFile(sourceFile, item);

                long fileSize = item.getFileSizeBytes();
                long offset = 0;
                long chunkIndex = 0;

                try (FileInputStream fis = new FileInputStream(sourceFile.toFile())) {
                    while (offset < fileSize) {
                        if (tracker.isCancelled()) {
                            notifyReceiverCancelled(transferId, tracker.getCancelReason());
                            throw new IllegalStateException("Transfer cancelled during transmission: " + tracker.getCancelReason());
                        }
                        if (tracker.isPaused()) {
                            log.info("Transfer {} is paused; exiting resume chunk loop cleanly", transferId);
                            return null;
                        }

                        int toRead = (int) Math.min(chunkSizeBytes, fileSize - offset);
                        int read = fis.read(buffer, 0, toRead);
                        if (read <= 0) {
                            break;
                        }

                        if (ackedChunks.contains(chunkIndex)) {
                            log.debug("Skipping already-ACKed chunk [{}:{}] on resume", i, chunkIndex);
                        } else {
                            byte[] chunkData = new byte[read];
                            System.arraycopy(buffer, 0, chunkData, 0, read);

                            bandwidthLimiter.consume(read);
                            boolean isLast = (offset + read >= fileSize);
                            String chunkSha = FileManifestBuilder.calculateSha256Hex(chunkData);

                            sendChunkWithRetry(transferId, i, chunkIndex, offset, chunkData, isLast, chunkSha);
                            tracker.addBytes(read);
                        }

                        offset += read;
                        chunkIndex++;
                    }
                }
            }

            log.info("All missing chunks sent on resume for transfer [{}]. Signaling commit to peer [{}]", transferId, remotePeerId);
            TransferCommitSignal commit = TransferCommitSignal.newBuilder()
                    .setTransferId(transferId)
                    .build();

            CompletableFuture<TransferCompletedReceipt> receiptFuture = coordinator.registerPendingReceipt(transferId);
            TransferWireMessage commitWire = TransferWireMessage.newBuilder().setCommit(commit).build();
            session.sendPayloadAsync(commitWire.toByteArray());

            TransferCompletedReceipt receipt = receiptFuture.get(DEFAULT_COMMIT_TIMEOUT_MS, TimeUnit.MILLISECONDS);
            if (!receipt.getSuccess()) {
                tracker.fail(receipt.getErrorMessage());
                throw new IOException("Remote receiver reported transfer failure: " + receipt.getErrorMessage());
            }

            tracker.complete();
            log.info("Resume for transfer [{}] completed successfully over session [{}]. Committed {} bytes.",
                    transferId, session.getSessionId().getValue(), receipt.getTotalBytesTransferred());
            return receipt;

        } catch (Exception e) {
            tracker.fail(e.getMessage());
            throw e;
        }
    }

    public boolean pause(String transferId, String reason) {
        if (externalTracker != null) {
            externalTracker.pause(reason);
        }
        try {
            TransferPauseRequest pauseReq = TransferPauseRequest.newBuilder()
                    .setTransferId(transferId)
                    .setReason(reason != null ? reason : "Sender requested pause")
                    .build();
            CompletableFuture<TransferPauseResponse> f = coordinator.registerPendingPauseResponse(transferId);
            TransferWireMessage wire = TransferWireMessage.newBuilder().setPause(pauseReq).build();
            session.sendPayloadAsync(wire.toByteArray());
            TransferPauseResponse resp = f.get(3, TimeUnit.SECONDS);
            return resp.getAcknowledged();
        } catch (Exception e) {
            log.warn("Failed to coordinate pause over session for {}: {}", transferId, e.getMessage());
            return false;
        }
    }

    private InFlightChunk dispatchChunkAsync(
            String transferId,
            int itemIndex,
            long chunkIndex,
            long offsetBytes,
            byte[] chunkData,
            boolean isLastChunk,
            String chunkSha256) throws Exception {
        if (session.getState() != SessionState.SESSION_STATE_ESTABLISHED) {
            throw new IOException("Session no longer established: " + session.getState());
        }
        TransferChunk chunk = TransferChunk.newBuilder()
                .setTransferId(transferId)
                .setItemIndex(itemIndex)
                .setChunkIndex(chunkIndex)
                .setOffsetBytes(offsetBytes)
                .setData(ByteString.copyFrom(chunkData))
                .setIsLastChunk(isLastChunk)
                .setChunkSha256(chunkSha256)
                .build();
        CompletableFuture<TransferChunkAck> ackFuture = coordinator.registerPendingChunkAck(
                transferId, itemIndex, chunkIndex);
        TransferWireMessage chunkWire = TransferWireMessage.newBuilder().setChunk(chunk).build();
        CompletableFuture<Void> sendFuture = session.sendPayloadAsync(chunkWire.toByteArray());
        if (sendFuture != null) {
            sendFuture.get(DEFAULT_CHUNK_TIMEOUT_MS, TimeUnit.MILLISECONDS);
        }
        return new InFlightChunk(itemIndex, chunkIndex, offsetBytes, chunkData, isLastChunk, chunkSha256, ackFuture);
    }

    private void awaitOrRetryInFlight(
            String transferId,
            InFlightChunk inFlight,
            TransferProgressTracker tracker) throws Exception {
        try {
            TransferChunkAck ack = inFlight.ackFuture.get(DEFAULT_CHUNK_TIMEOUT_MS, TimeUnit.MILLISECONDS);
            if (ack.getSuccess()) {
                tracker.addBytes(inFlight.data.length);
                return;
            }
            log.warn("Pipelined chunk NACK [item={}, chunk={}]: {} — retrying cleanly",
                    inFlight.itemIndex, inFlight.chunkIndex, ack.getErrorMessage());
        } catch (Exception e) {
            log.warn("Pipelined chunk timeout/error [item={}, chunk={}]: {} — retrying cleanly",
                    inFlight.itemIndex, inFlight.chunkIndex, e.getMessage());
            if (session.getState() != SessionState.SESSION_STATE_ESTABLISHED) {
                throw new IOException("Peer session disconnected during pipelined chunk [" +
                        inFlight.itemIndex + ":" + inFlight.chunkIndex + "]: " + e.getMessage(), e);
            }
        }
        sendChunkWithRetry(
                transferId,
                inFlight.itemIndex,
                inFlight.chunkIndex,
                inFlight.offsetBytes,
                inFlight.data,
                inFlight.isLast,
                inFlight.sha256);
        tracker.addBytes(inFlight.data.length);
    }

    private void sendChunkWithRetry(
            String transferId,
            int itemIndex,
            long chunkIndex,
            long offsetBytes,
            byte[] chunkData,
            boolean isLastChunk,
            String chunkSha256) throws Exception {

        int attempts = 0;
        while (attempts <= maxChunkRetries) {
            attempts++;
            TransferChunk chunk = TransferChunk.newBuilder()
                    .setTransferId(transferId)
                    .setItemIndex(itemIndex)
                    .setChunkIndex(chunkIndex)
                    .setOffsetBytes(offsetBytes)
                    .setData(ByteString.copyFrom(chunkData))
                    .setIsLastChunk(isLastChunk)
                    .setChunkSha256(chunkSha256)
                    .build();

            CompletableFuture<TransferChunkAck> ackFuture = coordinator.registerPendingChunkAck(
                    transferId, itemIndex, chunkIndex);

            TransferWireMessage chunkWire = TransferWireMessage.newBuilder().setChunk(chunk).build();
            try {
                if (session.getState() != SessionState.SESSION_STATE_ESTABLISHED) {
                    throw new IOException("Session no longer established: " + session.getState());
                }
                CompletableFuture<Void> sendFuture = session.sendPayloadAsync(chunkWire.toByteArray());
                if (sendFuture != null) {
                    sendFuture.get(DEFAULT_CHUNK_TIMEOUT_MS, TimeUnit.MILLISECONDS);
                }
                TransferChunkAck ack = ackFuture.get(DEFAULT_CHUNK_TIMEOUT_MS, TimeUnit.MILLISECONDS);
                if (ack.getSuccess()) {
                    return;
                }

                log.warn("Chunk NACK received: item={}, chunk={}, attempt={}/{}, err={}",
                        itemIndex, chunkIndex, attempts, maxChunkRetries, ack.getErrorMessage());
            } catch (Exception e) {
                log.warn("Chunk timeout or send error: item={}, chunk={}, attempt={}/{}, msg={}",
                        itemIndex, chunkIndex, attempts, maxChunkRetries, e.getMessage());
                if (session.getState() != SessionState.SESSION_STATE_ESTABLISHED) {
                    throw new IOException("Peer session disconnected during chunk [" + itemIndex + ":" + chunkIndex + "]: " + e.getMessage(), e);
                }
            }

            if (attempts > maxChunkRetries) {
                throw new IOException("Failed to send chunk [" + itemIndex + ":" + chunkIndex +
                        "] after " + attempts + " attempts over session " + session.getSessionId().getValue());
            }

            // Bounded backoff before retransmit
            Thread.sleep(Math.min(1000L, 150L * attempts));
        }
    }

    private Path findSourceFileForRelativePath(List<Path> sourcePaths, String relativePath) throws IOException {
        for (Path sp : sourcePaths) {
            if (Files.isRegularFile(sp)) {
                if (sp.getFileName().toString().equals(relativePath)) {
                    return sp;
                }
            } else if (Files.isDirectory(sp)) {
                Path candidate = sp.resolve(relativePath);
                if (Files.exists(candidate)) {
                    return candidate;
                }
            }
        }
        throw new IOException("Cannot locate source file for relative path: " + relativePath);
    }

    private void validateSourceFile(Path sourceFile, TransferItem expectedItem) throws SourceMutationException {
        if (!Files.exists(sourceFile)) {
            throw new SourceMutationException(expectedItem.getRelativePath(), "Source file was deleted during transfer");
        }

        try {
            long currentSize = Files.size(sourceFile);
            if (currentSize != expectedItem.getFileSizeBytes()) {
                throw new SourceMutationException(expectedItem.getRelativePath(),
                        "Size changed from " + expectedItem.getFileSizeBytes() + " to " + currentSize + " bytes");
            }

            FileTime modifiedTime = Files.getLastModifiedTime(sourceFile);
            if (modifiedTime.toMillis() != expectedItem.getModifiedTimeUtcMs()) {
                throw new SourceMutationException(expectedItem.getRelativePath(),
                        "Modification timestamp changed from " + expectedItem.getModifiedTimeUtcMs() + " to " + modifiedTime.toMillis());
            }
        } catch (IOException e) {
            throw new SourceMutationException(expectedItem.getRelativePath(), "Cannot read file attributes: " + e.getMessage());
        }
    }

    private void notifyReceiverCancelled(String transferId, String reason) {
        try {
            TransferCancelRequest cancelReq = TransferCancelRequest.newBuilder()
                    .setTransferId(transferId)
                    .setReason(reason != null ? reason : "Cancelled by sender")
                    .build();
            TransferWireMessage cancelWire = TransferWireMessage.newBuilder().setCancel(cancelReq).build();
            session.sendPayloadAsync(cancelWire.toByteArray());
        } catch (Exception e) {
            log.warn("Failed to send cancel wire message for transfer {}: {}", transferId, e.getMessage());
        }
    }
}
