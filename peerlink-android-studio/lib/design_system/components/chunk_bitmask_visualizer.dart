import 'package:flutter/material.dart';

/// Interactive and accessible 1 MB Chunk Bitmask Visualizer for PeerLink P2P Transfers.
/// Renders deterministic chunk status blocks, active channel streaming indicators,
/// SHA-256 verification state, and resumable transfer telemetry.
class ChunkBitmaskVisualizer extends StatelessWidget {
  final int totalChunks;
  final int verifiedChunks;
  final int inFlightChunks;
  final double transferSpeedMbps;
  final bool isPaused;
  final bool isCompleted;
  final String? failedReason;
  final VoidCallback? onTogglePause;

  const ChunkBitmaskVisualizer({
    super.key,
    required this.totalChunks,
    required this.verifiedChunks,
    this.inFlightChunks = 0,
    this.transferSpeedMbps = 0.0,
    this.isPaused = false,
    this.isCompleted = false,
    this.failedReason,
    this.onTogglePause,
  });

  @override
  Widget build(BuildContext context) {
    final progress = totalChunks > 0 ? (verifiedChunks / totalChunks).clamp(0.0, 1.0) : 0.0;
    final percent = (progress * 100).toStringAsFixed(1);

    // Limit visible matrix chunks to at most 100 blocks for performance
    final displayChunkCount = totalChunks > 100 ? 100 : (totalChunks > 0 ? totalChunks : 20);
    final displayVerified = ((verifiedChunks / (totalChunks > 0 ? totalChunks : 1)) * displayChunkCount).round();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isCompleted
                      ? const Color(0xFFF0FDF4)
                      : isPaused
                          ? const Color(0xFFFFFBEB)
                          : const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isCompleted
                        ? const Color(0xFF86EFAC)
                        : isPaused
                            ? const Color(0xFFFDE68A)
                            : const Color(0xFFBFDBFE),
                  ),
                ),
                child: Center(
                  child: Icon(
                    isCompleted
                        ? Icons.check_circle_rounded
                        : isPaused
                            ? Icons.pause_circle_filled_rounded
                            : Icons.memory_rounded,
                    size: 18,
                    color: isCompleted
                        ? const Color(0xFF16A34A)
                        : isPaused
                            ? const Color(0xFFD97706)
                            : const Color(0xFF2563EB),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '1 MB Chunk Bitmask Telemetry',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '$percent%',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF2563EB),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isCompleted
                          ? 'All $totalChunks chunks verified with SHA-256'
                          : isPaused
                              ? 'Transfer paused — bitmask cached for resume'
                              : '$verifiedChunks of $totalChunks chunks committed (${transferSpeedMbps.toStringAsFixed(1)} MB/s)',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Progress Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: AlwaysStoppedAnimation<Color>(
                isCompleted
                    ? const Color(0xFF16A34A)
                    : isPaused
                        ? const Color(0xFFD97706)
                        : const Color(0xFF2563EB),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Chunk Matrix Visualization
          Wrap(
            spacing: 3,
            runSpacing: 3,
            children: List.generate(displayChunkCount, (index) {
              final isChunkVerified = index < displayVerified;
              final isChunkInFlight = !isChunkVerified && index < (displayVerified + inFlightChunks);

              final color = isCompleted || isChunkVerified
                  ? const Color(0xFF16A34A)
                  : isChunkInFlight
                      ? const Color(0xFF2563EB)
                      : isPaused
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFFE2E8F0);

              return Tooltip(
                message: 'Chunk #${index + 1}: ${isChunkVerified ? "Verified Clean" : isChunkInFlight ? "In-Flight" : "Pending"}',
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),
          // Legend and Action controls
          Row(
            children: [
              _buildLegendItem('Verified', const Color(0xFF16A34A)),
              const SizedBox(width: 8),
              _buildLegendItem('In-Flight', const Color(0xFF2563EB)),
              const SizedBox(width: 8),
              _buildLegendItem('Pending', const Color(0xFFCBD5E1)),
              const Spacer(),
              if (onTogglePause != null && !isCompleted)
                OutlinedButton.icon(
                  onPressed: onTogglePause,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  icon: Icon(
                    isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    size: 14,
                    color: const Color(0xFF334155),
                  ),
                  label: Text(
                    isPaused ? 'Resume' : 'Pause',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(1.5),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: Color(0xFF64748B),
          ),
        ),
      ],
    );
  }
}
