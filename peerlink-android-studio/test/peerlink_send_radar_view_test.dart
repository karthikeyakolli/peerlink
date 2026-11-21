import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/features/share/peerlink_send_radar_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget buildTestWidget({List<String>? selectedPaths}) {
    return MaterialApp(
      home: PeerLinkSendRadarView(
        selectedPaths: selectedPaths ?? ['/storage/emulated/0/DCIM/Camera/IMG_20261120_RAW.dng'],
      ),
    );
  }

  group('PeerLinkSendRadarView — Stitch Send Radar Parity Suite', () {
    testWidgets('Renders header with title, subtitle, back button, and summary badge', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pump();

      expect(find.byKey(const Key('send_radar_back_button')), findsOneWidget);
      expect(find.byKey(const Key('send_radar_title')), findsOneWidget);
      expect(find.text('Choose recipient peer'), findsOneWidget);
      expect(find.byKey(const Key('send_radar_subtitle')), findsOneWidget);
      expect(find.text('1 items · 25.0 MB'), findsOneWidget);
    });

    testWidgets('Renders radar sonar scanning section and discovered peers', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pump();

      expect(find.text('Visible to nearby PeerLink devices'), findsOneWidget);
      expect(find.byKey(const Key('send_radar_peers_count')), findsOneWidget);
      expect(find.text('Pixel 8 Pro (Nearby)'), findsOneWidget);
      expect(find.text('Windows Desktop (Living Room)'), findsOneWidget);
    });

    testWidgets('Renders EXIF privacy scrubber toggle and fallback transfer buttons', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pump();

      expect(find.byKey(const Key('send_radar_exif_toggle')), findsOneWidget);
      expect(find.text('Scrub photo EXIF metadata (GPS/Camera)'), findsOneWidget);

      expect(find.byKey(const Key('send_radar_qr_button')), findsOneWidget);
      expect(find.byKey(const Key('send_radar_web_beam_button')), findsOneWidget);
      expect(find.byKey(const Key('send_radar_hotspot_button')), findsOneWidget);

      // Toggle EXIF scrubber
      await tester.tap(find.byKey(const Key('send_radar_exif_toggle')));
      await tester.pump();
      final Switch switchWidget = tester.widget(find.byKey(const Key('send_radar_exif_toggle')));
      expect(switchWidget.value, true);
    });

    testWidgets('Tapping Send button on a peer initiates transfer', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pump();

      final beamBtn = find.byKey(const Key('send_radar_beam_button_mock_peer_pixel'));
      expect(beamBtn, findsOneWidget);

      await tester.tap(beamBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Sending 1 item(s) to Pixel 8 Pro (Nearby)'), findsOneWidget);
    });
  });
}
