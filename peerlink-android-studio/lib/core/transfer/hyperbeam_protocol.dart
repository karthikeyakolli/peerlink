import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

/// Frame types defined by the `PLHB/1` wire protocol.
/// See `docs/HYPERBEAM_TRANSFER_ARCHITECTURE.md`.
enum HyperBeamFrameType {
  hello(0x01),
  manifest(0x02),
  accept(0x03),
  chunkData(0x04),
  chunkAck(0x05),
  cancelFile(0x06),
  cancelAll(0x07),
  linkProbe(0x08),
  complete(0x09);

  final int code;
  const HyperBeamFrameType(this.code);

  static HyperBeamFrameType fromCode(int code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    throw FormatException('Unknown HyperBeam frame type: 0x${code.toRadixString(16)}');
  }
}

/// `PLHB/1` protocol frame with a fixed 16-byte big-endian header:
/// - Offset 0..1: Magic `0x50 0x4C` (`"PL"`)
/// - Offset 2: Version `0x01`
/// - Offset 3: FrameType (`uint8`)
/// - Offset 4..7: PayloadLength (`uint32` big-endian)
/// - Offset 8..15: Nonce/Counter (`uint64` big-endian)
/// - Offset 16..N: Payload bytes (+ 16B AES-256-GCM tag on encrypted frames)
class HyperBeamFrame {
  static const int magic0 = 0x50; // 'P'
  static const int magic1 = 0x4C; // 'L'
  static const int version = 0x01;
  static const int headerSize = 16;

  final HyperBeamFrameType frameType;
  final int nonce;
  final Uint8List payload;

  HyperBeamFrame({
    required this.frameType,
    required this.nonce,
    Uint8List? payload,
  }) : payload = payload ?? Uint8List(0);

  /// Encodes this frame into wire bytes with the 16-byte big-endian header.
  Uint8List encode() {
    final totalLength = headerSize + payload.length;
    final out = Uint8List(totalLength);
    final header = ByteData.sublistView(out, 0, headerSize);

    header.setUint8(0, magic0);
    header.setUint8(1, magic1);
    header.setUint8(2, version);
    header.setUint8(3, frameType.code);
    header.setUint32(4, payload.length, Endian.big);

    // Write uint64 big-endian as two uint32 halves for cross-platform safety.
    final high = (nonce >> 32) & 0xFFFFFFFF;
    final low = nonce & 0xFFFFFFFF;
    header.setUint32(8, high, Endian.big);
    header.setUint32(12, low, Endian.big);

    if (payload.isNotEmpty) {
      out.setRange(headerSize, totalLength, payload);
    }
    return out;
  }

  /// Decodes a single `PLHB/1` frame, strictly validating magic, version, type, and length.
  static HyperBeamFrame decode(Uint8List bytes) {
    if (bytes.length < headerSize) {
      throw FormatException(
        'HyperBeam frame too short: expected at least $headerSize bytes, got ${bytes.length}',
      );
    }
    final header = ByteData.sublistView(bytes, 0, headerSize);
    final b0 = header.getUint8(0);
    final b1 = header.getUint8(1);
    if (b0 != magic0 || b1 != magic1) {
      throw FormatException(
        'Invalid HyperBeam magic: 0x${b0.toRadixString(16)} 0x${b1.toRadixString(16)}',
      );
    }
    final ver = header.getUint8(2);
    if (ver != version) {
      throw FormatException('Unsupported HyperBeam protocol version: $ver');
    }
    final frameType = HyperBeamFrameType.fromCode(header.getUint8(3));
    final payloadLength = header.getUint32(4, Endian.big);
    final expectedTotal = headerSize + payloadLength;
    if (bytes.length != expectedTotal) {
      throw FormatException(
        'HyperBeam payload length mismatch: header declares $payloadLength bytes '
        '(total $expectedTotal), got ${bytes.length}',
      );
    }

    final high = header.getUint32(8, Endian.big);
    final low = header.getUint32(12, Endian.big);
    final nonce = (high << 32) | low;

    final payload = payloadLength == 0
        ? Uint8List(0)
        : Uint8List.fromList(bytes.sublist(headerSize, expectedTotal));

    return HyperBeamFrame(
      frameType: frameType,
      nonce: nonce,
      payload: payload,
    );
  }
}

/// Adaptive chunk sizing rules from `docs/HYPERBEAM_TRANSFER_ARCHITECTURE.md`.
class HyperBeamChunking {
  static const int chunk256Kb = 256 * 1024;
  static const int chunk2Mb = 2 * 1024 * 1024;
  static const int chunk4Mb = 4 * 1024 * 1024;

