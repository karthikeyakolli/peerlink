import 'package:flutter/material.dart';
import '../colors/peerlink_colors.dart';

/// Stitch Light-Only Readiness & Primary Share Hero Card.
/// Pure white surface with 1px hairline border, semantic status pill,
/// restrained cobalt primary action for Send, and soft tonal action for Receive.
class SendReceiveHero extends StatelessWidget {
  final VoidCallback onSendPressed;
  final VoidCallback onReceivePressed;
  final int discoveredPeersCount;
  final bool isNodeOnline;

  const SendReceiveHero({
    super.key,
    required this.onSendPressed,
    required this.onReceivePressed,
    this.discoveredPeersCount = 0,
    this.isNodeOnline = true,
  });

  @override
  Widget build(BuildContext context) {
    final statusBg = isNodeOnline
        ? PeerLinkColors.verifiedGreenBg
        : PeerLinkColors.warningAmberBg;
    final statusFg = isNodeOnline
        ? PeerLinkColors.verifiedGreenText
        : PeerLinkColors.warningAmberText;
    final statusIcon = isNodeOnline
        ? Icons.check_circle_outline_rounded
        : Icons.sync_rounded;
    final statusLabel = isNodeOnline ? 'Ready to share' : 'Connecting...';
    final subLabel = discoveredPeersCount > 0
        ? '$discoveredPeersCount nearby'
        : 'Local Wi-Fi · Direct P2P';

    return Container(
      decoration: BoxDecoration(
        color: PeerLinkColors.lightSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PeerLinkColors.lightBorder, width: 1.0),
      ),
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Semantic readiness pill + network context
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 14, color: statusFg),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        statusLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: statusFg,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Tooltip(
                message: subLabel,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.wifi_rounded,
                      size: 16,
                      color: Color(0xFF1D4ED8),
                    ),
                    if (discoveredPeersCount > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '$discoveredPeersCount',
                        style: const TextStyle(
                          color: PeerLinkColors.lightTextSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'PeerLink Transfer',
            style: TextStyle(
              color: PeerLinkColors.lightTextPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.15,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Send files, photos & apps directly over local Wi-Fi with zero cloud upload.',
            style: TextStyle(
              color: PeerLinkColors.lightTextSecondary,
              fontSize: 13,
              height: 1.38,
            ),
          ),
          const SizedBox(height: 16),
          // Clean two-action row (no heavy gradients or glow)
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onSendPressed,
                  icon: const Icon(Icons.near_me_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Send', maxLines: 1),
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    backgroundColor: PeerLinkColors.primaryBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: onReceivePressed,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Receive', maxLines: 1),
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    backgroundColor: PeerLinkColors.primaryBlueLight,
                    foregroundColor: PeerLinkColors.primaryBlueDark,
                    elevation: 0,
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
