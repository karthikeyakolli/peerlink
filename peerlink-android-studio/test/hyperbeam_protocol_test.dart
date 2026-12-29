import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/transfer/hyperbeam_protocol.dart';

void main() {
  group('HyperBeamFrame (PLHB/1)', () {
    test('round-trips every frame type with header and payload intact', () {
      final payload = Uint8List.fromList(utf8.encode('hello hyperbeam'));
      for (final type in HyperBeamFrameType.values) {
        final nonce = 0x0102030405060708 + type.code;
        final frame = HyperBeamFrame(
          frameType: type,
          nonce: nonce,
          payload: payload,
        );
        final encoded = frame.encode();
        expect(encoded.length, HyperBeamFrame.headerSize + payload.length);
        expect(encoded[0], 0x50);
        expect(encoded[1], 0x4C);
        expect(encoded[2], 0x01);
        expect(encoded[3], type.code);

        final decoded = HyperBeamFrame.decode(encoded);
        expect(decoded.frameType, type);
        expect(decoded.nonce, nonce);
        expect(decoded.payload, payload);
      }
    });

    test('rejects invalid magic, version, unknown type, and length mismatches', () {
      final valid = HyperBeamFrame(
        frameType: HyperBeamFrameType.chunkData,
        nonce: 42,
        payload: Uint8List.fromList([1, 2, 3, 4]),
      ).encode();

      final badMagic = Uint8List.fromList(valid)..[0] = 0x41;
      expect(() => HyperBeamFrame.decode(badMagic), throwsFormatException);

      final badVersion = Uint8List.fromList(valid)..[2] = 0x02;
      expect(() => HyperBeamFrame.decode(badVersion), throwsFormatException);

      final badType = Uint8List.fromList(valid)..[3] = 0xFF;
      expect(() => HyperBeamFrame.decode(badType), throwsFormatException);

      final truncatedHeader = valid.sublist(0, 10);
      expect(() => HyperBeamFrame.decode(truncatedHeader), throwsFormatException);

      final truncatedPayload = valid.sublist(0, valid.length - 1);
      expect(() => HyperBeamFrame.decode(truncatedPayload), throwsFormatException);

      final extraByte = Uint8List.fromList([...valid, 0x00]);
      expect(() => HyperBeamFrame.decode(extraByte), throwsFormatException);
    });
  });

  group('HyperBeamChunking', () {
    test('enforces adaptive chunk size boundaries', () {
      const oneMb = 1024 * 1024;
      expect(HyperBeamChunking.adaptiveChunkSize(0), 256 * 1024);
      expect(HyperBeamChunking.adaptiveChunkSize(4 * oneMb - 1), 256 * 1024);
      expect(HyperBeamChunking.adaptiveChunkSize(4 * oneMb), 2 * oneMb);
      expect(HyperBeamChunking.adaptiveChunkSize(500 * oneMb), 2 * oneMb);
      expect(HyperBeamChunking.adaptiveChunkSize(500 * oneMb + 1), 4 * oneMb);
    });
  });

  group('HyperBeamResumeBitmask', () {
    test('round-trips bytes and computes missing chunks accurately', () {
      final mask = HyperBeamResumeBitmask(13);
      expect(mask.completedCount, 0);
      expect(mask.completionRatio, 0.0);
      expect(mask.missingChunks.length, 13);

      mask.markComplete(0);
      mask.markComplete(7);
      mask.markComplete(12);
      mask.markComplete(7); // idempotent

      expect(mask.isComplete(0), isTrue);
      expect(mask.isComplete(1), isFalse);
      expect(mask.isComplete(7), isTrue);
      expect(mask.isComplete(12), isTrue);
      expect(mask.completedCount, 3);
      expect(mask.completionRatio, closeTo(3 / 13, 1e-9));

      final bytes = mask.toBytes();
      expect(bytes.length, 2);

      final restored = HyperBeamResumeBitmask.fromBytes(13, bytes);
      expect(restored.completedCount, 3);
      expect(restored.missingChunks, [1, 2, 3, 4, 5, 6, 8, 9, 10, 11]);
    });
  });

  group('HyperBeamCompression', () {
    test('skips pre-compressed media and archives', () {
      expect(HyperBeamCompression.shouldSkipCompression('video.MP4'), isTrue);
      expect(HyperBeamCompression.shouldSkipCompression('photo.jpg'), isTrue);
      expect(HyperBeamCompression.shouldSkipCompression('archive.zip'), isTrue);
      expect(HyperBeamCompression.shouldSkipCompression('bundle.7z'), isTrue);
      expect(HyperBeamCompression.shouldSkipCompression('track.flac'), isTrue);
      expect(HyperBeamCompression.shouldSkipCompression('notes.txt'), isFalse);
      expect(HyperBeamCompression.shouldSkipCompression('data.json'), isFalse);
      expect(HyperBeamCompression.shouldSkipCompression('dump.csv'), isFalse);
    });

    test('distinguishes compressible vs high-entropy samples', () {
      final repetitive = Uint8List.fromList(utf8.encode('PEERLINK_LOG_ENTRY ' * 40));
      expect(HyperBeamCompression.shouldCompressSample(repetitive), isTrue);

      final rng = Random(1337);
      final randomBytes = Uint8List.fromList(List.generate(2048, (_) => rng.nextInt(256)));
      expect(HyperBeamCompression.shouldCompressSample(randomBytes), isFalse);
    });
  });

  group('HyperBeamChunkScheduler', () {
    test('excludes Bluetooth links whenever any non-BT link exists', () {
      final scheduler = HyperBeamChunkScheduler(
        totalChunks: 4,
        links: const [
          HyperBeamLink(id: 'usb0', throughputBytesPerSec: 40 * 1024 * 1024),
          HyperBeamLink(id: 'wifi0', throughputBytesPerSec: 80 * 1024 * 1024),
          HyperBeamLink(id: 'bt0', throughputBytesPerSec: 200 * 1024, isBluetooth: true),
        ],
      );

      expect(scheduler.activeLinks.map((l) => l.id).toList(), ['wifi0', 'usb0']);
      expect(scheduler.assignNextChunk('bt0'), isNull);
    });

    test('allows Bluetooth when it is the only available link', () {
      final scheduler = HyperBeamChunkScheduler(
        totalChunks: 2,
        links: const [
          HyperBeamLink(id: 'bt0', throughputBytesPerSec: 200 * 1024, isBluetooth: true),
        ],
      );

      expect(scheduler.activeLinks.map((l) => l.id).toList(), ['bt0']);
      final c0 = scheduler.assignNextChunk('bt0');
      expect(c0, 0);
      scheduler.markAcked(c0!);
      final c1 = scheduler.assignNextChunk('bt0');
      expect(c1, 1);
      scheduler.markAcked(c1!);
      expect(scheduler.isComplete, isTrue);
      expect(scheduler.missingCount, 0);
    });

    test('requeues in-flight chunks on link drop and completes with zero missing', () {
      final scheduler = HyperBeamChunkScheduler(
        totalChunks: 5,
        links: const [
          HyperBeamLink(id: 'usb0', throughputBytesPerSec: 40 * 1024 * 1024),
          HyperBeamLink(id: 'wifi0', throughputBytesPerSec: 80 * 1024 * 1024),
        ],
      );

      final c0 = scheduler.assignNextChunk('usb0')!;
      final c1 = scheduler.assignNextChunk('wifi0')!;
      final c2 = scheduler.assignNextChunk('usb0')!;
      expect([c0, c1, c2], [0, 1, 2]);
      expect(scheduler.inFlightCount, 3);

      // wifi0 drops while chunk 1 is in flight -> must requeue.
      final requeued = scheduler.requeueInFlight('wifi0');
      expect(requeued, 1);

      scheduler.markAcked(c0);
      scheduler.markAcked(c2);

      final drained = <int>[];
      while (true) {
        final next = scheduler.assignNextChunk('usb0');
        if (next == null) break;
        drained.add(next);
        scheduler.markAcked(next);
      }

      expect(drained, [1, 3, 4]);
      expect(scheduler.missingCount, 0);
      expect(scheduler.inFlightCount, 0);
      expect(scheduler.isComplete, isTrue);
    });
  });
}
