package org.peerlink.app;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.file.Files;
import java.util.Random;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;

import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;
import org.peerlink.core.transport.HyperBeamFrameCodec;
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

    private File createPseudoRandomFile(String name, int sizeBytes, long seed) throws IOException {
        File file = tempFolder.newFile(name);
        byte[] data = new byte[sizeBytes];
        new Random(seed).nextBytes(data);
        Files.write(file.toPath(), data);
        return file;
    }
}
