import 'dart:math';
import 'package:flutter/material.dart';

/// Interactive, real-time audio waveform visualizer.
/// Displays animated amplitude bars that change color with playback progress
/// and responds to user tap and drag gestures for direct seeking.
class AudioWaveformVisualizer extends StatefulWidget {
  final int currentPositionMs;
  final int totalDurationMs;
  final bool isPlaying;
  final ValueChanged<int>? onSeek;
  final String? seed;
  final Color activeColor;
  final Color inactiveColor;
  final double height;
  final int barCount;

  const AudioWaveformVisualizer({
    super.key,
    required this.currentPositionMs,
    required this.totalDurationMs,
    this.isPlaying = false,
    this.onSeek,
    this.seed,
    this.activeColor = const Color(0xFFD97706),
    this.inactiveColor = const Color(0xFFE2E8F0),
    this.height = 54.0,
    this.barCount = 38,
  });

  @override
  State<AudioWaveformVisualizer> createState() => _AudioWaveformVisualizerState();
}

class _AudioWaveformVisualizerState extends State<AudioWaveformVisualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final List<double> _baseAmplitudes;

  @override
  void initState() {
    super.initState();
    _baseAmplitudes = _generateAmplitudes(widget.seed, widget.barCount);
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    if (widget.isPlaying) {
      _animController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant AudioWaveformVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.barCount != oldWidget.barCount || widget.seed != oldWidget.seed) {
      _baseAmplitudes = _generateAmplitudes(widget.seed, widget.barCount);
    }

    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        if (!_animController.isAnimating) {
          _animController.repeat(reverse: true);
        }
      } else {
        _animController.stop();
      }
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  /// Generates organic, pseudo-random waveform bar heights seeded by file name
  static List<double> _generateAmplitudes(String? seed, int count) {
    int seedVal = 42;
    if (seed != null && seed.isNotEmpty) {
      seedVal = seed.codeUnits.fold(0, (acc, c) => (acc * 31 + c) & 0x7FFFFFFF);
    }
    final rand = Random(seedVal);
    final list = <double>[];

    for (int i = 0; i < count; i++) {
      // Natural music envelope: intro slope, peak body, taper end
      final progress = i / count;
      final envelope = sin(progress * pi); // 0 at ends, 1 in middle
      final noise = 0.25 + rand.nextDouble() * 0.75;
      final val = (envelope * 0.65 + noise * 0.35).clamp(0.18, 1.0);
      list.add(val);
    }
    return list;
  }

  void _handleSeekGesture(Offset localPosition, double totalWidth) {
    if (widget.onSeek == null || widget.totalDurationMs <= 0 || totalWidth <= 0) return;
    final ratio = (localPosition.dx / totalWidth).clamp(0.0, 1.0);
    final targetMs = (ratio * widget.totalDurationMs).round();
    widget.onSeek!(targetMs);
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.totalDurationMs > 0
        ? (widget.currentPositionMs / widget.totalDurationMs).clamp(0.0, 1.0)
        : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => _handleSeekGesture(details.localPosition, totalWidth),
          onHorizontalDragUpdate: (details) => _handleSeekGesture(details.localPosition, totalWidth),
          child: AnimatedBuilder(
            animation: _animController,
            builder: (context, _) {
              return Container(
                height: widget.height,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: List.generate(widget.barCount, (index) {
                    final barRatio = index / widget.barCount;
                    final isActive = barRatio <= progress;

                    // Compute dynamic amplitude if playing
                    double amp = _baseAmplitudes[index];
                    if (widget.isPlaying) {
                      final waveOffset = sin((index * 0.4) + (_animController.value * 2 * pi));
                      amp = (amp + waveOffset * 0.16).clamp(0.15, 1.0);
                    }

                    final barHeight = (widget.height - 12) * amp;

                    return Expanded(
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 90),
                          width: 3.5,
                          height: barHeight.clamp(4.0, widget.height - 8),
                          decoration: BoxDecoration(
                            color: isActive ? widget.activeColor : widget.inactiveColor,
                            borderRadius: BorderRadius.circular(2),
                            boxShadow: isActive && widget.isPlaying
                                ? [
                                    BoxShadow(
                                      color: widget.activeColor.withValues(alpha: 0.35),
                                      blurRadius: 3,
                                      spreadRadius: 0.5,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
