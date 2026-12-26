import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/bluetooth_service.dart';
import 'package:peerlink/core/mesh_chat_service.dart';
import 'package:peerlink/core/peer_room_service.dart';
import 'package:peerlink/features/mesh/mesh_chat_home_screen.dart';

void main() {
  test('Bluetooth filter hides earbuds/speakers and keeps phones & laptops', () {
    expect(BluetoothService.isChatCapableDeviceName('moto g max'), isTrue);
    expect(BluetoothService.isChatCapableDeviceName('OPPO K13 5G'), isTrue);
    expect(BluetoothService.isChatCapableDeviceName('POCO X7 Pro'), isTrue);
    expect(BluetoothService.isChatCapableDeviceName('LAPTOP-6LHAR37G'), isTrue);

    expect(BluetoothService.isChatCapableDeviceName('Airdopes Loop'), isFalse);
    expect(BluetoothService.isChatCapableDeviceName('realme Buds T200 Lite'), isFalse);
    expect(BluetoothService.isChatCapableDeviceName('AirPods Pro'), isFalse);
    expect(BluetoothService.isChatCapableDeviceName('JBL Flip 6 Speaker'), isFalse);
  });

  test('PeerRoomService creates and joins rooms via local HTTP endpoint', () async {
    final svc = PeerRoomService.instance;
    final room = svc.createRoom(roomName: 'QA Room', hostDeviceId: 'host-1');
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final joined = await svc.joinRoomRemote(
      pin: room.pin,
      deviceId: 'guest-1',
      deviceName: 'moto g max',
      hostHintIp: '127.0.0.1:${PeerRoomService.defaultHttpPort}',
    );
    expect(joined, isNotNull);
    expect(joined!.pin, room.pin);
    expect(joined.roomName, 'QA Room');
    expect(joined.members.any((m) => m.deviceId == 'guest-1'), isTrue);
    svc.closeRoom(room.pin);
  });

  test('MeshStatus and MeshPeerRecord parse native maps accurately', () {
    final status = MeshStatus.fromMap({
      'state': 'running',
      'isRunning': true,
      'discoveredPeerCount': 2,
      'connectedPeerCount': 1,
      'bitchatPeerId': '0123456789abcdef',
    });
    expect(status.isRunning, isTrue);
    expect(status.discoveredPeerCount, 2);
    expect(status.bitchatPeerId, '0123456789abcdef');

    final peer = MeshPeerRecord.fromMap({
      'id': 'peer1',
      'address': 'AA:BB:CC:DD:EE:FF',
      'name': 'Bitchat Phone',
      'protocol': 'BITCHAT_COMPAT',
      'rssi': -58,
      'isConnected': true,
      'isAuthenticated': true,
      'isVerified': false,
    });
    expect(peer.protocol, MeshProtocolFamily.bitchatCompat);
    expect(peer.signalLabel, 'Strong');
    expect(peer.isAuthenticated, isTrue);
    expect(peer.isVerified, isFalse);
  });

  testWidgets('MeshChatHomeScreen renders protocol filters and public channels', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MeshChatHomeScreen()));
    await tester.pump();

    expect(find.text('Mesh Chat'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('PeerLink'), findsOneWidget);
    expect(find.text('Bitchat'), findsOneWidget);
    expect(find.text('PeerLink Mesh'), findsOneWidget);
    expect(find.text('Bitchat Mesh'), findsOneWidget);
    expect(find.text('No mesh conversations yet'), findsOneWidget);
  });
}
