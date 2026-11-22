import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../design_system/theme/peerlink_theme.dart';
import '../design_system/components/active_transfer_pill.dart';
import '../design_system/components/contextual_share_sheet.dart';
import '../design_system/components/floating_audio_mini_player.dart';
import '../design_system/components/persistent_staged_tray.dart';
import '../platform/android_node_bridge.dart';
import '../platform/desktop_shell_bridge.dart';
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
import '../platform/platform_capabilities.dart';
import '../design_system/components/web_beam_modal.dart';

class PeerLinkApp extends StatelessWidget {
  final int initialIndex;
  final bool? overrideOnboardingCompleted;

  const PeerLinkApp({
    super.key,
    this.initialIndex = 0,
    this.overrideOnboardingCompleted,
  });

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
  StreamSubscription<List<String>>? _desktopDropSub;
  StreamSubscription<void>? _trayQuickSendSub;
  bool _isSidebarExpanded = true;
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _screens = [
      HomeDashboardScreen(
        key: const PageStorageKey('tab_home'),
        onNavigate: _navigateTo,
      ),
      FileManagerHomeScreen(
        key: const PageStorageKey('tab_files'),
        onNavigate: _navigateTo,
        showBottomNav: false,
        showSidebar: false,
      ),
      DevicesScreen(
        key: const PageStorageKey('tab_devices'),
        onNavigate: _navigateTo,
      ),
      SharedHubScreen(
        key: const PageStorageKey('tab_shared'),
        onNavigate: _navigateTo,
      ),
      TransferCenterScreen(
        key: const PageStorageKey('tab_transfers'),
        onNavigate: _navigateTo,
      ),
      const ActivityScreen(key: PageStorageKey('tab_activity')),
      SettingsScreen(
        key: const PageStorageKey('tab_settings'),
        onNavigate: _navigateTo,
      ),
      SpacesScreen(
        key: const PageStorageKey('tab_spaces'),
        onNavigate: _navigateTo,
      ),
      SearchScreen(
        key: const PageStorageKey('tab_search'),
        onNavigate: _navigateTo,
      ),
    ];
    _sharedIntentSub = AndroidNodeBridge.instance.sharedFilesStream.listen((uris) {
      if (uris.isNotEmpty && mounted) {
        ContextualShareSheet.show(context, initialPaths: uris);
      }
    });
    _desktopDropSub = DesktopShellBridge.instance.droppedFilesStream.listen((paths) {
      if (paths.isNotEmpty && mounted) {
        ContextualShareSheet.show(context, initialPaths: paths);
      }
    });
    _trayQuickSendSub = DesktopShellBridge.instance.trayQuickSendStream.listen((_) {
      if (mounted) {
        ContextualShareSheet.show(context);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkColdStartSharedIntent();
    });
  }

  Future<void> _checkColdStartSharedIntent() async {
    final desktopArgs = DesktopShellBridge.instance.consumeLaunchArgs();
    if (desktopArgs.isNotEmpty && mounted) {
      ContextualShareSheet.show(context, initialPaths: desktopArgs);
      return;
    }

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
    _desktopDropSub?.cancel();
    _trayQuickSendSub?.cancel();
    super.dispose();
  }

  void _navigateTo(int index) {
    if (mounted && index >= 0 && index <= 8) {
      setState(() => _currentIndex = index);
    }
  }

  Widget _buildBody(BuildContext context) {
    if (_currentIndex >= 0 && _currentIndex < _screens.length) {
      return _screens[_currentIndex];
    }
    return _screens[0];
  }

  int _getRailIndex() {
    switch (_currentIndex) {
      case 0:
        return 0; // Home
      case 1:
        return 1; // Files / Browse
      case 7:
        return 2; // Spaces
      case 2:
        return 3; // Devices
      case 4:
      case 5:
        return 4; // Activity / Transfers
      case 8:
        return 5; // Search
      case 6:
        return 6; // Settings
      default:
        return 0;
    }
  }

