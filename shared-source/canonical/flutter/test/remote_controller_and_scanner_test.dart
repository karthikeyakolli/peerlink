import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/remote_presentation_controller_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('peerlink_task5_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  group('RemotePresentationControllerService Tests', () {
    test('constructs and parses slide and media command packets', () {
      final remote = RemotePresentationControllerService.instance;

      Map<String, dynamic>? dispatched;
      remote.onSendCommand = (cmd) => dispatched = cmd;

      // 1. Next slide command
      remote.sendPresentationCommand(PresentationCommand.nextSlide);
      expect(dispatched, isNotNull);
      expect(dispatched!['type'], 'REMOTE_COMMAND');
      expect(dispatched!['command'], 'NEXT_SLIDE');

      // 2. Volume up command
      remote.sendPresentationCommand(PresentationCommand.volumeUp);
      expect(dispatched!['command'], 'VOLUME_UP');

      // 3. Media Play/Pause
      remote.sendPresentationCommand(PresentationCommand.mediaPlayPause);
      expect(dispatched!['command'], 'MEDIA_PLAY_PAUSE');

      // 4. Mouse Move
      remote.sendMouseMove(dx: 15.5, dy: -8.0);
      expect(dispatched!['command'], 'MOUSE_MOVE');
      expect(dispatched!['dx'], 15.5);
      expect(dispatched!['dy'], -8.0);

      // 5. Parse command on host
      final parsed = remote.parseCommand(dispatched!);
      expect(parsed, isNotNull);
      expect(parsed!.command, PresentationCommand.mouseMove);
      expect(parsed.dx, 15.5);
    });
  });
}
