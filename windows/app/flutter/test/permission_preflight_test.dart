import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/permission_preflight.dart';
import 'package:peerlink/design_system/components/permission_readiness_sheet.dart';

void main() {
  group('PermissionSnapshot', () {
    test('evaluates storage, wifi, hotspot, bluetooth, mic, and anyTransport accurately', () {
      const snap = PermissionSnapshot(
        permissions: {
          'storage': true,
          'nearbyDevices': true,
          'localNetwork': true,
          'bluetooth': false,
          'camera': true,
          'microphone': false,
          'notifications': true,
        },
        hardware: {
          'wifiEnabled': true,
          'hotspotEnabled': false,
          'bluetoothEnabled': false,
        },
      );

      expect(snap.isSatisfied(PeerLinkCapability.storage), isTrue);
      expect(snap.isSatisfied(PeerLinkCapability.wifi), isTrue);
      expect(snap.isSatisfied(PeerLinkCapability.hotspot), isFalse);
      expect(snap.isSatisfied(PeerLinkCapability.bluetooth), isFalse);
      expect(snap.isSatisfied(PeerLinkCapability.microphone), isFalse);
      expect(snap.isSatisfied(PeerLinkCapability.camera), isTrue);
      expect(snap.isSatisfied(PeerLinkCapability.anyTransport), isTrue);

      expect(snap.statusLabel(PeerLinkCapability.wifi), 'Wi-Fi ON');
      expect(snap.statusLabel(PeerLinkCapability.hotspot), 'Hotspot OFF');
      expect(snap.statusLabel(PeerLinkCapability.bluetooth), 'Permission needed');
      expect(snap.statusLabel(PeerLinkCapability.anyTransport), 'Wi-Fi Ready');

      expect(
        snap.missingAndroidPermissions({
          PeerLinkCapability.bluetooth,
          PeerLinkCapability.microphone,
        }),
        containsAll(['bluetooth', 'microphone']),
      );
    });

    test('anyTransport fails when all radios are off', () {
      const snap = PermissionSnapshot(
        permissions: {
          'nearbyDevices': true,
          'bluetooth': true,
          'localNetwork': true,
        },
        hardware: {
          'wifiEnabled': false,
          'hotspotEnabled': false,
          'bluetoothEnabled': false,
        },
      );

      expect(snap.isSatisfied(PeerLinkCapability.anyTransport), isFalse);
      expect(snap.statusLabel(PeerLinkCapability.anyTransport), 'No connection ON');
    });
  });

  group('PermissionReadinessSheet', () {
    testWidgets('renders required capabilities with live status and action buttons', (tester) async {
      const snap = PermissionSnapshot(
        permissions: {
          'storage': true,
          'nearbyDevices': true,
          'localNetwork': true,
          'bluetooth': false,
          'microphone': false,
        },
        hardware: {
          'wifiEnabled': false,
          'hotspotEnabled': false,
          'bluetoothEnabled': false,
        },
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PermissionReadinessSheet(
              required: {
                PeerLinkCapability.storage,
                PeerLinkCapability.wifi,
                PeerLinkCapability.bluetooth,
                PeerLinkCapability.microphone,
              },
              initialSnapshot: snap,
              actionLabel: 'Start BT Call',
            ),
          ),
        ),
      );

      expect(find.text('Permissions & Connectivity'), findsOneWidget);
      expect(find.text('Required before: Start BT Call'), findsOneWidget);
      expect(find.text('Storage Access'), findsOneWidget);
      expect(find.text('Wi-Fi / LAN'), findsOneWidget);
      expect(find.text('Bluetooth'), findsOneWidget);
      expect(find.text('Microphone'), findsOneWidget);
      expect(find.text('Allowed'), findsOneWidget);
      expect(find.text('Wi-Fi OFF'), findsOneWidget);
      expect(find.text('Re-check'), findsOneWidget);
    });
  });
}
