import 'package:flutter/material.dart';

/// Semantic origin types defining resource identity, ownership, and authority.
enum ResourceOrigin {
  local,
  remote,
  sharedInbound,
  sharedOutbound,
  receivedCopy,
}

/// Cryptographic and runtime verification status indicators.
enum VerificationStatus {
  none,
  verifiedClean,
  quarantined,
  streaming,
}

/// Canonical, flat light-mode Resource Origin Badge for PeerLink Unified File Workspace.
/// Strictly enforces zero drop shadows, zero container gradients, and explicit ownership semantics.
class ResourceOriginBadge extends StatelessWidget {
  final ResourceOrigin origin;
  final VerificationStatus verification;
  final String? peerName;
  final bool compact;

  const ResourceOriginBadge({
    super.key,
    required this.origin,
    this.verification = VerificationStatus.none,
    this.peerName,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (label, icon, color, bgColor) = _resolveOriginAttributes();

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 5 : 7,
            vertical: compact ? 2 : 3,
          ),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: color.withValues(alpha: 0.35),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: compact ? 11 : 13, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  peerName != null && origin == ResourceOrigin.remote
                      ? 'REMOTE: $peerName'
                      : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 9.5 : 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (verification != VerificationStatus.none) ...[
          const SizedBox(width: 4),
          _buildVerificationShield(),
        ],
      ],
    );
  }

  (String, IconData, Color, Color) _resolveOriginAttributes() {
    switch (origin) {
      case ResourceOrigin.local:
        return (
          'LOCAL',
          Icons.folder_outlined,
          const Color(0xFF2563EB), // Blue-600
          const Color(0xFFEFF6FF), // Blue-50
        );
      case ResourceOrigin.remote:
        return (
          'REMOTE',
          Icons.devices_other_rounded,
          const Color(0xFF7C3AED), // Purple-600
          const Color(0xFFF5F3FF), // Purple-50
        );
      case ResourceOrigin.sharedInbound:
        return (
          'SHARED WITH ME',
          Icons.link_rounded,
          const Color(0xFF0D9488), // Teal-600
          const Color(0xFFF0FDFA), // Teal-50
        );
      case ResourceOrigin.sharedOutbound:
        return (
          'SHARED BY ME',
          Icons.arrow_upward_rounded,
          const Color(0xFFD97706), // Amber-600
          const Color(0xFFFFFBEB), // Amber-50
        );
      case ResourceOrigin.receivedCopy:
        return (
          'RECEIVED COPY',
          Icons.bolt_rounded,
          const Color(0xFF16A34A), // Green-600
          const Color(0xFFF0FDF4), // Green-50
        );
    }
  }

  Widget _buildVerificationShield() {
    switch (verification) {
      case VerificationStatus.verifiedClean:
        return Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 4 : 6,
            vertical: compact ? 2 : 3,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: const Color(0xFF16A34A).withValues(alpha: 0.35),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.verified_rounded,
                size: compact ? 11 : 13,
                color: const Color(0xFF16A34A),
              ),
              if (!compact) ...[
                const SizedBox(width: 3),
                const Text(
                  'SHA-256 CLEAN',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF16A34A),
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ],
          ),
        );
      case VerificationStatus.quarantined:
        return Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 4 : 6,
            vertical: compact ? 2 : 3,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: const Color(0xFFDC2626).withValues(alpha: 0.35),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.gpp_bad_rounded,
                size: compact ? 11 : 13,
                color: const Color(0xFFDC2626),
              ),
              if (!compact) ...[
                const SizedBox(width: 3),
                const Text(
                  'QUARANTINED',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFDC2626),
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ],
          ),
        );
      case VerificationStatus.streaming:
        return Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 4 : 6,
            vertical: compact ? 2 : 3,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F9FF),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: const Color(0xFF0284C7).withValues(alpha: 0.35),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.waves_rounded,
                size: compact ? 11 : 13,
                color: const Color(0xFF0284C7),
              ),
              if (!compact) ...[
                const SizedBox(width: 3),
                const Text(
                  'STREAMING',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0284C7),
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ],
          ),
        );
      case VerificationStatus.none:
        return const SizedBox.shrink();
    }
  }
}
