import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/design_system/components/peerlink_tools_launcher_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PeerLinkToolsLauncherModal — Stitch Design & Usability Suite', () {
    Widget buildTestModal({VoidCallback? onOpenAuditLedger}) {
      return MaterialApp(
        home: Scaffold(
          body: PeerLinkToolsLauncherModal(
            onOpenAuditLedger: onOpenAuditLedger,
          ),
        ),
      );
    }

    testWidgets('Renders Stitch header, search input, category chips, and tool cards', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(buildTestModal());
      await tester.pumpAndSettle();

      expect(find.text('Tools & Utilities Hub'), findsOneWidget);
      expect(find.textContaining('local offline tools'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      // Verify category chips
      expect(find.textContaining('All ('), findsOneWidget);
      expect(find.text('Collaboration'), findsOneWidget);
      expect(find.text('Storage & Clean'), findsOneWidget);
      expect(find.text('Security & Privacy'), findsOneWidget);
      expect(find.text('Network & Speed'), findsOneWidget);
      expect(find.text('File Utilities'), findsOneWidget);

      // Verify individual tool titles are present
      expect(find.text('Wi-Fi Walkie-Talkie'), findsOneWidget);
      expect(find.text('Presentation Clicker'), findsOneWidget);
      expect(find.text('Shared Scratchpad'), findsOneWidget);
      expect(find.text('P2P Torrent Downloader'), findsOneWidget);
    });

    testWidgets('Category chips filter visible tool cards', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(buildTestModal());
      await tester.pumpAndSettle();

      // Default: All tools
      expect(find.text('Wi-Fi Walkie-Talkie'), findsOneWidget);

      // Switch to Security & Privacy category
      await tester.tap(find.text('Security & Privacy'));
      await tester.pumpAndSettle();

      expect(find.text('Burner Self-Destruct Viewer'), findsOneWidget);
      expect(find.text('Secure File Shredder'), findsOneWidget);
      expect(find.text('Wi-Fi Walkie-Talkie'), findsNothing);

      // Switch to Network & Speed category
      await tester.tap(find.text('Network & Speed'));
      await tester.pumpAndSettle();

      expect(find.text('Multi-Stream Speedometer'), findsOneWidget);
      expect(find.text('LAN Benchmark Tester'), findsOneWidget);
      expect(find.text('Secure File Shredder'), findsNothing);
    });

    testWidgets('Search query filters tool cards dynamically in real-time', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(buildTestModal());
      await tester.pumpAndSettle();

      expect(find.text('Wi-Fi Walkie-Talkie'), findsOneWidget);

      // Enter search query
      await tester.enterText(find.byType(TextField), 'shredder');
      await tester.pumpAndSettle();

      expect(find.text('Secure File Shredder'), findsOneWidget);
      expect(find.text('Wi-Fi Walkie-Talkie'), findsNothing);
      expect(find.text('P2P Torrent Downloader'), findsNothing);

      // Clear search
      await tester.enterText(find.byType(TextField), 'nonexistent_xyz');
      await tester.pumpAndSettle();

      expect(find.text('No matching tools found'), findsOneWidget);
    });

    testWidgets('Cryptographic Audit Ledger tool card triggers onOpenAuditLedger callback', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      bool ledgerOpened = false;
      await tester.pumpWidget(buildTestModal(
        onOpenAuditLedger: () {
          ledgerOpened = true;
        },
      ));
      await tester.pumpAndSettle();

      // Switch to Network & Speed where Audit Ledger lives
      await tester.tap(find.text('Network & Speed'));
      await tester.pumpAndSettle();

      expect(find.text('Cryptographic Audit Ledger'), findsOneWidget);

      // Tap on the card
      await tester.tap(find.text('Cryptographic Audit Ledger'));
      await tester.pumpAndSettle();

      expect(ledgerOpened, isTrue);
    });
  });
}
