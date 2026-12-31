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
      expect(find.text('1 item · 25.0 MB'), findsOneWidget);
    });

    testWidgets('Renders radar sonar scanning section and discovered peers', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pump();

      expect(find.byKey(const Key('send_radar_canvas')), findsOneWidget);
      expect(find.text('Scanning nearby…'), findsWidgets);
      expect(find.byKey(const Key('send_radar_node_mock_peer_pixel')), findsOneWidget);
      expect(find.byKey(const Key('send_radar_peers_count')), findsOneWidget);
      expect(find.text('Pixel 8 Pro (Nearby)'), findsOneWidget);
      expect(find.text('Windows Desktop (Living Room)'), findsOneWidget);
    });

    testWidgets('Moves EXIF scrubber and fallback options into More Options menu', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pump();

      final moreBtn = find.byKey(const Key('send_radar_more_options_button'));
      expect(moreBtn, findsOneWidget);

      await tester.tap(moreBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('QR Pair'), findsOneWidget);
      expect(find.text('Web Beam (Browser)'), findsOneWidget);
      expect(find.text('Local Hotspot'), findsOneWidget);
      expect(find.text('Connect by IP Address'), findsOneWidget);
      expect(find.text('Scrub photo EXIF metadata'), findsOneWidget);

      await tester.tap(find.text('Scrub photo EXIF metadata'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(moreBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final CheckedPopupMenuItem<String> exifItem = tester.widget(
        find.ancestor(
          of: find.text('Scrub photo EXIF metadata'),
          matching: find.byType(CheckedPopupMenuItem<String>),
        ),
      );
      expect(exifItem.checked, isTrue);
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

    testWidgets('Tapping a peer avatar node on the radar initiates transfer', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pump();

      final node = find.byKey(const Key('send_radar_node_mock_peer_pixel'));
      expect(node, findsOneWidget);

      await tester.tap(node);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Sending 1 item(s) to Pixel 8 Pro (Nearby)'), findsOneWidget);
    });
  });
}
