import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/peer_room_service.dart';

void main() {
  test('PeerRoomService live loopback: create, join, message, file broadcast, token 403, close', () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    final service = PeerRoomService.instance;
    final session = service.createRoom(
      roomName: 'Loopback Test Room',
      hostDeviceId: 'host-dev-1',
    );
    final pin = session.pin;

    try {
      expect(pin.length, 4);
      expect(session.streamToken, isNotNull);
      expect(session.streamToken!.isNotEmpty, isTrue);

      // Give the async HTTP server bind a moment to finish on localhost.
      await Future<void>.delayed(const Duration(milliseconds: 250));

      // Join a second member via the real room API.
      final joined = service.joinRoom(
        pin: pin,
        deviceId: 'peer-dev-2',
        deviceName: 'Pixel Test Phone',
      );
      expect(joined, isNotNull);
      expect(joined!.members.any((m) => m.deviceId == 'peer-dev-2'), isTrue);

      // Send a message and verify it is recorded.
      final msg = service.sendRoomMessage(
        pin: pin,
        senderId: 'peer-dev-2',
        senderName: 'Pixel Test Phone',
        text: 'Hello from loopback',
      );
      expect(msg, isNotNull);
      expect(session.messages.any((m) => m.text == 'Hello from loopback'), isTrue);

      // Broadcast a file and verify it is recorded.
      final shared = service.broadcastFileToRoom(
        pin: pin,
        senderName: 'Pixel Test Phone',
        fileName: 'clip.mp4',
        fileSizeBytes: 2048,
        filePath: '/tmp/clip.mp4',
      );
      expect(shared, isNotNull);
      expect(session.sharedFiles.any((f) => f.fileName == 'clip.mp4'), isTrue);

      // Verify HTTP loopback state endpoint and streamToken authorization.
      final port = service.boundPort;
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
      try {
        // 1) GET /room/<pin> returns current room state.
        final stateReq = await client.getUrl(Uri.parse('http://127.0.0.1:$port/room/$pin'));
        final stateResp = await stateReq.close().timeout(const Duration(seconds: 3));
        final stateBody = await stateResp.transform(utf8.decoder).join();
        expect(stateResp.statusCode, HttpStatus.ok);
        final decoded = jsonDecode(stateBody) as Map<String, dynamic>;
        expect(decoded['pin'], pin);
        expect((decoded['members'] as List).length, 1);
        expect((decoded['messages'] as List).length, 1);
        expect((decoded['sharedFiles'] as List).length, 1);

        // 2) GET /room/<pin>/watch with missing token is rejected with 403.
        final noTokReq = await client.getUrl(Uri.parse('http://127.0.0.1:$port/room/$pin/watch'));
        final noTokResp = await noTokReq.close().timeout(const Duration(seconds: 3));
        await noTokResp.drain();
        expect(noTokResp.statusCode, HttpStatus.forbidden);

        // 3) GET /room/<pin>/watch with wrong token is rejected with 403.
        final badTokReq = await client.getUrl(
          Uri.parse('http://127.0.0.1:$port/room/$pin/watch?token=invalid_token'),
        );
        final badTokResp = await badTokReq.close().timeout(const Duration(seconds: 3));
        await badTokResp.drain();
        expect(badTokResp.statusCode, HttpStatus.forbidden);

        // 4) GET /room/<pin>/watch with valid streamToken succeeds with 200.
        final okTokReq = await client.getUrl(
          Uri.parse('http://127.0.0.1:$port/room/$pin/watch?token=${session.streamToken}'),
        );
        final okTokResp = await okTokReq.close().timeout(const Duration(seconds: 3));
        await okTokResp.drain();
        expect(okTokResp.statusCode, HttpStatus.ok);
      } finally {
        client.close(force: true);
      }
    } finally {
      service.closeRoom(pin);
      HttpOverrides.global = prevOverrides;
    }

    expect(service.getRoom(pin), isNull);
  });
}