  static const int fourMb = 4 * 1024 * 1024;
  static const int fiveHundredMb = 500 * 1024 * 1024;

  /// Returns:
  /// - `256 KB` when `fileSizeBytes < 4 MB`
  /// - `2 MB` when `4 MB <= fileSizeBytes <= 500 MB`
  /// - `4 MB` when `fileSizeBytes > 500 MB`
  static int adaptiveChunkSize(int fileSizeBytes) {
    if (fileSizeBytes < fourMb) return chunk256Kb;
    if (fileSizeBytes <= fiveHundredMb) return chunk2Mb;
    return chunk4Mb;
  }
}

/// Compact 1-bit-per-chunk resume bitmask for crash-safe `.resume` persistence.
class HyperBeamResumeBitmask {
  final int totalChunks;
  final Uint8List _bytes;
  int _completedCount;

  HyperBeamResumeBitmask(this.totalChunks)
      : _bytes = Uint8List(_byteCountFor(totalChunks)),
        _completedCount = 0 {
    if (totalChunks < 0) {
      throw ArgumentError.value(totalChunks, 'totalChunks', 'Must be non-negative');
    }
  }

  HyperBeamResumeBitmask._(this.totalChunks, this._bytes, this._completedCount);

  static int _byteCountFor(int totalChunks) =>
      totalChunks <= 0 ? 0 : (totalChunks + 7) >> 3;

  void _checkIndex(int chunkIndex) {
    if (chunkIndex < 0 || chunkIndex >= totalChunks) {
      throw RangeError.range(chunkIndex, 0, totalChunks - 1, 'chunkIndex');
    }
  }

  void markComplete(int chunkIndex) {
    _checkIndex(chunkIndex);
    final byteIdx = chunkIndex >> 3;
    final mask = 1 << (chunkIndex & 7);
    if ((_bytes[byteIdx] & mask) == 0) {
      _bytes[byteIdx] |= mask;
      _completedCount++;
    }
  }

  bool isComplete(int chunkIndex) {
    _checkIndex(chunkIndex);
    final byteIdx = chunkIndex >> 3;
    final mask = 1 << (chunkIndex & 7);
    return (_bytes[byteIdx] & mask) != 0;
  }

  int get completedCount => _completedCount;

  double get completionRatio =>
      totalChunks == 0 ? 1.0 : _completedCount / totalChunks;

  List<int> get missingChunks {
    final missing = <int>[];
    for (var i = 0; i < totalChunks; i++) {
      final byteIdx = i >> 3;
      final mask = 1 << (i & 7);
      if ((_bytes[byteIdx] & mask) == 0) {
        missing.add(i);
      }
    }
    return missing;
  }

  Uint8List toBytes() => Uint8List.fromList(_bytes);

  static HyperBeamResumeBitmask fromBytes(int totalChunks, Uint8List bytes) {
    if (totalChunks < 0) {
      throw ArgumentError.value(totalChunks, 'totalChunks', 'Must be non-negative');
    }
    final required = _byteCountFor(totalChunks);
    if (bytes.length < required) {
      throw FormatException(
        'Resume bitmask too short for $totalChunks chunks: expected $required bytes, got ${bytes.length}',
      );
    }
    final copy = Uint8List.fromList(bytes.sublist(0, required));
    // Clear unused trailing bits in the final byte so counts stay exact.
    if (totalChunks > 0) {
      final usedBits = totalChunks & 7;
      if (usedBits != 0) {
        copy[required - 1] &= (1 << usedBits) - 1;
      }
    }
    var count = 0;
    for (var i = 0; i < totalChunks; i++) {
      if ((copy[i >> 3] & (1 << (i & 7))) != 0) {
        count++;
      }
    }
    return HyperBeamResumeBitmask._(totalChunks, copy, count);
  }
}

/// Smart compression gate: skip already-compressed formats and only compress
/// when a sample looks likely to shrink by > 15%.
class HyperBeamCompression {
  static const Set<String> _preCompressedExtensions = {
    // Images
    'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'heif', 'avif',
    // Video
    'mp4', 'mov', 'mkv', 'avi', 'webm', 'm4v', 'flv', 'wmv',
    // Audio
    'mp3', 'aac', 'm4a', 'ogg', 'opus', 'flac', 'wma',
    // Archives & containers
    'zip', 'gz', 'tgz', 'bz2', 'xz', '7z', 'rar', 'zst', 'lz4',
    'pdf', 'apk', 'aab', 'ipa', 'dmg', 'iso', 'docx', 'xlsx', 'pptx',
  };

