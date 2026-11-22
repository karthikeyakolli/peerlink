import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/design_system/components/audio_waveform_visualizer.dart';

void main() {
  group('AudioWaveformVisualizer Widget Tests', () {
    testWidgets('renders waveform bars and handles seek gestures', (tester) async {
      int? seekPositionMs;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: AudioWaveformVisualizer(
                  currentPositionMs: 45000,
                  totalDurationMs: 180000,
                  isPlaying: false,
                  seed: 'test_track.flac',
                  barCount: 36,
                  onSeek: (pos) {
                    seekPositionMs = pos;
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.byType(AudioWaveformVisualizer), findsOneWidget);

      // Tap on the middle of the waveform (should be ~90,000 ms)
      final center = tester.getCenter(find.byType(AudioWaveformVisualizer));
      await tester.tapAt(center);
      await tester.pump();

      expect(seekPositionMs, isNotNull);
      // In middle of 180000ms duration, seek should be approximately 90000ms (+/- 15000ms tolerance)
      expect(seekPositionMs!, inInclusiveRange(70000, 110000));
    });
  });
}
