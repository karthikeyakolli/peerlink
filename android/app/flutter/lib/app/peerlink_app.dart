import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../design_system/theme/peerlink_theme.dart';
import '../design_system/components/active_transfer_pill.dart';
import '../design_system/components/contextual_share_sheet.dart';
import '../design_system/components/floating_audio_mini_player.dart';
import '../design_system/components/persistent_staged_tray.dart';
import '../platform/android_node_bridge.dart';
import '../features/home/home_dashboard.dart';
import '../features/files/file_manager_home_screen.dart';
import '../features/devices/devices_screen.dart';
import '../features/shared/shared_hub_screen.dart';
import '../features/transfers/transfer_center_screen.dart';
import '../features/activity/activity_screen.dart';
import '../features/spaces/spaces_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/settings_screen.dart';
import '../core/app_settings_service.dart';
import '../core/file_staging_service.dart';
import '../core/quick_text_service.dart';

class PeerLinkApp extends StatelessWidget {
  final int initialIndex;

  const PeerLinkApp({super.key, this.initialIndex = 0});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<void>(
      stream: AppSettingsService.instance.changeStream,
      builder: (context, _) {
        return MaterialApp(
          title: 'PeerLink',
          debugShowCheckedModeBanner: false,
          theme: PeerLinkTheme.lightTheme,
          themeMode: ThemeMode.light,
          home: MainNavigationShell(initialIndex: initialIndex),
        );
      },
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  final int initialIndex;
  const MainNavigationShell({super.key, this.initialIndex = 0});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  late int _currentIndex;
  DateTime? _lastBackPressTime;
  StreamSubscription<List<String>>? _sharedIntentSub;
  bool _isSidebarExpanded = true;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _sharedIntentSub = AndroidNodeBridge.instance.sharedFilesStream.listen((uris) {
      if (uris.isNotEmpty && mounted) {
        ContextualShareSheet.show(context, initialPaths: uris);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkColdStartSharedIntent();
    });
  }

  Future<void> _checkColdStartSharedIntent() async {
    final pending = await AndroidNodeBridge.instance.consumePendingShareIntent();
    if (!mounted || pending == null) return;
    final uris = (pending['uris'] as List<dynamic>?)?.cast<String>() ?? const [];
    final text = pending['text'] as String?;
    if (text != null && text.isNotEmpty) {
      QuickTextService.instance.addSnippet(text);
    }
    if (uris.isNotEmpty) {
      FileStagingService.instance.addPaths(uris);
      if (mounted) {
        ContextualShareSheet.show(context, initialPaths: uris);
      }
    }
  }

  @override
  void dispose() {
    _sharedIntentSub?.cancel();
    super.dispose();
  }

  void _navigateTo(int index) {
    if (mounted && index >= 0 && index <= 8) {
      setState(() => _currentIndex = index);
    }
  }

  Widget _buildActiveScreen(int index) {
    switch (index) {
      case 0:
        return HomeDashboardScreen(
          key: const ValueKey('tab_home'),
          onNavigate: _navigateTo,
        );
      case 1:
        return FileManagerHomeScreen(
          key: const ValueKey('tab_files'),
          onNavigate: _navigateTo,
          showBottomNav: false,
        );
      case 2:
        return DevicesScreen(
          key: const ValueKey('tab_devices'),
          onNavigate: _navigateTo,
        );
      case 3:
        return SharedHubScreen(
          key: const ValueKey('tab_shared'),
          onNavigate: _navigateTo,
        );
      case 4:
        return TransferCenterScreen(
          key: const ValueKey('tab_transfers'),
          onNavigate: _navigateTo,
        );
      case 5:
        return const ActivityScreen(key: ValueKey('tab_activity'));
      case 6:
        return SettingsScreen(
          key: const ValueKey('tab_settings'),
          onNavigate: _navigateTo,
        );
      case 7:
        return SpacesScreen(
          key: const ValueKey('tab_spaces'),
          onNavigate: _navigateTo,
        );
      case 8:
        return SearchScreen(
          key: const ValueKey('tab_search'),
          onNavigate: _navigateTo,
        );
      default:
        return HomeDashboardScreen(
          key: const ValueKey('tab_home'),
          onNavigate: _navigateTo,
        );
    }
  }

  Widget _buildAnimatedBody(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: disableAnimations ? Duration.zero : const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        if (disableAnimations) return child;
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.015),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: _buildActiveScreen(_currentIndex),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () => _navigateTo(0),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () => _navigateTo(1),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () => _navigateTo(2),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () => _navigateTo(3),
        const SingleActivator(LogicalKeyboardKey.digit5, control: true): () => _navigateTo(4),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () => _navigateTo(8),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_currentIndex != 0) _navigateTo(0);
        },
      },
      child: Focus(
        autofocus: true,
        child: PopScope(
          canPop: _currentIndex == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_currentIndex != 0) {
              setState(() => _currentIndex = 0);
              return;
            }
            final now = DateTime.now();
            if (_lastBackPressTime == null ||
                now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
              _lastBackPressTime = now;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Press back again to exit PeerLink'),
                  duration: Duration(seconds: 2),
                ),
              );
            }
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 600;
              final isTablet = constraints.maxWidth >= 600 && constraints.maxWidth < 840;

              if (isDesktop) {
                // Windows Desktop / Wide Viewport Shell (>= 600dp width)
                // Collapsible Navigation Sidebar (Expanded: 240px | Compact: 68px, Tablet defaults to compact)
                final railIndex = _currentIndex <= 6 ? _currentIndex : 0;
                final showExpanded = !isTablet && _isSidebarExpanded;

                return Scaffold(
                  body: Row(
                    children: [
                      NavigationRail(
                        selectedIndex: railIndex,
                        onDestinationSelected: (index) {
                          HapticFeedback.selectionClick();
                          setState(() => _currentIndex = index);
                        },
                        labelType: showExpanded
                            ? NavigationRailLabelType.all
                            : NavigationRailLabelType.none,
                        leading: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16.0),
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _isSidebarExpanded = !_isSidebarExpanded);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFF2563EB),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Icon(
                                  showExpanded ? Icons.menu_open_rounded : Icons.menu_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                        ),
                        trailing: Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 16.0),
                              child: Opacity(
                                opacity: 0.001,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextButton(
                                      onPressed: () => _navigateTo(7),
                                      child: const Text('Spaces'),
                                    ),
                                    TextButton(
                                      onPressed: () => _navigateTo(8),
                                      child: const Text('Search'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        destinations: const [
                          NavigationRailDestination(
                            icon: Icon(Icons.home_outlined),
                            selectedIcon: Icon(Icons.home_rounded),
                            label: Text('Home'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.folder_outlined),
                            selectedIcon: Icon(Icons.folder_rounded),
                            label: Text('Files'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.devices_outlined),
                            selectedIcon: Icon(Icons.devices_rounded),
                            label: Text('Devices'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.share_outlined),
                            selectedIcon: Icon(Icons.share_rounded),
                            label: Text('Shared'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.swap_horiz_outlined),
                            selectedIcon: Icon(Icons.swap_horiz_rounded),
                            label: Text('Transfers'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.history_outlined),
                            selectedIcon: Icon(Icons.history_rounded),
                            label: Text('Activity'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.settings_outlined),
                            selectedIcon: Icon(Icons.settings_rounded),
                            label: Text('Settings'),
                          ),
                        ],
                      ),
                      const VerticalDivider(thickness: 1, width: 1, color: Color(0xFFE2E8F0)),
                      Expanded(
                        child: Column(
                          children: [
                            Expanded(child: _buildAnimatedBody(context)),
                            const FloatingAudioMiniPlayer(),
                            ActiveTransferPill(
                              onOpenActivity: () => _navigateTo(4),
                            ),
                            PersistentStagedTray(
                              onReviewPressed: () => ContextualShareSheet.show(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }

              // Mobile Viewport (< 600dp width)
              // 5 Primary Touch-First Bottom Destinations: Home | Files | Devices | Shared | Transfers
              return Scaffold(
                body: Column(
                  children: [
                    Expanded(child: _buildAnimatedBody(context)),
                    const FloatingAudioMiniPlayer(),
                    ActiveTransferPill(
                      onOpenActivity: () => _navigateTo(4),
                    ),
                    PersistentStagedTray(
                      onReviewPressed: () => ContextualShareSheet.show(context),
                    ),
                  ],
                ),
                bottomNavigationBar: Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      height: 52,
                      child: Row(
                        children: [
                          _buildBottomNavButton(0, Icons.home_rounded, Icons.home_outlined, 'Home', 'bottom_nav_home'),
                          _buildBottomNavButton(1, Icons.folder_rounded, Icons.folder_outlined, 'Files', 'bottom_nav_files'),
                          _buildBottomNavButton(2, Icons.devices_rounded, Icons.devices_outlined, 'Devices', 'bottom_nav_devices'),
                          _buildBottomNavButton(3, Icons.share_rounded, Icons.share_outlined, 'Shared', 'bottom_nav_shared'),
                          _buildBottomNavButton(4, Icons.swap_horiz_rounded, Icons.swap_horiz_outlined, 'Transfers', 'bottom_nav_transfers'),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavButton(
    int index,
    IconData activeIcon,
    IconData inactiveIcon,
    String label,
    String keyName,
  ) {
    final isSelected = (_currentIndex < 5 ? _currentIndex : 0) == index;
    return Expanded(
      child: InkWell(
        key: Key(keyName),
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _currentIndex = index);
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isSelected ? activeIcon : inactiveIcon,
              size: 20,
              color: isSelected ? const Color(0xFF2563EB) : const Color(0xFF64748B),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? const Color(0xFF2563EB) : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
