import 'dart:math';
import 'dart:typed_data';

/// Represents a single chunk range to fetch/send over a parallel transfer lane.
class ChunkSlice {
  final int index;
  final int offsetBytes;
  final int lengthBytes;
  final int laneId;

  const ChunkSlice({
    required this.index,
    required this.offsetBytes,
    required this.lengthBytes,
    required this.laneId,
  });
}

/// Plans adaptive chunk sizes, parallel TCP lane striping, and resume-from-bitmap
/// schedules for fast PeerLink file downloads.
class ChunkTransferPlanner {
  const ChunkTransferPlanner._();

  /// Adaptive chunk sizing matching Java [FileManifestBuilder.calculateAdaptiveChunkSize].
  static int adaptiveChunkSize(int totalBytes) {
    if (totalBytes < 1024 * 1024) return 64 * 1024; // 64 KB
    if (totalBytes < 16 * 1024 * 1024) return 256 * 1024; // 256 KB
    if (totalBytes < 128 * 1024 * 1024) return 1024 * 1024; // 1 MB
    return 2 * 1024 * 1024; // 2 MB
  }

  /// Recommended parallel TCP lane count based on file size and link type.
  static int recommendedLanes(
    int totalBytes, {
    bool isBluetooth = false,
    int maxLanes = 4,
  }) {
    if (isBluetooth || totalBytes < 512 * 1024) return 1;
    if (totalBytes < 8 * 1024 * 1024) return min(2, maxLanes);
    if (totalBytes < 64 * 1024 * 1024) return min(3, maxLanes);
    return max(1, min(4, maxLanes));
  }

  /// Builds striped chunk slices, skipping any chunk indices already marked complete
  /// in [completedBitmap] for instant resume after disconnects.
  static List<ChunkSlice> planSlices({
    required int totalBytes,
    int? chunkSizeBytes,
    int laneCount = 1,
    Set<int>? completedIndices,
  }) {
    if (totalBytes <= 0) return const [];
    final chunkSize = chunkSizeBytes ?? adaptiveChunkSize(totalBytes);
    final lanes = max(1, laneCount);
    final totalChunks = (totalBytes + chunkSize - 1) ~/ chunkSize;

    final slices = <ChunkSlice>[];
    int assigned = 0;
    for (int i = 0; i < totalChunks; i++) {
      if (completedIndices != null && completedIndices.contains(i)) {
        continue;
      }
      final offset = i * chunkSize;
      final length = min(chunkSize, totalBytes - offset);
      slices.add(ChunkSlice(
        index: i,
        offsetBytes: offset,
        lengthBytes: length,
        laneId: assigned % lanes,
      ));
      assigned++;
    }
    return slices;
  }

  /// Encodes completed chunk indices into a compact little-endian bitmask.
  static Uint8List encodeBitmap(int totalChunks, Set<int> completed) {
    final byteLen = (totalChunks + 7) ~/ 8;
    final buf = Uint8List(byteLen);
    for (final idx in completed) {
      if (idx >= 0 && idx < totalChunks) {
        buf[idx >> 3] |= (1 << (idx & 7));
      }
    }
    return buf;
  }

  /// Decodes a compact bitmask back into completed chunk indices.
  static Set<int> decodeBitmap(Uint8List bitmap, int totalChunks) {
    final out = <int>{};
    for (int i = 0; i < totalChunks; i++) {
      final byteIdx = i >> 3;
      if (byteIdx >= bitmap.length) break;
      if ((bitmap[byteIdx] & (1 << (i & 7))) != 0) {
        out.add(i);
      }
    }
    return out;
  }
}
