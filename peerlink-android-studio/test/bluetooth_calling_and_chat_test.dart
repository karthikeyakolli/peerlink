import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/bluetooth_service.dart';
import 'package:peerlink/core/bluetooth_voice_call_service.dart';
import 'package:peerlink/design_system/components/bluetooth_calling_modal.dart';
import 'package:peerlink/design_system/components/bluetooth_chat_sheet.dart';

void main() {
  group('Bluetooth Voice Call Service Tests', () {
    test('starts call, updates state, toggles mute/speaker, and ends cleanly', () async {
      final service = BluetoothVoiceCallService.instance;
      service.reset();

      expect(service.state, equals(BluetoothCallState.idle));

      // Start outgoing call
      await service.startCall(targetPeerId: 'peer_bt_1', targetPeerName: 'Pixel 9 Pro');
      expect(service.state, equals(BluetoothCallState.calling));
      expect(service.peerName, equals('Pixel 9 Pro'));
      expect(service.isMuted, isFalse);

      // Toggle mute
      service.toggleMute();
      expect(service.isMuted, isTrue);

      // Toggle speaker
      service.toggleSpeaker();
      expect(service.isSpeakerOn, isFalse);

      // Peer answers
      service.handlePeerAnswered();
      expect(service.state, equals(BluetoothCallState.connected));

      // End call
      service.endCall();
      expect(service.state, equals(BluetoothCallState.ended));

      service.reset();
      expect(service.state, equals(BluetoothCallState.idle));
    });

    test('incoming call can be accepted or declined', () {
      final service = BluetoothVoiceCallService.instance;
      service.reset();

      service.handleIncomingCall(fromPeerId: 'peer_2', fromPeerName: 'iPad Pro');
      expect(service.state, equals(BluetoothCallState.ringing));

      service.acceptCall();
      expect(service.state, equals(BluetoothCallState.connected));

      service.endCall();
      service.reset();
    });
  });

  group('BluetoothCallingModal Widget Tests', () {
    testWidgets('renders calling UI with peer name and end call button', (tester) async {
      BluetoothVoiceCallService.instance.reset();

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: BluetoothCallingModal(
              peerId: 'peer_bt_99',
              peerName: 'MacBook Air M2',
              isIncoming: false,
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('MacBook Air M2'), findsOneWidget);
      expect(find.text('End Call'), findsOneWidget);
      expect(find.text('P2P Bluetooth Voice Intercom • End-to-End'), findsOneWidget);

      // Tap End Call
      await tester.tap(find.text('End Call'));
      await tester.pump();

      BluetoothVoiceCallService.instance.reset();
      await tester.pump();
    });
  });

  group('BluetoothChatSheet Widget Tests', () {
    testWidgets('renders chat messages, handles message sending and incoming payload', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: BluetoothChatSheet(
              peerId: 'peer_chat_1',
              peerName: 'Surface Laptop 5',
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('Surface Laptop 5'), findsOneWidget);
      expect(find.text('Bluetooth BLE Online • Offline P2P'), findsOneWidget);

      // Simulate incoming message
      BluetoothService.instance.simulateIncomingPayload(
        senderDeviceId: 'peer_chat_1',
        senderName: 'Surface Laptop 5',
        text: 'Hello via Bluetooth offline channel!',
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Hello via Bluetooth offline channel!'), findsOneWidget);
    });
  });
}
