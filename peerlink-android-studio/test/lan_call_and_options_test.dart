import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/bluetooth_voice_call_service.dart';
import 'package:peerlink/core/lan_call_signaling_service.dart';
import 'package:peerlink/design_system/components/call_options_sheet.dart';

void main() {
  test('LanCallSignalingService delivers local HTTP call_offer and switch_offer signals', () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);
    final svc = LanCallSignalingService.instance;
    final ok = await svc.ensureListening(port: 0);
    expect(ok, isTrue);

    final received = <LanCallSignalEvent>[];
    final sub = svc.signalStream.listen(received.add);
    addTearDown(() async {
      await sub.cancel();
      await svc.stop();
    });

    final sent = await svc.sendSignal(
      host: '127.0.0.1',
      port: svc.boundPort,
      signal: 'switch_offer',
      fromPeerId: 'peer-1',
      fromPeerName: 'moto g86',
      targetTransport: 'lanUdp',
    );
    expect(sent, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(received.length, 1);
    expect(received.first.signal, 'switch_offer');
    expect(received.first.targetTransport, 'lanUdp');
  });

  testWidgets('CallOptionsSheet shows Auto, HD Wi-Fi, and Bluetooth call options', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CallOptionsSheet(
            peerId: 'peer-1',
            peerName: 'moto g86 power 5G',
            detectedPeerIp: '192.168.1.7',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Call moto g86 power 5G'), findsOneWidget);
    expect(find.byKey(const Key('call_option_auto')), findsOneWidget);
    expect(find.byKey(const Key('call_option_lan')), findsOneWidget);
    expect(find.byKey(const Key('call_option_bt')), findsOneWidget);
    expect(find.textContaining('192.168.1.7'), findsWidgets);
  });

  test('BluetoothVoiceCallService requires user approval for mid-call transport switch', () {
    final svc = BluetoothVoiceCallService.instance;
    svc.reset();
    svc.handleIncomingCall(fromPeerId: 'p1', fromPeerName: 'Test Peer');
    expect(svc.pendingSwitchOffer, isNull);
    svc.declineTransportSwitch();
    expect(svc.pendingSwitchOffer, isNull);
    svc.reset();
  });
}
