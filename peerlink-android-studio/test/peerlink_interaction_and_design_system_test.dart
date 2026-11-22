import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/design_system/tokens/peerlink_tokens.dart';
import 'package:peerlink/design_system/components/peerlink_controls.dart';
import 'package:peerlink/features/files/file_manager_home_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrapWithMaterial(Widget child, {Size size = const Size(1024, 768)}) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: Scaffold(body: Center(child: child)),
      ),
    );
  }

  group('PeerLink Design Tokens (Tokens & Personalities) Tests', () {
    test('Verifies spacing and radii token scales', () {
      expect(PeerLinkTokens.space2, equals(2.0));
      expect(PeerLinkTokens.space4, equals(4.0));
      expect(PeerLinkTokens.space8, equals(8.0));
      expect(PeerLinkTokens.space16, equals(16.0));
      expect(PeerLinkTokens.space24, equals(24.0));
      expect(PeerLinkTokens.space32, equals(32.0));
      expect(PeerLinkTokens.space48, equals(48.0));

      expect(PeerLinkTokens.radiusXs, equals(4.0));
      expect(PeerLinkTokens.radiusSm, equals(8.0));
      expect(PeerLinkTokens.radiusMd, equals(12.0));
      expect(PeerLinkTokens.radiusLg, equals(16.0));
      expect(PeerLinkTokens.radiusXl, equals(24.0));
      expect(PeerLinkTokens.radiusFull, equals(9999.0));
    });

    test('Verifies 4 distinct workspace personalities', () {
      final fileMgr = PeerLinkTokens.getWorkspacePersonality(0);
      expect(fileMgr.name, equals('File Manager'));
      expect(fileMgr.primaryColor, equals(const Color(0xFF2563EB))); // Azure Blue

      final mediaHub = PeerLinkTokens.getWorkspacePersonality(1);
      expect(mediaHub.name, equals('Media Hub'));
      expect(mediaHub.primaryColor, equals(const Color(0xFF7C3AED))); // Violet Purple

      final shareHub = PeerLinkTokens.getWorkspacePersonality(2);
      expect(shareHub.name, equals('PeerBeam Share'));
      expect(shareHub.primaryColor, equals(const Color(0xFF059669))); // Emerald Green

      final toolsSpace = PeerLinkTokens.getWorkspacePersonality(3);
      expect(toolsSpace.name, equals('Tools & Utilities'));
      expect(toolsSpace.primaryColor, equals(const Color(0xFFD97706))); // Amber Ochre
      expect(toolsSpace.tagline, equals('Diagnostics & Network Tools'));
    });

    test('Verifies control dimensions and accessibility minimums', () {
      expect(PeerLinkTokens.controlHeightCompact, equals(32.0));
      expect(PeerLinkTokens.controlHeightRegular, equals(40.0));
      expect(PeerLinkTokens.controlHeightProminent, equals(48.0));
      expect(PeerLinkTokens.minTouchTarget, equals(48.0));
    });
  });

  group('PeerLinkButton Interaction & State Tests', () {
    testWidgets('Renders action-oriented label and triggers callback', (tester) async {
      bool pressed = false;
      await tester.pumpWidget(wrapWithMaterial(
        PeerLinkButton(
          label: 'Save PDF Document',
          icon: Icons.save_rounded,
          onPressed: () => pressed = true,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Save PDF Document'), findsOneWidget);
      expect(find.byIcon(Icons.save_rounded), findsOneWidget);

      await tester.tap(find.text('Save PDF Document'));
      expect(pressed, isTrue);
    });

    testWidgets('Loading state displays progress indicator and suppresses duplicate clicks', (tester) async {
      int pressCount = 0;
      await tester.pumpWidget(wrapWithMaterial(
        PeerLinkButton(
          label: 'Compress Document',
          isLoading: true,
          onPressed: () => pressCount++,
        ),
      ));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Compress Document'), findsOneWidget);

      await tester.tap(find.text('Compress Document'), warnIfMissed: false);
      expect(pressCount, equals(0)); // Suppressed
    });

    testWidgets('Disabled state suppresses clicks', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(
        const PeerLinkButton(
          label: 'Extract Pages',
          onPressed: null, // Disabled
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Extract Pages'), findsOneWidget);
      // Verify semantics disabled
      final semantics = tester.getSemantics(find.byType(PeerLinkButton));
      expect(semantics.hasFlag(SemanticsFlag.isEnabled), isFalse);
    });

    testWidgets('Supports compact, regular, and prominent sizing', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(
        const Column(
          children: [
            PeerLinkButton(label: 'Compact', size: PeerLinkControlSize.compact),
            PeerLinkButton(label: 'Regular', size: PeerLinkControlSize.regular),
            PeerLinkButton(label: 'Prominent', size: PeerLinkControlSize.prominent),
          ],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Compact'), findsOneWidget);
      expect(find.text('Regular'), findsOneWidget);
      expect(find.text('Prominent'), findsOneWidget);
    });
  });

  group('PeerLinkIconButton & SegmentedControl Tests', () {
    testWidgets('PeerLinkIconButton renders icon with tooltip', (tester) async {
      bool tapped = false;
      await tester.pumpWidget(wrapWithMaterial(
        PeerLinkIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Refresh Workspace',
          onPressed: () => tapped = true,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.refresh_rounded));
      expect(tapped, isTrue);
    });

    testWidgets('PeerLinkSegmentedControl switches selected item', (tester) async {
      int selected = 0;
      await tester.pumpWidget(wrapWithMaterial(
        StatefulBuilder(
          builder: (ctx, setState) => PeerLinkSegmentedControl<int>(
            values: const [0, 1, 2],
            labels: const ['Grid', 'List', 'Details'],
            icons: const [Icons.grid_view_rounded, Icons.list_rounded, Icons.table_chart_rounded],
            selectedValue: selected,
            onValueChanged: (v) => setState(() => selected = v),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Grid'), findsOneWidget);
      expect(find.text('List'), findsOneWidget);
      expect(find.text('Details'), findsOneWidget);

      await tester.tap(find.text('List'));
      await tester.pumpAndSettle();
      expect(selected, equals(1));
    });
  });

  group('PeerLinkConfirmationDialog Tests', () {
    testWidgets('Displays confirmation prompt with destructive button', (tester) async {
      bool? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () async {
              result = await PeerLinkConfirmationDialog.show(
                ctx,
                title: 'Delete 3 Files?',
                message: 'This will permanently remove the files from Vault.',
                confirmLabel: 'Delete 3 Files',
                isDestructive: true,
              );
            },
            child: const Text('Open Dialog'),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Delete 3 Files?'), findsOneWidget);
      expect(find.text('This will permanently remove the files from Vault.'), findsOneWidget);
      expect(find.text('Delete 3 Files'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      // Confirm
      await tester.tap(find.text('Delete 3 Files'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });
  });

  group('FileManagerHomeScreen Personality & Shortcuts Tests', () {
    testWidgets('Renders workspace personality badge in title', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(
        const FileManagerHomeScreen(showBottomNav: true),
      ));
      await tester.pumpAndSettle();

      expect(find.text('PeerLink'), findsOneWidget);
      expect(find.text('File Manager'), findsWidgets);

      // Switch to Media Hub (Mode 1)
      await tester.tap(find.byKey(const Key('appbar_mode_media')));
      await tester.pumpAndSettle();

      expect(find.text('Media Hub'), findsWidgets);
    });
  });
}
