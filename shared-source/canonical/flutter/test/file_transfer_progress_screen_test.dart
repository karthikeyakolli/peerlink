import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/features/share/file_transfer_progress_screen.dart';

void main() {
  testWidgets('FileTransferProgressScreen renders clean peer card and Cancel button', (tester) async {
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

    expect(find.text('File Transfer'), findsOneWidget);
    expect(find.text('moto g max'), findsOneWidget);
    expect(find.text('Local Wi-Fi · 2 files'), findsOneWidget);
    expect(find.text('Cancel Transfer'), findsOneWidget);
    expect(find.textContaining('NSD_MDNS'), findsNothing);
  });
}