  /// Returns `true` if the file extension is already compressed and should skip LZ4.
  static bool shouldSkipCompression(String fileName) {
    final trimmed = fileName.trim();
    final dot = trimmed.lastIndexOf('.');
    if (dot < 0 || dot == trimmed.length - 1) return false;
    final ext = trimmed.substring(dot + 1).toLowerCase();
    return _preCompressedExtensions.contains(ext);
  }

  /// Heuristic sample compressibility check corresponding to the > 15% LZ4 savings target.
  /// Returns `true` when Shannon entropy is below 6.8 bits/byte (~>= 15% redundancy).
  static bool shouldCompressSample(Uint8List sample) {
    if (sample.length < 64) return false;
    final counts = List<int>.filled(256, 0);
    for (final b in sample) {
      counts[b]++;
    }
    final len = sample.length.toDouble();
    final ln2 = math.log(2);
    var entropy = 0.0;
    for (final c in counts) {
      if (c == 0) continue;
      final p = c / len;
      entropy -= p * (math.log(p) / ln2);
    }
    return entropy < 6.8;
  }
}

/// Describes a candidate physical link participating in HyperBeam multi-path scheduling.
class HyperBeamLink {
  final String id;
  final double throughputBytesPerSec;
  final bool isBluetooth;

  const HyperBeamLink({
    required this.id,
    required this.throughputBytesPerSec,
    this.isBluetooth = false,
  });
}

/// Work-stealing multi-path chunk scheduler (Phase 5 foundation).
///
/// Strictly excludes `isBluetooth` links from bonding whenever any non-Bluetooth
/// link is present in the candidate link set.
class HyperBeamChunkScheduler {
  final HyperBeamResumeBitmask _bitmask;
  final List<HyperBeamLink> _activeLinks;
  final Set<String> _activeLinkIds;
  final Queue<int> _pending = Queue<int>();
  final Map<int, String> _inFlight = {};

  HyperBeamChunkScheduler({
    required int totalChunks,
    required List<HyperBeamLink> links,
    HyperBeamResumeBitmask? resumeBitmask,
  })  : _bitmask = resumeBitmask ?? HyperBeamResumeBitmask(totalChunks),
        _activeLinks = _selectActiveLinks(links),
        _activeLinkIds = _selectActiveLinks(links).map((l) => l.id).toSet() {
    for (final chunk in _bitmask.missingChunks) {
      _pending.addLast(chunk);
    }
  }

  static List<HyperBeamLink> _selectActiveLinks(List<HyperBeamLink> links) {
    final hasFastLink = links.any((l) => !l.isBluetooth);
    final eligible = hasFastLink
        ? links.where((l) => !l.isBluetooth).toList()
        : List<HyperBeamLink>.from(links);
    eligible.sort((a, b) => b.throughputBytesPerSec.compareTo(a.throughputBytesPerSec));
    return List.unmodifiable(eligible);
  }

  /// Active links after applying the strict non-Bluetooth exclusion rule.
  List<HyperBeamLink> get activeLinks => _activeLinks;

  int get missingCount => _pending.length + _inFlight.length;

  int get inFlightCount => _inFlight.length;

  bool get isComplete => missingCount == 0;

  /// Assigns the next missing chunk to [linkId], or `null` if the link is excluded
  /// or no pending chunks remain.
  int? assignNextChunk(String linkId) {
    if (!_activeLinkIds.contains(linkId)) return null;
    if (_pending.isEmpty) return null;
    final chunkIndex = _pending.removeFirst();
    _inFlight[chunkIndex] = linkId;
    return chunkIndex;
  }

  /// Marks [chunkIndex] acknowledged and complete in the underlying resume bitmask.
  void markAcked(int chunkIndex) {
    _inFlight.remove(chunkIndex);
    _pending.remove(chunkIndex);
    _bitmask.markComplete(chunkIndex);
  }

  /// Requeues all chunks currently in-flight on [linkId] (e.g., after a link drop).
  /// Returns the number of chunks requeued.
  int requeueInFlight(String linkId) {
    final dropped = <int>[];
    _inFlight.forEach((chunkIndex, owner) {
      if (owner == linkId) dropped.add(chunkIndex);
    });
    dropped.sort();
    for (final chunkIndex in dropped.reversed) {
      _inFlight.remove(chunkIndex);
      _pending.addFirst(chunkIndex);
    }
    return dropped.length;
  }
}
