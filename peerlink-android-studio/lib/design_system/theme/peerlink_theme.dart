import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../colors/peerlink_colors.dart';

/// PeerLink Stitch Light-Only Theme (Corporate / Modern Minimalist).
/// Dark mode is intentionally removed; all surfaces enforce crisp light mode.
class PeerLinkTheme {
  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: PeerLinkColors.primaryBlue,
      brightness: Brightness.light,
    ).copyWith(
      primary: PeerLinkColors.primaryBlue,
      onPrimary: Colors.white,
      primaryContainer: PeerLinkColors.primaryBlueLight,
      onPrimaryContainer: PeerLinkColors.primaryBlueDark,
      secondary: PeerLinkColors.secondarySlate,
      onSecondary: Colors.white,
      secondaryContainer: PeerLinkColors.secondaryContainer,
      onSecondaryContainer: PeerLinkColors.onSecondaryContainer,
      surface: PeerLinkColors.lightSurface,
      onSurface: PeerLinkColors.lightTextPrimary,
      onSurfaceVariant: PeerLinkColors.lightTextSecondary,
      surfaceContainerLowest: PeerLinkColors.lightSurface,
      surfaceContainerLow: PeerLinkColors.lightBg,
      surfaceContainer: PeerLinkColors.lightSurfaceSubtle,
      surfaceContainerHigh: PeerLinkColors.lightBorder,
      surfaceContainerHighest: PeerLinkColors.lightBorder,
      outlineVariant: PeerLinkColors.lightBorder,
      outline: PeerLinkColors.lightBorderStrong,
      error: PeerLinkColors.dangerRed,
      onError: Colors.white,
      errorContainer: PeerLinkColors.dangerRedBg,
      onErrorContainer: PeerLinkColors.dangerRedText,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: PeerLinkColors.lightBg,
      appBarTheme: const AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: PeerLinkColors.lightSurface,
        foregroundColor: PeerLinkColors.lightTextPrimary,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        titleTextStyle: TextStyle(
          color: PeerLinkColors.lightTextPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.15,
        ),
        iconTheme: IconThemeData(
          color: PeerLinkColors.lightTextSecondary,
          size: 22,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: PeerLinkColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: PeerLinkColors.lightBorder, width: 1.0),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: PeerLinkColors.lightBorder,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 64,
        backgroundColor: PeerLinkColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        indicatorColor: PeerLinkColors.primaryBlueLight,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: PeerLinkColors.primaryBlue, size: 20);
          }
          return const IconThemeData(color: PeerLinkColors.lightTextSecondary, size: 20);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              color: PeerLinkColors.primaryBlueDark,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            );
          }
          return const TextStyle(
            color: PeerLinkColors.lightTextSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.2,
          );
        }),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: PeerLinkColors.lightSurface,
        indicatorColor: PeerLinkColors.primaryBlueLight,
        selectedIconTheme: IconThemeData(color: PeerLinkColors.primaryBlue),
        unselectedIconTheme: IconThemeData(color: PeerLinkColors.lightTextSecondary),
        selectedLabelTextStyle: TextStyle(
          color: PeerLinkColors.primaryBlueDark,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: PeerLinkColors.lightTextSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: PeerLinkColors.primaryBlue,
        unselectedLabelColor: PeerLinkColors.lightTextSecondary,
        indicatorColor: PeerLinkColors.primaryBlue,
        dividerColor: PeerLinkColors.lightBorder,
        labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        unselectedLabelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          minimumSize: const Size(0, 48),
          backgroundColor: PeerLinkColors.primaryBlue,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: PeerLinkColors.lightTextPrimary,
          side: const BorderSide(color: PeerLinkColors.lightBorder, width: 1.0),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: PeerLinkColors.lightSurfaceSubtle,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PeerLinkColors.lightBorder, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: PeerLinkColors.primaryBlue, width: 1.5),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          elevation: WidgetStateProperty.all(0),
          side: WidgetStateProperty.all(
            const BorderSide(color: PeerLinkColors.lightBorder, width: 1.0),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: PeerLinkColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: PeerLinkColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: PeerLinkColors.lightSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: PeerLinkColors.lightBorder, width: 1.0),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: PeerLinkColors.lightTextPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
