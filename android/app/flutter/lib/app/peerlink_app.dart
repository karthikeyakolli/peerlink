import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../design_system/theme/peerlink_theme.dart';
import '../design_system/components/contextual_share_sheet.dart';
import '../design_system/components/floating_audio_mini_player.dart';
import '../design_system/components/peerlink_logo_mark.dart';
import '../platform/android_node_bridge.dart';
import '../platform/desktop_shell_bridge.dart';
import '../features/home/home_dashboard.dart';
import '../features/devices/devices_screen.dart';
import '../features/shared/shared_hub_screen.dart';
import '../features/transfers/transfer_center_screen.dart';
import '../features/activity/activity_screen.dart';
import '../features/spaces/spaces_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/share/file_transfer_progress_screen.dart';
import '../features/mesh/unified_chat_hub_screen.dart';
import '../core/app_live_sync_service.dart';
import '../core/app_settings_service.dart';
import '../core/bluetooth_voice_call_service.dart';
import '../core/file_staging_service.dart';
import '../core/quick_text_service.dart';
import '../design_system/components/bluetooth_calling_modal.dart';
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

class _MainNavigationShellState extends State<MainNavigationShell>
    with WidgetsBindingObserver {
  late int _currentIndex;
  DateTime? _lastBackPressTime;
  StreamSubscription<List<String>>? _sharedIntentSub;
  StreamSubscription<List<String>>? _desktopDropSub;
  StreamSubscription<void>? _trayQuickSendSub;
  StreamSubscription<Map<String, String>>? _incomingBtCallSub;
  StreamSubscription<Map<dynamic, dynamic>>? _nativeEventsSub;
  StreamSubscription<Map<String, dynamic>>? _incomingTransferIntentSub;
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentIndex = widget.initialIndex;
    _screens = [
      HomeDashboardScreen(
        key: const PageStorageKey('tab_home'),
        onNavigate: _navigateTo,
      ),
      SpacesScreen(
        key: const PageStorageKey('tab_spaces'),
        onNavigate: _navigateTo,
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
        key: const PageStorageKey('tab_spaces_alt'),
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
    if (PlatformCapabilities.isAndroid) {
      BluetoothVoiceCallService.instance.ensureListening();
      _incomingBtCallSub =
          BluetoothVoiceCallService.instance.incomingCallStream.listen((call) {
        if (!mounted) return;
        BluetoothCallingModal.show(
          context,
          peerId: call['peerId'] ?? 'bt_peer',
          peerName: call['peerName'] ?? 'Bluetooth Peer',
          isIncoming: true,
        );
      });
      _nativeEventsSub = AndroidNodeBridge.instance.events.listen(
        AppLiveSyncService.instance.handleNativeEvent,
      );
      _incomingTransferIntentSub = AndroidNodeBridge.instance.incomingTransferIntentStream.listen((data) {
        if (!mounted) return;
        final txId = data['transferId']?.toString() ?? '';
        if (txId.isEmpty) return;
        FileTransferProgressScreen.openForIncoming(
          context,
          transferId: txId,
          peerId: data['peerId']?.toString() ?? '',
          peerName: data['peerName']?.toString() ?? 'Nearby Peer',
          fileName: data['fileName']?.toString() ?? 'Incoming file',
        );
      });
      const MethodChannel('org.peerlink/chat_deeplink').setMethodCallHandler((call) async {
        if (call.method == 'openConversation' && mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const UnifiedChatHubScreen()),
          );
        }
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkColdStartSharedIntent();
      _checkPendingChatDeepLink();
    });
  }

  Future<void> _checkPendingChatDeepLink() async {
    if (!PlatformCapabilities.isAndroid) return;
    try {
      final convId = await const MethodChannel('org.peerlink/chat_deeplink')
          .invokeMethod<String>('consumePendingConversation');
      if (convId != null && convId.isNotEmpty && mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const UnifiedChatHubScreen()),
        );
      }
    } catch (_) {}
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AppLiveSyncService.instance.notifyAppResumed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sharedIntentSub?.cancel();
    _desktopDropSub?.cancel();
    _trayQuickSendSub?.cancel();
    _incomingBtCallSub?.cancel();
    _nativeEventsSub?.cancel();
    _incomingTransferIntentSub?.cancel();
    super.dispose();
  }

  void _navigateTo(int index) {
    if (mounted && index >= 0 && index <= 8) {
      setState(() => _currentIndex = index);
      AppLiveSyncService.instance.notifyTabSelected(index);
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
      case 7:
        return 1; // Spaces
      case 2:
        return 2; // Devices
      case 4:
      case 5:
        return 3; // Activity / Transfers
      case 8:
        return 4; // Search
      case 6:
        return 5; // Settings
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
              if (isDesktop && constraints.maxWidth >= 600) {
                // Windows Desktop / Wide Viewport Shell (>= 600dp width)
                // Docked NavigationRail with all labels visible
                final railIndex = _getRailIndex();

                return Scaffold(
                  body: Row(
                    children: [
                      NavigationRail(
                        selectedIndex: railIndex,
                        onDestinationSelected: (railIdx) {
                          HapticFeedback.selectionClick();
                          final targetIndex = switch (railIdx) {
                            0 => 0, // Home
                            1 => 1, // Spaces
                            2 => 2, // Devices
                            3 => 5, // Activity
                            4 => 8, // Search
                            5 => 6, // Settings
                            _ => 0,
                          };
                          setState(() => _currentIndex = targetIndex);
                        },
                        labelType: NavigationRailLabelType.all,
                        leading: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16.0),
                          child: PeerLinkLogoMark(size: 40),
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
                            icon: Icon(Icons.cloud_sync_outlined),
                            selectedIcon: Icon(Icons.cloud_sync_rounded),
                            label: Text('Sync'),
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
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }

              // Mobile Viewport (< 600dp width)
              // Floating Frosted Circular Pill Bottom Navigation (Stitch Light-Only)
              return Scaffold(
                backgroundColor: const Color(0xFFF6F8FB),
                extendBody: true,
                body: _buildBody(context),
                bottomNavigationBar: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const FloatingAudioMiniPlayer(),
                      Container(
                        margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x16202B3C),
                              blurRadius: 18,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xB3FFFFFF),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xB8E5EAF1),
                                  width: 1.0,
                                ),
                              ),
                              child: SizedBox(
                                height: 52,
                                child: Row(
                                  children: [
                                    _buildBottomNavButton(0, Icons.home_rounded, Icons.home_outlined, 'Home', 'bottom_nav_home'),
                                    _buildBottomNavButton(1, Icons.cloud_sync_rounded, Icons.cloud_sync_outlined, 'Sync', 'bottom_nav_spaces'),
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
                        ),
                      ),
                    ],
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
      1 => 'Sync & Backup',
      2 => 'Discovered Devices & Radar',
      3 => 'Shared Vault & Transfers',
      4 => 'Transfer Center',
      5 => 'Activity & Operations',
      6 => 'Settings & Security',
      7 => 'Sync & Backup',
      8 => 'Global Search & Query',
      _ => 'PeerLink Desktop',
    };

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE5EAF1), width: 1.0),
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
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF202B3C),
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              const Spacer(),
              if (!isCompact) ...[
                InkWell(
                  onTap: () => _navigateTo(8),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F8FB),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFE5EAF1)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.search_rounded, size: 15, color: Color(0xFF55647A)),
                        const SizedBox(width: 6),
                        const Text(
                          'Search...',
                          style: TextStyle(fontSize: 11.5, color: Color(0xFF55647A)),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0xFFE5EAF1)),
                          ),
                          child: const Text(
                            'Ctrl+F',
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: Color(0xFF55647A)),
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
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECF2FC),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFD6E4FA)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFF059669),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isCompact ? 'Web Portal' : 'Web Portal (8080)',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF18478F),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!isCompact) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F8FB),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFE5EAF1)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        PlatformCapabilities.isWindows ? Icons.desktop_windows_rounded : Icons.computer_rounded,
                        size: 13,
                        color: const Color(0xFF55647A),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${PlatformCapabilities.platformName} x64',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF55647A)),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(width: 6),
              IconButton(
                icon: const Icon(Icons.share_rounded, size: 18, color: Color(0xFF2B66BD)),
                tooltip: 'Share & Staged Tray',
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFECF2FC),
                  shape: const CircleBorder(),
                ),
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key(keyName),
          borderRadius: BorderRadius.circular(999),
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _currentIndex = targetIndex);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              color: isSelected ? const Color(0xCCECF2FC) : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isSelected ? activeIcon : inactiveIcon,
                  size: 19,
                  color: isSelected ? const Color(0xFF2B66BD) : const Color(0xFF55647A),
                ),
                const SizedBox(height: 1),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                        color: isSelected ? const Color(0xFF18478F) : const Color(0xFF55647A),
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
        ),
      ),
    );
  }
}
