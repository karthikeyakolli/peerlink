import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/design_system/components/transfer_speedometer.dart';

void main() {
  group('TransferSpeedometer Pause and Sparkline Tests', () {
    testWidgets('renders pause/resume toggle button and responds to tap', (tester) async {
      bool isPaused = false;
      bool toggleCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return TransferSpeedometer(
                  fileName: '4k_movie_video.mp4',
                  currentItemIndex: 1,
                  totalItems: 1,
                  currentFileProgress: 0.50,
                  totalBatchProgress: 0.50,
                  speedMbps: 42.5,
                  etaSeconds: 15,
                  peerName: 'Desktop PC',
                  isSender: true,
                  isPaused: isPaused,
                  speedHistory: const [12.0, 24.5, 38.0, 42.5],
                  onPauseToggle: () {
                    setState(() {
                      isPaused = !isPaused;
                      toggleCalled = true;
                    });
                  },
                );
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Check pause button exists
      final pauseBtn = find.byKey(const Key('transfer_pause_resume_button'));
      expect(pauseBtn, findsOneWidget);
      expect(find.text('PAUSED'), findsNothing);

      // Tap pause button
      await tester.tap(pauseBtn);
      await tester.pumpAndSettle();

      expect(toggleCalled, isTrue);
      expect(find.text('PAUSED'), findsOneWidget);
    });
  });
}
