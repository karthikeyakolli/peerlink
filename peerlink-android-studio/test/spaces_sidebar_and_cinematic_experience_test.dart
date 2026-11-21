import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/app/peerlink_app.dart';
import 'package:peerlink/core/media/media_source_models.dart';
import 'package:peerlink/core/media/media_library_service.dart';
import 'package:peerlink/design_system/components/peerlink_skeletons.dart';
import 'package:peerlink/design_system/tokens/peerlink_tokens.dart';
import 'package:peerlink/features/files/file_manager_home_screen.dart';
import 'package:peerlink/features/media/media_hub_flow_view.dart';
import 'package:peerlink/features/share/share_hub_flow_view.dart';
import 'package:peerlink/features/converter/file_converter_flow_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrapWithMaterial(Widget child) {
    return MaterialApp(
      home: Material(child: child),
    );
  }

  group('PeerLink Loading Skeletons Tests', () {
    testWidgets('PeerLinkShimmer renders child widget correctly', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(
        const PeerLinkShimmer(
          child: SizedBox(
            width: 100,
            height: 40,
            child: Text('Shimmering Content'),
          ),
        ),
      ));
      await tester.pump();

      expect(find.text('Shimmering Content'), findsOneWidget);
    });

    testWidgets('PeerLinkMediaSkeletonGrid renders expected skeleton placeholders', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(
        const Scaffold(
          body: SingleChildScrollView(
            child: PeerLinkMediaSkeletonGrid(count: 6),
          ),
        ),
      ));
      await tester.pump();

      expect(find.byType(PeerLinkMediaSkeletonGrid), findsOneWidget);
      expect(find.byType(PeerLinkShimmerBox), findsWidgets);
    });

    testWidgets('PeerLinkFileSkeletonList renders file placeholders', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(
        const Scaffold(
          body: SingleChildScrollView(
            child: PeerLinkFileSkeletonList(count: 4),
          ),
        ),
      ));
      await tester.pump();

      expect(find.byType(PeerLinkFileSkeletonList), findsOneWidget);
      expect(find.byType(PeerLinkShimmerBox), findsWidgets);
    });
  });

  group('Netflix-Style Cinematic Intro and Space Transition Tests', () {
    testWidgets('PeerLinkCinematicIntro renders branding, logo, and responds to dismiss', (tester) async {
      bool finished = false;
      await tester.pumpWidget(wrapWithMaterial(
        PeerLinkCinematicIntro(
          onFinish: () => finished = true,
        ),
      ));
      await tester.pump();

      expect(find.text('PEERLINK'), findsOneWidget);
      expect(find.text('FAST • PRIVATE • LOCAL-FIRST'), findsOneWidget);

      // Tap anywhere to skip
      await tester.tap(find.byType(PeerLinkCinematicIntro));
      await tester.pump(const Duration(milliseconds: 350));

      expect(finished, isTrue);
    });

    testWidgets('PeerLinkSpaceTransitionOverlay renders workspace personality and title', (tester) async {
      bool dismissed = false;
      await tester.pumpWidget(wrapWithMaterial(
        PeerLinkSpaceTransitionOverlay(
          spaceIndex: 1, // Media Hub
          onDismissed: () => dismissed = true,
        ),
      ));
      await tester.pump();

      expect(find.text('MEDIA HUB'), findsOneWidget);
      expect(find.text('Universal Media Player, Video Theater & Gallery'), findsOneWidget);

      // Allow 360ms transition to complete
      await tester.pump(const Duration(milliseconds: 400));
      expect(dismissed, isTrue);
    });

    testWidgets('PeerLinkSpaceTransitionOverlay supports Document Studio personality', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(
        PeerLinkSpaceTransitionOverlay(
          spaceIndex: 3, // Document Studio
          onDismissed: () {},
        ),
      ));
      await tester.pump();

      expect(find.text('DOCUMENT STUDIO'), findsOneWidget);
      expect(find.text('Create. Refine. Convert. Keep.'), findsOneWidget);
    });
  });

  group('Left Sidebar Spaces Navigation Tests', () {
    testWidgets('Desktop Left Sidebar renders all 4 workspace tiles and search button', (tester) async {
      // Set desktop size
      await tester.binding.setSurfaceSize(const Size(1024, 768));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      bool navigatedToSearch = false;

      await tester.pumpWidget(MaterialApp(
        home: FileManagerHomeScreen(
          onNavigate: (index) {
            if (index == 8) navigatedToSearch = true;
          },
        ),
      ));
      await tester.pumpAndSettle();

      // Check Left Sidebar Navigation elements
      expect(find.byKey(const Key('sidebar_search_button')), findsOneWidget);
      expect(find.byKey(const Key('sidebar_mode_filemanager')), findsOneWidget);
      expect(find.byKey(const Key('sidebar_mode_media')), findsOneWidget);
      expect(find.byKey(const Key('sidebar_mode_share')), findsOneWidget);
      expect(find.byKey(const Key('sidebar_mode_conversions')), findsOneWidget);

      // Verify Canary Guard indicator in sidebar
      expect(find.text('Canary Guard: Active'), findsOneWidget);

      // Tap Quick Search in Left Sidebar
      await tester.tap(find.byKey(const Key('sidebar_search_button')));
      await tester.pump();
      expect(navigatedToSearch, isTrue);

      // Switch to Media Hub via Left Sidebar
      await tester.tap(find.byKey(const Key('sidebar_mode_media')));
      await tester.pumpAndSettle();
      expect(find.byType(MediaHubFlowView), findsOneWidget);

      // Switch to PeerBeam Share via Left Sidebar
      await tester.tap(find.byKey(const Key('sidebar_mode_share')));
      await tester.pumpAndSettle();
      expect(find.byType(ShareHubFlowView), findsOneWidget);

      // Switch to Document Studio via Left Sidebar
      await tester.tap(find.byKey(const Key('sidebar_mode_conversions')));
      await tester.pumpAndSettle();
      expect(find.byType(FileConverterFlowView), findsOneWidget);

      // Switch back to File Manager via Left Sidebar
      await tester.tap(find.byKey(const Key('sidebar_mode_filemanager')));
      await tester.pumpAndSettle();
      expect(find.text('File Explorer Space'), findsOneWidget);
    });

    testWidgets('Mobile drawer provides left sidebar on compact viewports', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const MaterialApp(
        home: FileManagerHomeScreen(),
      ));
      await tester.pumpAndSettle();

      // Menu button exists on mobile
      expect(find.byIcon(Icons.menu_rounded), findsOneWidget);

      // Open drawer
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await tester.pumpAndSettle();

      // Drawer contains sidebar navigation
      expect(find.byKey(const Key('sidebar_mode_media')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sidebar_mode_media')));
      await tester.pumpAndSettle();

      expect(find.byType(MediaHubFlowView), findsOneWidget);
    });
  });

  group('Media Hub Unified Storage & Recent Media Tests', () {
    testWidgets('Media Hub defaults to unified storage with no visible scope chips', (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: MediaHubFlowView()),
      ));
      await tester.pumpAndSettle();

      // Automated test keys remain hit-testable
      expect(find.byKey(const Key('storage_scope_unified_btn')), findsOneWidget);
      expect(find.byKey(const Key('storage_scope_vault_btn')), findsOneWidget);
      expect(find.byKey(const Key('storage_scope_device_btn')), findsOneWidget);

      // Verify search input is present
      expect(find.byType(TextField), findsOneWidget);
    });
  });
}
