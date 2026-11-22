import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/design_system/components/radar_sonar_view.dart';
import 'package:peerlink/design_system/components/contextual_share_sheet.dart';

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
  });
}
