import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/features/share/peerlink_send_select_view.dart';
import 'package:peerlink/features/share/peerlink_send_radar_view.dart';
import 'package:peerlink/core/received_files_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testItems = [
    const SendSelectItem(
      path: '/storage/emulated/0/DCIM/Camera/IMG_20261120_RAW.dng',
      name: 'IMG_20261120_RAW.dng',
      sizeMb: 28.4,
      origin: 'Camera',
      category: ReceivedFileCategory.photos,
      isSample: true,
    ),
    const SendSelectItem(
      path: '/storage/emulated/0/Movies/Kyoto_Highlight_4K.mp4',
      name: 'Kyoto_Highlight_4K.mp4',
      sizeMb: 842.0,
      origin: 'Videos',
      category: ReceivedFileCategory.videos,
      isSample: true,
    ),
    const SendSelectItem(
      path: '/storage/emulated/0/Download/Architecture_Notes_v4.pdf',
      name: 'Architecture_Notes_v4.pdf',
      sizeMb: 4.6,
      origin: 'Downloads',
      category: ReceivedFileCategory.documents,
      isSample: true,
    ),
    const SendSelectItem(
      path: '/storage/emulated/0/Documents/Design_Assets_Export.zip',
      name: 'Design_Assets_Export.zip',
      sizeMb: 124.5,
      origin: 'Documents',
      category: ReceivedFileCategory.archives,
      isSample: true,
    ),
  ];

  Widget buildTestWidget({
    List<String>? initialSelectedPaths,
    List<SendSelectItem>? customItems,
    void Function(List<String>)? onPeerSelectCompleted,
  }) {
    return MaterialApp(
      home: PeerLinkSendSelectView(
        initialSelectedPaths: initialSelectedPaths,
        customItems: customItems ?? testItems,
        onPeerSelectCompleted: onPeerSelectCompleted,
      ),
    );
  }

  group('PeerLinkSendSelectView — Stitch UI/UX Design Parity Suite', () {
    testWidgets('Header renders title, subtitle, back button, and Select all toggle', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('send_select_back_button')), findsOneWidget);
      expect(find.byKey(const Key('send_select_title')), findsOneWidget);
      expect(find.text('Select items to send'), findsOneWidget);
      expect(find.byKey(const Key('send_select_subtitle')), findsOneWidget);
      expect(find.text('Operation: SEND (copy once)'), findsOneWidget);
      expect(find.byKey(const Key('send_select_all_toggle')), findsOneWidget);
      expect(find.byKey(const Key('send_select_browse_button')), findsOneWidget);
      expect(find.byKey(const Key('send_select_search_toggle')), findsOneWidget);
    });

    testWidgets('Renders all 6 category tabs: Apps, Photos, Videos, Audio, Documents, Files', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('send_cat_apps')), findsOneWidget);
      expect(find.byKey(const Key('send_cat_photos')), findsOneWidget);
      expect(find.byKey(const Key('send_cat_videos')), findsOneWidget);
      expect(find.byKey(const Key('send_cat_audio')), findsOneWidget);
      expect(find.byKey(const Key('send_cat_documents')), findsOneWidget);
      expect(find.byKey(const Key('send_cat_files')), findsOneWidget);

      expect(find.text('Apps'), findsOneWidget);
      expect(find.text('Photos'), findsOneWidget);
      expect(find.text('Videos'), findsOneWidget);
      expect(find.text('Audio'), findsOneWidget);
      expect(find.text('Documents'), findsOneWidget);
      expect(find.text('Files'), findsOneWidget);
    });

    testWidgets('Category tabs filter visible items correctly', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // By default Photos tab is selected -> should show photos like IMG_20261120_RAW.dng
      expect(find.text('IMG_20261120_RAW.dng'), findsOneWidget);
      expect(find.text('Kyoto_Highlight_4K.mp4'), findsNothing);

      // Switch to Videos tab
      await tester.tap(find.byKey(const Key('send_cat_videos')));
      await tester.pumpAndSettle();

      expect(find.text('Kyoto_Highlight_4K.mp4'), findsOneWidget);
      expect(find.text('IMG_20261120_RAW.dng'), findsNothing);

      // Switch to Files tab
      await tester.tap(find.byKey(const Key('send_cat_files')));
      await tester.pumpAndSettle();

      expect(find.text('Architecture_Notes_v4.pdf'), findsOneWidget);
      expect(find.text('Design_Assets_Export.zip'), findsOneWidget);
    });

    testWidgets('Selection toggle updates summary count and total size', (tester) async {
      await tester.pumpWidget(buildTestWidget(initialSelectedPaths: []));
      await tester.pumpAndSettle();

      // Initially 0 selected if empty initial list
      expect(find.byKey(const Key('send_select_summary_count')), findsOneWidget);
      expect(find.text('0 selected'), findsOneWidget);
      expect(find.text('0.0 MB total'), findsOneWidget);

      // Tap on item to select it
      await tester.tap(find.byKey(const Key('send_select_item_IMG_20261120_RAW.dng')));
      await tester.pumpAndSettle();

      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('28.4 MB total'), findsOneWidget);

      // Tap again to deselect
      await tester.tap(find.byKey(const Key('send_select_item_IMG_20261120_RAW.dng')));
      await tester.pumpAndSettle();

      expect(find.text('0 selected'), findsOneWidget);
      expect(find.text('0.0 MB total'), findsOneWidget);
    });

    testWidgets('Select all toggle button selects and clears visible items', (tester) async {
      await tester.pumpWidget(buildTestWidget(initialSelectedPaths: []));
      await tester.pumpAndSettle();

      expect(find.text('Select all'), findsOneWidget);

      // Tap Select all
      await tester.tap(find.byKey(const Key('send_select_all_toggle')));
      await tester.pumpAndSettle();

      expect(find.text('Clear all'), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);

      // Tap Clear all
      await tester.tap(find.byKey(const Key('send_select_all_toggle')));
      await tester.pumpAndSettle();

      expect(find.text('Select all'), findsOneWidget);
      expect(find.text('0 selected'), findsOneWidget);
    });

    testWidgets('Sticky bottom action bar Choose peer button triggers callback', (tester) async {
      List<String>? selectedOut;
      await tester.pumpWidget(buildTestWidget(
        initialSelectedPaths: ['/storage/emulated/0/DCIM/Camera/IMG_20261120_RAW.dng'],
        onPeerSelectCompleted: (paths) {
          selectedOut = paths;
        },
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('send_select_choose_peer_button')), findsOneWidget);
      expect(find.text('Choose peer'), findsOneWidget);

      await tester.tap(find.byKey(const Key('send_select_choose_peer_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(selectedOut, isNotNull);
      expect(selectedOut!.length, 1);
      expect(selectedOut!.first, '/storage/emulated/0/DCIM/Camera/IMG_20261120_RAW.dng');
    });

    testWidgets('Search toggle shows search input and filters items', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Switch to Files tab
      await tester.tap(find.byKey(const Key('send_cat_files')));
      await tester.pumpAndSettle();

      expect(find.text('Architecture_Notes_v4.pdf'), findsOneWidget);
      expect(find.text('Design_Assets_Export.zip'), findsOneWidget);

      // Toggle search
      await tester.tap(find.byKey(const Key('send_select_search_toggle')));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);

      // Enter query
      await tester.enterText(find.byType(TextField), 'Architecture');
      await tester.pumpAndSettle();

      expect(find.text('Architecture_Notes_v4.pdf'), findsOneWidget);
      expect(find.text('Design_Assets_Export.zip'), findsNothing);
    });

    testWidgets('Tapping Choose peer without callback pushes PeerLinkSendRadarView', (tester) async {
      await tester.pumpWidget(buildTestWidget(
        initialSelectedPaths: ['/storage/emulated/0/DCIM/Camera/IMG_20261120_RAW.dng'],
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('send_select_choose_peer_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(PeerLinkSendRadarView), findsOneWidget);
      expect(find.text('Choose recipient peer'), findsOneWidget);
    });
  });
}