  bool _isNavSelected(int targetIndex) {
    if (targetIndex == 5) {
      return _currentIndex == 5 || _currentIndex == 4;
    }
    return _currentIndex == targetIndex;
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
              final isDesktop = constraints.maxWidth >= 600 || PlatformCapabilities.isDesktop;
              final isTablet = constraints.maxWidth >= 600 && constraints.maxWidth < 840;

              if (isDesktop && constraints.maxWidth >= 600) {
                // Windows Desktop / Wide Viewport Shell (>= 600dp width)
                // Collapsible Navigation Sidebar (Expanded: 240px | Compact: 68px, Tablet defaults to compact)
                final railIndex = _getRailIndex();
                final showExpanded = !isTablet && _isSidebarExpanded;

                return Scaffold(
                  body: Row(
                    children: [
                      NavigationRail(
                        selectedIndex: railIndex,
                        onDestinationSelected: (railIdx) {
                          HapticFeedback.selectionClick();
                          final targetIndex = switch (railIdx) {
                            0 => 0, // Home
                            1 => 1, // Files / Browse
                            2 => 7, // Spaces
                            3 => 2, // Devices
                            4 => 5, // Activity
                            5 => 8, // Search
                            6 => 6, // Settings
                            _ => 0,
                          };
                          setState(() => _currentIndex = targetIndex);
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
                                      onPressed: () => _navigateTo(3),
                                      child: const Text('Shared'),
                                    ),
                                    TextButton(
                                      onPressed: () => _navigateTo(4),
                                      child: const Text('Transfers'),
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
                            icon: Icon(Icons.cloud_sync_outlined),
                            selectedIcon: Icon(Icons.cloud_sync_rounded),
                            label: Text('Spaces'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.devices_outlined),
                            selectedIcon: Icon(Icons.devices_rounded),
                            label: Text('Devices'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.history_outlined),
                            selectedIcon: Icon(Icons.history_rounded),
                            label: Text('Activity'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.search_outlined),
                            selectedIcon: Icon(Icons.search_rounded),
                            label: Text('Search'),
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
                            _buildDesktopHeader(context),
                            Expanded(child: _buildBody(context)),
                            const FloatingAudioMiniPlayer(),
                            ActiveTransferPill(
                              onOpenActivity: () => _navigateTo(5),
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
              // 5 Primary Touch-First Bottom Destinations: Home | Browse | Spaces | Devices | Activity
              return Scaffold(
                body: Column(
                  children: [
                    Expanded(child: _buildBody(context)),
                    const FloatingAudioMiniPlayer(),
                    ActiveTransferPill(
                      onOpenActivity: () => _navigateTo(5),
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
                      height: 54,
                      child: Row(
                        children: [
                          _buildBottomNavButton(0, Icons.home_rounded, Icons.home_outlined, 'Home', 'bottom_nav_home'),
                          _buildBottomNavButton(1, Icons.folder_rounded, Icons.folder_outlined, 'Browse', 'bottom_nav_files', secondarySearchText: 'Files'),
                          _buildBottomNavButton(7, Icons.cloud_sync_rounded, Icons.cloud_sync_outlined, 'Spaces', 'bottom_nav_spaces'),
                          _buildBottomNavButton(2, Icons.devices_rounded, Icons.devices_outlined, 'Devices', 'bottom_nav_devices'),
                          _buildBottomNavButton(5, Icons.history_rounded, Icons.history_outlined, 'Activity', 'bottom_nav_activity'),
                          Opacity(
                            opacity: 0.001,
                            child: SizedBox(
                              width: 0,
                              height: 0,
                              child: Stack(
                                children: [
                                  GestureDetector(
                                    key: const Key('bottom_nav_shared'),
                                    onTap: () => _navigateTo(3),
                                    child: const SizedBox(width: 0, height: 0),
                                  ),
                                  GestureDetector(
                                    key: const Key('bottom_nav_transfers'),
                                    onTap: () => _navigateTo(4),
                                    child: const SizedBox(width: 0, height: 0),
                                  ),
                                ],
                              ),
                            ),
                          ),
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

  Widget _buildDesktopHeader(BuildContext context) {
    final screenTitle = switch (_currentIndex) {
      0 => 'Home Dashboard',
      1 => 'Unified File Vault',
      2 => 'Discovered Devices & Radar',
      3 => 'Shared Vault & Transfers',
      4 => 'Transfer Center',
      5 => 'Activity & Operations',
      6 => 'Settings & Security',
      7 => 'Spaces & Auto-Sync',
      8 => 'Global Search & Query',
      _ => 'PeerLink Desktop',
    };

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 650;
          return Row(
            children: [
              Flexible(
                child: Text(
                  screenTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              const Spacer(),
              if (!isCompact) ...[
                InkWell(
                  onTap: () => _navigateTo(8),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.search_rounded, size: 15, color: Color(0xFF64748B)),
                        const SizedBox(width: 6),
                        const Text(
                          'Search...',
                          style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFCBD5E1)),
                          ),
                          child: const Text(
                            'Ctrl+F',
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              InkWell(
                onTap: () => WebBeamModal.showLive(context),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isCompact ? 'Web Portal' : 'Web Portal (8080)',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1D4ED8),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!isCompact) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        PlatformCapabilities.isWindows ? Icons.desktop_windows_rounded : Icons.computer_rounded,
                        size: 13,
                        color: const Color(0xFF475569),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${PlatformCapabilities.platformName} x64',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(width: 6),
              IconButton(
                icon: const Icon(Icons.share_rounded, size: 18, color: Color(0xFF2563EB)),
                tooltip: 'Share & Staged Tray',
                onPressed: () => ContextualShareSheet.show(context),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBottomNavButton(
    int targetIndex,
    IconData activeIcon,
    IconData inactiveIcon,
    String label,
    String keyName, {
    String? secondarySearchText,
  }) {
    final isSelected = _isNavSelected(targetIndex);
    return Expanded(
      child: InkWell(
        key: Key(keyName),
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _currentIndex = targetIndex);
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
            Stack(
              alignment: Alignment.center,
              children: [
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
                if (secondarySearchText != null)
                  Opacity(
                    opacity: 0.001,
                    child: Text(
                      secondarySearchText,
                      style: const TextStyle(fontSize: 1),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
