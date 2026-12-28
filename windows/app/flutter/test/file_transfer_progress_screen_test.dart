import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/features/share/file_transfer_progress_screen.dart';

void main() {
  testWidgets('FileTransferProgressScreen sender mode shows per-file bars, Cancel All, and Share More', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FileTransferProgressScreen(
          peerId: 'peer-1',
          peerName: 'moto g max',
          transportLabel: 'Local Wi-Fi',
          selectedPaths: ['/tmp/photo.jpg', '/tmp/video.mp4'],
          autoStart: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Sending to moto g max'), findsOneWidget);
    expect(find.byIcon(Icons.wifi_rounded), findsOneWidget);
    expect(find.text('0/2'), findsOneWidget);
    expect(find.text('photo.jpg'), findsOneWidget);
    expect(find.text('video.mp4'), findsOneWidget);
    expect(find.byKey(const Key('transfer_send_more_button')), findsOneWidget);
    expect(find.text('Share More'), findsOneWidget);
    expect(find.byKey(const Key('transfer_cancel_button')), findsOneWidget);
    expect(find.text('Cancel All'), findsOneWidget);
    expect(find.byKey(const Key('cancel_file_0')), findsOneWidget);

    // Cancelling one file leaves the second active
    await tester.tap(find.byKey(const Key('cancel_file_0')));
    await tester.pump();
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.byKey(const Key('transfer_cancel_button')), findsOneWidget);
  });

  testWidgets('FileTransferProgressScreen receiver mode cancels cleanly to Done state', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FileTransferProgressScreen(
          peerId: 'peer-2',
          peerName: 'POCO X7 Pro',
          transportLabel: 'Local Wi-Fi',
          selectedPaths: ['report.pdf'],
          autoStart: false,
          isIncoming: true,
          initialTransferId: 'rx-123',
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Receiving from POCO X7 Pro'), findsOneWidget);
    expect(find.text('report.pdf'), findsOneWidget);
    expect(find.text('Receiving files…'), findsOneWidget);

    await tester.tap(find.byKey(const Key('transfer_cancel_button')));
    await tester.pump();
    expect(find.text('Transfer cancelled'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Share More'), findsOneWidget);
  });

  testWidgets('FileTransferProgressScreen shows filter chips for batches > 5 files', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FileTransferProgressScreen(
          peerId: 'peer-3',
          peerName: 'POCO X7 Pro',
          transportLabel: 'Local Wi-Fi',
          selectedPaths: List.generate(7, (i) => '/tmp/file_$i.pdf'),
          autoStart: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
  });
}
