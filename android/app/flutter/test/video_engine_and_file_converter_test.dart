import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/video_engine_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('peerlink_converter_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  group('VideoEngineController Tests', () {
    test('initializes with default values and allows playback speed changes', () {
      final controller = VideoEngineController(
        duration: const Duration(seconds: 120),
      );

      expect(controller.playbackSpeed, 1.0);
      expect(controller.isLooping, isFalse);
      expect(controller.aspectRatioMode, VideoAspectRatioMode.fit);
      expect(controller.currentPosition, Duration.zero);

      controller.setPlaybackSpeed(1.5);
      expect(controller.playbackSpeed, 1.5);

      controller.setPlaybackSpeed(0.5);
      expect(controller.playbackSpeed, 0.5);

      controller.setPlaybackSpeed(2.0);
      expect(controller.playbackSpeed, 2.0);
    });

    test('seeks relatively with forward and backward boundaries clamped', () {
      final controller = VideoEngineController(
        duration: const Duration(seconds: 100),
      );

      // Seek forward 10s
      controller.seekRelative(const Duration(seconds: 10));
      expect(controller.currentPosition, const Duration(seconds: 10));

      // Seek forward 30s
      controller.seekRelative(const Duration(seconds: 30));
      expect(controller.currentPosition, const Duration(seconds: 40));

      // Seek backward 10s
      controller.seekRelative(const Duration(seconds: -10));
      expect(controller.currentPosition, const Duration(seconds: 30));

      // Seek backward 50s -> should clamp to 0
      controller.seekRelative(const Duration(seconds: -50));
      expect(controller.currentPosition, Duration.zero);

      // Seek forward 150s -> should clamp to duration (100s)
      controller.seekRelative(const Duration(seconds: 150));
      expect(controller.currentPosition, const Duration(seconds: 100));
    });

    test('toggles aspect ratio modes cyclically', () {
      final controller = VideoEngineController(duration: const Duration(seconds: 60));
      expect(controller.aspectRatioMode, VideoAspectRatioMode.fit);

      controller.toggleAspectRatio();
      expect(controller.aspectRatioMode, VideoAspectRatioMode.fill);

      controller.toggleAspectRatio();
      expect(controller.aspectRatioMode, VideoAspectRatioMode.sixteenNine);

      controller.toggleAspectRatio();
      expect(controller.aspectRatioMode, VideoAspectRatioMode.fourThree);

      controller.toggleAspectRatio();
      expect(controller.aspectRatioMode, VideoAspectRatioMode.original);

      controller.toggleAspectRatio();
      expect(controller.aspectRatioMode, VideoAspectRatioMode.fit);
    });

    test('parses SRT subtitle cues and returns active subtitle for current position', () {
      const srtContent = '''
1
00:00:05,000 --> 00:00:09,500
Hello and welcome to PeerLink!

2
00:00:10,000 --> 00:00:15,000
True local-first peer-to-peer sharing.
No cloud required.

3
00:00:20,000 --> 00:00:25,000
Enjoy the show!
''';

      final controller = VideoEngineController(duration: const Duration(seconds: 60));
      controller.loadSubtitlesFromString(srtContent);

      expect(controller.subtitles.length, 3);

      // At 2 seconds -> no subtitle
      expect(controller.getSubtitleAt(const Duration(seconds: 2)), isNull);

      // At 7 seconds -> Cue 1
      expect(controller.getSubtitleAt(const Duration(seconds: 7)), 'Hello and welcome to PeerLink!');

      // At 9.8 seconds -> between cues -> null
      expect(controller.getSubtitleAt(const Duration(milliseconds: 9800)), isNull);

      // At 12 seconds -> Cue 2
      expect(
        controller.getSubtitleAt(const Duration(seconds: 12)),
        'True local-first peer-to-peer sharing.\nNo cloud required.',
      );

      // At 22 seconds -> Cue 3
      expect(controller.getSubtitleAt(const Duration(seconds: 22)), 'Enjoy the show!');
    });

    test('auto-detects companion srt file next to video', () {
      final videoFile = File('${tempDir.path}/presentation.mp4')..writeAsStringSync('dummy video');
      final srtFile = File('${tempDir.path}/presentation.srt')..writeAsStringSync('''
1
00:00:01,000 --> 00:00:04,000
Opening Title
''');

      final detected = VideoEngineController.findCompanionSubtitlePath(videoFile.path);
      expect(detected != null, isTrue);
      expect(File(detected!).existsSync(), isTrue);
      expect(detected!.toLowerCase().endsWith('presentation.srt'), isTrue);

      final controller = VideoEngineController(duration: const Duration(seconds: 30));
      final loaded = controller.loadSubtitleFromFileSync(detected!);
      expect(loaded, isTrue);
      expect(controller.getSubtitleAt(const Duration(seconds: 2)), 'Opening Title');
    });
  });
}
