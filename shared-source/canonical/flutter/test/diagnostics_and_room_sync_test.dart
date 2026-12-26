import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/peer_room_service.dart';
import 'package:peerlink/core/runtime_diagnostics_log.dart';

void main() {
  test('RuntimeDiagnosticsLog enforces bounded ring buffer and tracks last error', () {
    final log = RuntimeDiagnosticsLog.instance;
    log.clear();
    log.info('VOICE', 'Started stream');
    log.error('ROOM', 'Timeout discovering room');
    expect(log.lastErrorMessage, equals('Timeout discovering room'));

    for (var i = 0; i < 150; i++) {
      log.info('TEST', 'entry $i');
    }
    expect(log.entries.length, equals(RuntimeDiagnosticsLog.maxEntries));
    expect(log.entries.last.message, equals('entry 149'));
  });

  test('PeerRoomService returns real join hints and supports HTTP room file broadcast', () async {
    final room = PeerRoomService.instance.createRoom(
      roomName: 'Unit Test Room',
      hostDeviceId: 'host-1',
    );
    final hints = await PeerRoomService.instance.getLocalJoinHints();
    expect(hints, isA<List<String>>());

    final shared = PeerRoomService.instance.broadcastFileToRoom(
      pin: room.pin,
      senderName: 'Host',
      fileName: 'notes.pdf',
      fileSizeBytes: 1024,
      filePath: '/tmp/notes.pdf',
    );
    expect(shared, isNotNull);
    expect(PeerRoomService.instance.getRoom(room.pin)!.sharedFiles.length, equals(1));
    PeerRoomService.instance.closeRoom(room.pin);
  });
}
