import 'dart:math';
import 'package:flutter/foundation.dart';

class PeerRoomMember {
  final String deviceId;
  final String deviceName;
  final DateTime joinedAt;
  final bool isHost;

  const PeerRoomMember({
    required this.deviceId,
    required this.deviceName,
    required this.joinedAt,
    this.isHost = false,
  });
}

class PeerRoomMessage {
  final String id;
  final String senderId;
  final String senderName;
  final String text;
  final DateTime timestamp;
  final bool isHost;

  const PeerRoomMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.timestamp,
    this.isHost = false,
  });
}

class PeerRoomSharedFile {
  final String id;
  final String fileName;
  final int fileSizeBytes;
  final String senderName;
  final String path;
  final DateTime sharedAt;

  const PeerRoomSharedFile({
    required this.id,
    required this.fileName,
    required this.fileSizeBytes,
    required this.senderName,
    required this.path,
    required this.sharedAt,
  });
}

class PeerRoomSession {
  final String pin;
  final String roomName;
  final String hostDeviceId;
  final List<PeerRoomMember> members;
  final List<PeerRoomMessage> messages;
  final List<PeerRoomSharedFile> sharedFiles;
  final DateTime createdAt;

  PeerRoomSession({
    required this.pin,
    required this.roomName,
    required this.hostDeviceId,
    List<PeerRoomMember>? members,
    List<PeerRoomMessage>? messages,
    List<PeerRoomSharedFile>? sharedFiles,
    DateTime? createdAt,
  })  : members = members ?? [],
        messages = messages ?? [],
        sharedFiles = sharedFiles ?? [],
        createdAt = createdAt ?? DateTime.now();
}

class PeerRoomService extends ChangeNotifier {
  PeerRoomService._();
  static final PeerRoomService instance = PeerRoomService._();

  final Map<String, PeerRoomSession> _activeRooms = {};

  PeerRoomSession createRoom({
    required String roomName,
    required String hostDeviceId,
  }) {
    final rng = Random();
    String pin;
    do {
      pin = (1000 + rng.nextInt(9000)).toString();
    } while (_activeRooms.containsKey(pin));

    final session = PeerRoomSession(
      pin: pin,
      roomName: roomName,
      hostDeviceId: hostDeviceId,
    );
    _activeRooms[pin] = session;
    notifyListeners();
    return session;
  }

  PeerRoomSession? joinRoom({
    required String pin,
    required String deviceId,
    required String deviceName,
  }) {
    final session = _activeRooms[pin.trim()];
    if (session == null) return null;

    final existingIdx = session.members.indexWhere((m) => m.deviceId == deviceId);
    if (existingIdx != -1) {
      session.members[existingIdx] = PeerRoomMember(
        deviceId: deviceId,
        deviceName: deviceName,
        joinedAt: DateTime.now(),
      );
    } else {
      session.members.add(PeerRoomMember(
        deviceId: deviceId,
        deviceName: deviceName,
        joinedAt: DateTime.now(),
      ));
    }

    notifyListeners();
    return session;
  }

  PeerRoomSession? getRoom(String pin) => _activeRooms[pin.trim()];

  Map<String, dynamic> createBroadcastPayload({
    required PeerRoomSession session,
    required String fileName,
    required int fileSizeBytes,
  }) {
    return {
      'type': 'PEERROOM_BROADCAST',
      'pin': session.pin,
      'roomName': session.roomName,
      'fileName': fileName,
      'fileSizeBytes': fileSizeBytes,
      'recipientCount': session.members.length,
      'recipients': session.members.map((m) => m.deviceId).toList(),
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
  }

  PeerRoomMessage? sendRoomMessage({
    required String pin,
    required String senderId,
    required String senderName,
    required String text,
    bool isHost = false,
  }) {
    final session = _activeRooms[pin.trim()];
    if (session == null) return null;
    final msg = PeerRoomMessage(
      id: 'msg-${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
      senderId: senderId,
      senderName: senderName,
      text: text,
      timestamp: DateTime.now(),
      isHost: isHost,
    );
    session.messages.add(msg);
    notifyListeners();
    return msg;
  }

  PeerRoomSharedFile? broadcastFileToRoom({
    required String pin,
    required String senderName,
    required String fileName,
    required int fileSizeBytes,
    required String filePath,
  }) {
    final session = _activeRooms[pin.trim()];
    if (session == null) return null;
    final shared = PeerRoomSharedFile(
      id: 'file-${DateTime.now().millisecondsSinceEpoch}',
      fileName: fileName,
      fileSizeBytes: fileSizeBytes,
      senderName: senderName,
      path: filePath,
      sharedAt: DateTime.now(),
    );
    session.sharedFiles.add(shared);
    notifyListeners();
    return shared;
  }

  void closeRoom(String pin) {
    _activeRooms.remove(pin.trim());
    notifyListeners();
  }
}
