import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/chunk_transfer_planner.dart';

void main() {
  group('ChunkTransferPlanner', () {
    test('uses adaptive chunk sizes matching Java FileManifestBuilder', () {
      expect(ChunkTransferPlanner.adaptiveChunkSize(500 * 1024), 64 * 1024);
      expect(ChunkTransferPlanner.adaptiveChunkSize(4 * 1024 * 1024), 256 * 1024);
      expect(ChunkTransferPlanner.adaptiveChunkSize(32 * 1024 * 1024), 1024 * 1024);
      expect(ChunkTransferPlanner.adaptiveChunkSize(256 * 1024 * 1024), 2 * 1024 * 1024);
    });

    test('recommends parallel lanes for large Wi-Fi files and 1 for Bluetooth', () {
      expect(ChunkTransferPlanner.recommendedLanes(100 * 1024 * 1024, isBluetooth: true), 1);
      expect(ChunkTransferPlanner.recommendedLanes(200 * 1024), 1);
      expect(ChunkTransferPlanner.recommendedLanes(4 * 1024 * 1024), 2);
      expect(ChunkTransferPlanner.recommendedLanes(20 * 1024 * 1024), 3);
      expect(ChunkTransferPlanner.recommendedLanes(200 * 1024 * 1024), 4);
    });

    test('plans striped slices and skips already-completed chunks on resume', () {
      final slices = ChunkTransferPlanner.planSlices(
        totalBytes: 1024,
        chunkSizeBytes: 256,
        laneCount: 2,
        completedIndices: {1},
      );
      expect(slices.map((s) => s.index).toList(), [0, 2, 3]);
      expect(slices.map((s) => s.laneId).toList(), [0, 1, 0]);
      expect(slices.first.offsetBytes, 0);
      expect(slices.last.offsetBytes, 768);
      expect(slices.last.lengthBytes, 256);
    });

    test('encodes and decodes chunk completion bitmap losslessly', () {
      final completed = {0, 3, 7, 8, 15};
      final raw = ChunkTransferPlanner.encodeBitmap(16, completed);
      expect(raw.length, 2);
      expect(ChunkTransferPlanner.decodeBitmap(raw, 16), completed);
    });
  });
}
