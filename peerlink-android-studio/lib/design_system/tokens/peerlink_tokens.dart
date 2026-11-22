import 'package:flutter/material.dart';

/// Centralized Design Tokens for PeerLink Design System.
/// Built upon Mobbin interaction research, Material Design 3 (Android),
/// and Microsoft Fluent 2 (Windows desktop) design conventions.
class PeerLinkTokens {
  // Spacing Grid
  static const double space2 = 2.0;
  static const double space4 = 4.0;
  static const double space6 = 6.0;
  static const double space8 = 8.0;
  static const double space10 = 10.0;
  static const double space12 = 12.0;
  static const double space16 = 16.0;
  static const double space20 = 20.0;
  static const double space24 = 24.0;
  static const double space32 = 32.0;
  static const double space40 = 40.0;
  static const double space48 = 48.0;

  // Radii Tokens
  static const double radiusXs = 4.0;
  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusXl = 24.0;
  static const double radiusFull = 9999.0;

  static final BorderRadius borderXs = BorderRadius.circular(radiusXs);
  static final BorderRadius borderSm = BorderRadius.circular(radiusSm);
  static final BorderRadius borderMd = BorderRadius.circular(radiusMd);
  static final BorderRadius borderLg = BorderRadius.circular(radiusLg);
  static final BorderRadius borderXl = BorderRadius.circular(radiusXl);
  static final BorderRadius borderFull = BorderRadius.circular(radiusFull);

  // Surfaces & Backgrounds (Minimalist Light-Only Architecture)
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceBackground = Color(0xFFF8FAFC);
  static const Color surfaceSubtle = Color(0xFFF1F5F9);
  static const Color surfaceMuted = Color(0xFFE2E8F0);
  static const Color surfaceHighlight = Color(0xFFEFF6FF);

  // Borders
  static const Color borderLight = Color(0xFFE2E8F0);
  static const Color borderMedium = Color(0xFFCBD5E1);
  static const Color borderStrong = Color(0xFF94A3B8);

  // Text Colors
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textDisabled = Color(0xFF94A3B8);
  static const Color textInverse = Color(0xFFFFFFFF);

  // Core Status & Feedback Colors
  static const Color successGreen = Color(0xFF16A34A);
  static const Color successGreenBg = Color(0xFFF0FDF4);
  static const Color successGreenBorder = Color(0xFFBBF7D0);

  static const Color warningAmber = Color(0xFFD97706);
  static const Color warningAmberBg = Color(0xFFFFFBEB);
  static const Color warningAmberBorder = Color(0xFFFDE68A);

  static const Color errorRed = Color(0xFFDC2626);
  static const Color errorRedBg = Color(0xFFFEF2F2);
  static const Color errorRedBorder = Color(0xFFFECACA);

  static const Color infoBlue = Color(0xFF2563EB);
  static const Color infoBlueBg = Color(0xFFEFF6FF);
  static const Color infoBlueBorder = Color(0xFFBFDBFE);

  // Interactive Control Dimensions
  static const double controlHeightCompact = 32.0;
  static const double controlHeightRegular = 40.0;
  static const double controlHeightProminent = 48.0;
  static const double minTouchTarget = 48.0;

  // Icon Sizing
  static const double iconSmall = 16.0;
  static const double iconRegular = 20.0;
  static const double iconMedium = 24.0;
  static const double iconLarge = 32.0;

  // Focus Ring Tokens (WCAG 2.1 AA Compliance)
  static const Color focusRingColor = Color(0xFF2563EB);
  static const double focusRingWidth = 2.0;
  static const double focusRingOffset = 2.0;

  // Motion & Animation Curves
  static const Duration durationFast = Duration(milliseconds: 120);
  static const Duration durationNormal = Duration(milliseconds: 200);
  static const Duration durationSlow = Duration(milliseconds: 320);
  static const Curve curveStandard = Curves.easeOutCubic;
  static const Curve curveEmphasized = Curves.easeInOutCubic;

  // Workspace-Specific Personalities (4 Distinct Environments)
  static const WorkspacePersonality homePersonality = WorkspacePersonality(
    index: 0,
    name: 'Home Dashboard',
    tagline: 'Transfers, Media & Device Radar',
    primaryColor: Color(0xFF2563EB),
    containerColor: Color(0xFFEFF6FF),
    accentColor: Color(0xFF1D4ED8),
    icon: Icons.hub_rounded,
  );

  /// Deprecated alias preserved for backward compatibility
  static const WorkspacePersonality fileManagerPersonality = homePersonality;

  static const WorkspacePersonality mediaHubPersonality = WorkspacePersonality(
    index: 1,
    name: 'Media Hub',
    tagline: 'Immersive Player & Cinema',
    primaryColor: Color(0xFF7C3AED),
    containerColor: Color(0xFFF5F3FF),
    accentColor: Color(0xFF6D28D9),
    icon: Icons.smart_display_rounded,
  );

  static const WorkspacePersonality shareHubPersonality = WorkspacePersonality(
    index: 2,
    name: 'PeerBeam Share',
    tagline: 'Fast & Trustworthy Transfer',
    primaryColor: Color(0xFF059669),
    containerColor: Color(0xFFECFDF5),
    accentColor: Color(0xFF047857),
    icon: Icons.bolt_rounded,
  );

  static const WorkspacePersonality toolsPersonality = WorkspacePersonality(
    index: 3,
    name: 'Tools & Utilities',
    tagline: 'Diagnostics & Network Tools',
    primaryColor: Color(0xFFD97706),
    containerColor: Color(0xFFFFFBEB),
    accentColor: Color(0xFFB45309),
    icon: Icons.build_rounded,
  );

  /// Deprecated alias preserved for legacy test harnesses
  static const WorkspacePersonality documentStudioPersonality = toolsPersonality;

  static WorkspacePersonality getWorkspacePersonality(int index) {
    switch (index) {
      case 1:
        return mediaHubPersonality;
      case 2:
        return shareHubPersonality;
      case 3:
        return toolsPersonality;
      case 0:
      default:
        return homePersonality;
    }
  }

  // Typography Styles
  static const TextStyle display = TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.6,
    color: textPrimary,
  );

  static const TextStyle headline = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
    color: textPrimary,
  );

  static const TextStyle titleLarge = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: textPrimary,
  );

  static const TextStyle titleMedium = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: textPrimary,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.45,
    color: textPrimary,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: textPrimary,
  );

  static const TextStyle bodySmall = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.35,
    color: textSecondary,
  );

  static const TextStyle labelLarge = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
    color: textPrimary,
  );

  static const TextStyle labelMedium = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.3,
    color: textSecondary,
  );

  static const TextStyle codeMono = TextStyle(
    fontFamily: 'monospace',
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: textPrimary,
  );
}

/// Represents the unique personality token set for each of the 4 workspaces.
class WorkspacePersonality {
  final int index;
  final String name;
  final String tagline;
  final Color primaryColor;
  final Color containerColor;
  final Color accentColor;
  final IconData icon;

  const WorkspacePersonality({
    required this.index,
    required this.name,
    required this.tagline,
    required this.primaryColor,
    required this.containerColor,
    required this.accentColor,
    required this.icon,
  });
}
