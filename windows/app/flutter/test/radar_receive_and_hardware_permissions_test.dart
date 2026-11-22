import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/design_system/components/radar_sonar_view.dart';
import 'package:peerlink/design_system/components/contextual_share_sheet.dart';
import 'package:peerlink/design_system/components/hardware_access_card.dart';
import 'package:peerlink/design_system/components/qr_pairing_sheet.dart';
import 'package:peerlink/design_system/components/bluetooth_share_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Receive Radar & Hardware Permissions UX Tests', () {
    testWidgets('RadarSonarView displays local device prominently with discoverable status in receive mode',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 700,
              child: RadarSonarView(
                isReceiving: true,
                localDeviceName: 'Pixel 9 Pro Receiver',
                discoveredPeers: const [],
                onPeerSelected: (_) {},
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Center node displays local device name
      expect(find.text('Pixel 9 Pro Receiver'), findsOneWidget);

      // Local device displays discoverable 'Visible to Senders' badge
      expect(find.text('Visible to Senders'), findsOneWidget);

      // Top status row displays broadcasting state
      expect(find.text('Broadcasting on radar...'), findsOneWidget);

      // Empty discovery banner shows ready to receive message
      expect(find.text('Visible to nearby senders • Ready to receive'), findsOneWidget);
    });

    testWidgets('RadarSonarView shows action options under radar canvas: Scan QR, Show My QR, Add IP',
        (tester) async {
      bool scanQrTapped = false;
      bool showMyQrTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 700,
              child: RadarSonarView(
                isReceiving: true,
                localDeviceName: 'Receiver PC',
                discoveredPeers: const [],
                onPeerSelected: (_) {},
                onQrScanPressed: () {
                  scanQrTapped = true;
                },
                onShowMyQrPressed: () {
                  showMyQrTapped = true;
                },
                onAddManualEndpoint: (ip, port, name) {},
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Prominent Scan QR button under radar
      final scanQrButton = find.byKey(const Key('radar_scan_qr_button'));
      expect(scanQrButton, findsOneWidget);
      expect(find.text('Scan Sender QR Code to Pair & Receive'), findsOneWidget);

      // Secondary action options under radar
      final showMyQrButton = find.byKey(const Key('radar_show_my_qr_button'));
      expect(showMyQrButton, findsOneWidget);
      expect(find.text('Show My QR Code'), findsOneWidget);

      final addIpButton = find.byKey(const Key('radar_add_ip_button'));
      expect(addIpButton, findsOneWidget);
      expect(find.text('Add IP Address'), findsOneWidget);

      // Tap scan QR button and verify callback triggers
      await tester.tap(scanQrButton);
      await tester.pump();
      expect(scanQrTapped, isTrue);

      // Tap show my QR button and verify callback triggers
      await tester.tap(showMyQrButton);
      await tester.pump();
      expect(showMyQrTapped, isTrue);
    });

    testWidgets('ContextualShareSheet.showReceiveRadar launches receive modal with radar and scan QR under it',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  key: const Key('open_receive_radar_btn'),
                  onPressed: () => ContextualShareSheet.showReceiveRadar(ctx),
                  child: const Text('Open Receive Radar'),
                ),
              ),
            ),
          ),
        ),
      );

      // Tap to open Receive Radar
      await tester.tap(find.byKey(const Key('open_receive_radar_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Modal title and subtitle
      expect(find.text('Waiting to Receive Files'), findsOneWidget);
      expect(find.text('Visible to nearby PeerLink devices • Broadcasting on radar'), findsOneWidget);

      // The radar shows the local device as visible to senders
      expect(find.text('Visible to Senders'), findsOneWidget);

      // Scan Sender QR button under radar is present
      expect(find.byKey(const Key('radar_scan_qr_button')), findsOneWidget);
      expect(find.text('Scan Sender QR Code to Pair & Receive'), findsOneWidget);
    });

    testWidgets('HardwareAccessStatusBadge renders Verified, Requesting, and Action Required correctly',
        (tester) async {
      bool tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const HardwareAccessStatusBadge(
                  type: HardwareAccessType.camera,
                  isVerified: true,
                ),
                const HardwareAccessStatusBadge(
                  type: HardwareAccessType.nearby,
                  isVerified: false,
                  isRequesting: true,
                ),
                HardwareAccessStatusBadge(
                  type: HardwareAccessType.notifications,
                  isVerified: false,
                  isRequesting: false,
                  onTap: () => tapped = true,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pump();

      // Verified badge
      expect(find.text('Camera: Verified'), findsOneWidget);

      // Requesting badge
      expect(find.text('Nearby P2P: Requesting...'), findsOneWidget);

      // Action Required badge
      expect(find.text('Notifications: Action Required'), findsOneWidget);

      // Tap action required
      await tester.tap(find.text('Notifications: Action Required'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('HardwareAccessInlineBanner renders verified state vs missing warning banner with CTA',
        (tester) async {
      bool grantCalled = false;

      // 1. Missing permissions test
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HardwareAccessInlineBanner(
              featureName: 'Receive Mode',
              requiredTypes: const [
                HardwareAccessType.nearby,
                HardwareAccessType.camera,
                HardwareAccessType.notifications,
              ],
              permissions: const {
                'nearbyDevices': true,
                'camera': false,
                'notifications': false,
              },
              onGrantRequested: () => grantCalled = true,
            ),
          ),
        ),
      );

      await tester.pump();

      expect(find.byKey(const Key('hardware_access_warning_banner')), findsOneWidget);
      expect(find.text('Hardware Access Required for Receive Mode'), findsOneWidget);
      expect(find.byKey(const Key('hardware_allow_access_btn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('hardware_allow_access_btn')));
      await tester.pump();
      expect(grantCalled, isTrue);

      // 2. All verified permissions test
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HardwareAccessInlineBanner(
              featureName: 'Receive Mode',
              requiredTypes: const [
                HardwareAccessType.nearby,
                HardwareAccessType.camera,
                HardwareAccessType.notifications,
              ],
              permissions: const {
                'nearbyDevices': true,
                'camera': true,
                'notifications': true,
              },
              onGrantRequested: () {},
            ),
          ),
        ),
      );

      await tester.pump();

      expect(find.text('Hardware Access Verified • Receive Mode ready'), findsOneWidget);
      expect(find.text('Camera: Verified'), findsOneWidget);
      expect(find.text('Nearby P2P: Verified'), findsOneWidget);
      expect(find.text('Notifications: Verified'), findsOneWidget);
    });

    testWidgets('HardwareAccessGate displays security guidance and allow button for missing camera',
        (tester) async {
      bool allowPressed = false;
      bool manualPressed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HardwareAccessGate(
              type: HardwareAccessType.camera,
              featureName: 'Optical QR Scanner',
              onAllowPressed: () => allowPressed = true,
              onSecondaryAction: () => manualPressed = true,
              secondaryActionLabel: 'Switch to Manual Entry',
            ),
          ),
        ),
      );

      await tester.pump();

      expect(find.text('Camera Optical Scanner Required'), findsOneWidget);
      expect(find.byKey(const Key('hardware_gate_allow_btn')), findsOneWidget);
      expect(find.text('Switch to Manual Entry'), findsOneWidget);

      await tester.tap(find.byKey(const Key('hardware_gate_allow_btn')));
      await tester.pump();
      expect(allowPressed, isTrue);

      await tester.tap(find.text('Switch to Manual Entry'));
      await tester.pump();
      expect(manualPressed, isTrue);
    });

    testWidgets('HardwareAccessCenterCard renders all 6 hardware access categories and refresh option',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HardwareAccessCenterCard(),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Hardware Access & Readiness'), findsOneWidget);
      expect(find.text('Camera Optical Scanner'), findsOneWidget);
      expect(find.text('Nearby Devices & Wi-Fi Direct'), findsOneWidget);
      expect(find.text('Transfer Notifications'), findsOneWidget);
      expect(find.text('Bluetooth Discovery & Beam'), findsOneWidget);
      expect(find.text('Storage & Vault Access'), findsOneWidget);
      expect(find.text('Local Network Sockets'), findsOneWidget);
    });

    testWidgets('QrPairingSheet scanner tab surfaces camera hardware verified status badge',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 500,
              height: 700,
              child: QrPairingSheet(
                deviceName: 'Desktop Receiver',
                peerId: 'peer_123',
                fingerprint: 'ed25519:test_fingerprint',
                initialTab: 1, // Scan tab
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Verifies Camera badge is displayed
      expect(find.byKey(const Key('hardware_badge_camera')), findsOneWidget);
      expect(find.text('Camera: Verified'), findsOneWidget);
    });

    testWidgets('BluetoothShareModal displays Bluetooth hardware access banner',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 500,
              height: 600,
              child: BluetoothShareModal(),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verifies Bluetooth offline beam header
      expect(find.text('Bluetooth Offline Beam'), findsOneWidget);
      // Verifies hardware access banner for Bluetooth Beam
      expect(find.text('Hardware Access Verified • Bluetooth Beam ready'), findsOneWidget);
      expect(find.text('Bluetooth: Verified'), findsOneWidget);
    });
  });
}
