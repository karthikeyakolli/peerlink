import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_live_sync_service.dart';
import '../../core/received_files_service.dart';
import '../../core/file_staging_service.dart';
import '../../core/media/playback_backend.dart';
import '../../platform/platform_capabilities.dart';
import '../../platform/android_node_bridge.dart';
import '../../platform/windows_file_dialog.dart';
import '../../design_system/components/file_preview_thumbnail.dart';
import '../media/video_theater_player.dart';
import 'peerlink_send_radar_view.dart';

/// Item representation for the Send Selection screen.
class SendSelectItem {
  final String path;
  final String name;
  final double sizeMb;
  final String origin;
  final ReceivedFileCategory category;
  final bool isSample;
  final DateTime? modifiedAt;

  const SendSelectItem({
    required this.path,
    required this.name,
    required this.sizeMb,
    required this.origin,
    required this.category,
    this.isSample = false,
    this.modifiedAt,
  });

  String get formattedSize {
    if (sizeMb >= 1024) {
      return '${(sizeMb / 1024).toStringAsFixed(1)} GB';
    }
    return '${sizeMb.toStringAsFixed(1)} MB';
  }

  String get formattedDate {
    final dt = modifiedAt;
    if (dt == null) return '';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  String get sizeAndDate {
    final date = formattedDate;
    return date.isEmpty ? formattedSize : '$formattedSize · $date';
  }
}

/// SHAREit-True File Selection Screen (`ContentPagersActivity` Parity).
///
/// Features:
/// - Clean brand navigation bar with back, title, subtitle, browse, search, and Select all / Clear all.
/// - Sliding category tab bar with active blue underline indicator:
///   Apps, Photos, Videos, Audio, Documents, Files.
/// - Category-specific layout views:
///   - Photos: 4-column thumbnail grid with top-right circular checkmark badge.
///   - Videos: 3-column video grid with duration overlay pills and circular checkmarks.
///   - Apps: High-density vertical list with app icons, version/size subtitle, and circular checkmarks.
///   - Audio: Clean track list with music art container, duration/size, and circular checkmarks.
///   - Documents & Files: Formatted cards with extension badges (PDF, DOCX, ZIP) and circular checkmarks.
/// - Sticky bottom selection action bar with live item count, total size calculation, and "Choose peer" button.
class PeerLinkSendSelectView extends StatefulWidget {
  final List<String>? initialSelectedPaths;
  final List<SendSelectItem>? customItems;
  final String? initialCategoryTab;
  final void Function(List<String> selectedPaths)? onPeerSelectCompleted;

  const PeerLinkSendSelectView({
    super.key,
    this.initialSelectedPaths,
    this.customItems,
    this.initialCategoryTab,
    this.onPeerSelectCompleted,
  });

  static Future<void> open(
    BuildContext context, {
    List<String>? initialSelectedPaths,
    List<SendSelectItem>? customItems,
    String? initialCategoryTab,
    void Function(List<String> selectedPaths)? onPeerSelectCompleted,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PeerLinkSendSelectView(
          initialSelectedPaths: initialSelectedPaths,
          customItems: customItems,
          initialCategoryTab: initialCategoryTab,
          onPeerSelectCompleted: onPeerSelectCompleted,
        ),
      ),
    );
  }

  @override
  State<PeerLinkSendSelectView> createState() => _PeerLinkSendSelectViewState();
}

class _PeerLinkSendSelectViewState extends State<PeerLinkSendSelectView> {
  // SHAREit-True Design Tokens
  static const Color colorPrimary = Color(0xFF1D4ED8); // Vibrant Blue
  static const Color colorPrimaryDark = Color(0xFF1E40AF);
  static const Color colorSurface = Color(0xFFFFFFFF);
  static const Color colorBackground = Color(0xFFF8FAFC);
  static const Color colorTextPrimary = Color(0xFF0F172A);
  static const Color colorTextSecondary = Color(0xFF64748B);
  static const Color colorBorder = Color(0xFFE2E8F0);

  String _selectedCategoryTab = 'photos'; // apps, photos, videos, audio, documents, files
  final Set<String> _selectedPaths = <String>{};
  List<SendSelectItem> _items = [];
  bool _isLoading = true;
  String _searchQuery = '';
  bool _isSearchVisible = false;
  bool _isGridLayout = true;
  String _sortMode = 'newest'; // newest, name, size
  String _activePreset = 'all'; // all, recent24h, largeVideos, screenshots
  bool _hasAllFilesAccess = true;
  final TextEditingController _searchController = TextEditingController();
  StreamSubscription<void>? _filesSub;
  StreamSubscription<void>? _resumeSub;

  @override
  void initState() {
    super.initState();
    if (widget.initialCategoryTab != null && widget.initialCategoryTab!.isNotEmpty) {
      _selectedCategoryTab = widget.initialCategoryTab!;
    }
    if (widget.initialSelectedPaths != null) {
      _selectedPaths.addAll(widget.initialSelectedPaths!);
    } else {
      for (final s in FileStagingService.instance.stagedFiles) {
        if (s.selected) _selectedPaths.add(s.path);
      }
    }
    _loadItems();
    _filesSub = AppLiveSyncService.instance.filesChanged.listen((_) {
      if (mounted && widget.customItems == null) _loadItems();
    });
    _resumeSub = AppLiveSyncService.instance.appResumed.listen((_) {
      if (mounted && widget.customItems == null) _loadItems();
    });
  }

  @override
  void dispose() {
    _filesSub?.cancel();
    _resumeSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadItems() async {
    setState(() => _isLoading = true);
    if (PlatformCapabilities.isAndroid && widget.customItems == null) {
      try {
        final ok = await AndroidNodeBridge.instance.hasAllFilesAccess();
        _hasAllFilesAccess = ok;
      } catch (_) {}
    }
    try {
      if (widget.customItems != null) {
        _items = List.of(widget.customItems!);
      } else {
        final List<SendSelectItem> loaded = [];
        final Set<String> seenPaths = <String>{};
        final Set<String> seenIdentity = <String>{};

        void addFileItem(File file, {String? defaultOrigin, ReceivedFileCategory? explicitCategory}) {
          try {
            final normalized = file.path.replaceAll('\\', '/');
            if (seenPaths.contains(normalized)) return;

            final stat = file.statSync();
            if (stat.type != FileSystemEntityType.file) return;

            final name = file.uri.pathSegments.isNotEmpty ? file.uri.pathSegments.last : file.path;
            if (name.startsWith('.') || name.isEmpty) return;

            final lowerName = name.toLowerCase();
            // Skip junk, temp, partial-download, and cache artifacts
            const junkExact = {'thumbs.db', 'desktop.ini', '.ds_store'};
            const junkSuffixes = [
              '.tmp',
              '.part',
              '.crdownload',
              '.cache',
              '.bak',
              '.old',
              '.log',
              '.swp',
              '.nomedia',
              '.chk',
            ];
            if (junkExact.contains(lowerName) || junkSuffixes.any(lowerName.endsWith)) {
              return;
            }

            final identity = '${name.toLowerCase()}_${stat.size}';
            if (seenIdentity.contains(identity)) return;

            seenPaths.add(normalized);
            seenIdentity.add(identity);

            final sizeMb = (stat.size / (1024 * 1024));
            final category = explicitCategory ?? _resolveCategoryFromExtension(name);
            final origin = defaultOrigin ?? _resolveOriginLabel(normalized, category);

            loaded.add(
              SendSelectItem(
                path: file.path,
                name: name,
                sizeMb: double.parse(sizeMb.toStringAsFixed(1)),
                origin: origin,
                category: category,
                modifiedAt: stat.modified,
              ),
            );
          } catch (_) {}
        }

        // 1. Vault received files
        final realVaultFiles = await ReceivedFilesService.instance.getReceivedFiles();
        for (final f in realVaultFiles) {
          if (f.isDirectory) continue;
          final file = File(f.path);
          addFileItem(file, defaultOrigin: 'Vault', explicitCategory: f.category);
        }

        // 2. Discover standard device directories
        final List<Directory> searchDirs = [];

        // Android standard storage locations
        const androidBase = '/storage/emulated/0';
        if (Directory(androidBase).existsSync()) {
          for (final sub in ['DCIM', 'Pictures', 'Movies', 'Download', 'Documents', 'Music']) {
            final d = Directory('$androidBase/$sub');
            if (d.existsSync()) searchDirs.add(d);
          }
        }

        // Desktop standard storage locations (Windows / macOS / Linux)
        final userHome = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
        if (userHome != null && Directory(userHome).existsSync()) {
          for (final sub in ['Downloads', 'Documents', 'Pictures', 'Videos', 'Music']) {
            final d = Directory('$userHome\\$sub');
            if (d.existsSync()) searchDirs.add(d);
          }
        }

        // Skip project build output directory (dist_share) so only real device files appear

        // Scan discovered directories
        for (final dir in searchDirs) {
          try {
            final originName = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
            final entries = dir.listSync(recursive: false, followLinks: false);
            for (final entity in entries) {
              if (entity is File) {
                addFileItem(entity, defaultOrigin: originName);
              } else if (entity is Directory && !entity.path.endsWith('.thumbnails') && !entity.path.endsWith('AppData')) {
                try {
                  for (final subEntity in entity.listSync(recursive: false, followLinks: false)) {
                    if (subEntity is File) {
                      addFileItem(subEntity, defaultOrigin: originName);
                    }
                  }
                } catch (_) {}
              }
            }
          } catch (_) {}
        }

        if (loaded.isEmpty && widget.customItems != null) {
          loaded.addAll(widget.customItems!);
        }

        _items = loaded;
      }

      if (widget.initialSelectedPaths == null && _selectedPaths.isEmpty && widget.customItems != null && _items.isNotEmpty) {
        for (int i = 0; i < 2 && i < _items.length; i++) {
          _selectedPaths.add(_items[i].path);
        }
      }
    } catch (_) {
      _items = widget.customItems != null ? List.of(widget.customItems!) : [];
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  ReceivedFileCategory _resolveCategoryFromExtension(String name) {
    final dot = name.lastIndexOf('.');
    final ext = (dot != -1 && dot < name.length - 1) ? name.substring(dot + 1).toLowerCase() : '';
    const photoExts = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif', 'svg', 'raw', 'dng', 'cr2', 'nef', 'ico'};
    const videoExts = {'mp4', 'mkv', 'mov', 'avi', 'webm', 'flv', 'wmv', '3gp', 'ts', 'm4v', 'mpeg', 'mpg'};
    const audioExts = {'mp3', 'm4a', 'aac', 'wav', 'flac', 'ogg', 'opus', 'wma', 'mid', 'midi'};
    const docExts = {'pdf', 'docx', 'doc', 'xlsx', 'xls', 'csv', 'tsv', 'pptx', 'ppt', 'txt', 'md', 'rtf', 'odt', 'json', 'log'};
    const appExts = {'apk', 'exe', 'msi', 'dmg', 'appimage', 'deb', 'rpm'};
    const archiveExts = {'zip', 'tar', 'gz', 'bz2', 'xz', '7z', 'rar', 'iso'};

    if (photoExts.contains(ext)) return ReceivedFileCategory.photos;
    if (videoExts.contains(ext)) return ReceivedFileCategory.videos;
    if (audioExts.contains(ext)) return ReceivedFileCategory.audio;
    if (docExts.contains(ext)) return ReceivedFileCategory.documents;
    if (appExts.contains(ext)) return ReceivedFileCategory.apps;
    if (archiveExts.contains(ext)) return ReceivedFileCategory.archives;
    return ReceivedFileCategory.other;
  }

  String _resolveOriginLabel(String path, ReceivedFileCategory category) {
    final lower = path.toLowerCase();
    if (lower.contains('camera') || lower.contains('dcim')) return 'Camera';
    if (lower.contains('download')) return 'Downloads';
    if (lower.contains('movie') || lower.contains('video')) return 'Videos';
    if (lower.contains('document')) return 'Documents';
    if (lower.contains('music') || lower.contains('audio')) return 'Audio';
    switch (category) {
      case ReceivedFileCategory.photos:
        return 'Camera';
      case ReceivedFileCategory.videos:
        return 'Videos';
      case ReceivedFileCategory.audio:
        return 'Audio';
      case ReceivedFileCategory.documents:
        return 'Documents';
      default:
        return 'Vault';
    }
  }

  List<SendSelectItem> get _filteredItems {
    return _items.where((item) {
      if (_selectedCategoryTab == 'apps' && item.category != ReceivedFileCategory.apps) {
        return false;
      }
      if (_selectedCategoryTab == 'photos' && item.category != ReceivedFileCategory.photos) {
        return false;
      }
      if (_selectedCategoryTab == 'videos' && item.category != ReceivedFileCategory.videos) {
        return false;
      }
      if (_selectedCategoryTab == 'audio' && item.category != ReceivedFileCategory.audio) {
        return false;
      }
      if (_selectedCategoryTab == 'documents' && item.category != ReceivedFileCategory.documents) {
        return false;
      }
      if (_selectedCategoryTab == 'files') {
        final lower = item.name.toLowerCase();
        final isApkBundle = lower.endsWith('.apk') ||
            lower.endsWith('.apks') ||
            lower.endsWith('.xapk') ||
            lower.endsWith('.aab');
        if (isApkBundle ||
            item.category == ReceivedFileCategory.apps ||
            item.category == ReceivedFileCategory.photos ||
            item.category == ReceivedFileCategory.videos ||
            item.category == ReceivedFileCategory.audio) {
          return false;
        }
      }

      if (_activePreset == 'recent24h') {
        final mod = item.modifiedAt;
        if (mod == null || DateTime.now().difference(mod).inHours > 24) {
          return false;
        }
      } else if (_activePreset == 'largeVideos') {
        if (item.category != ReceivedFileCategory.videos || item.sizeMb < 10.0) {
          return false;
        }
      } else if (_activePreset == 'screenshots') {
        final lower = item.name.toLowerCase();
        if (!lower.contains('screenshot') && !item.path.toLowerCase().contains('screenshot')) {
          return false;
        }
      }

      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        if (!item.name.toLowerCase().contains(query) &&
            !item.origin.toLowerCase().contains(query)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  List<SendSelectItem> get _sortedFilteredItems {
    final list = List<SendSelectItem>.from(_filteredItems);
    switch (_sortMode) {
      case 'name':
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case 'size':
        list.sort((a, b) => b.sizeMb.compareTo(a.sizeMb));
        break;
      default: // newest
        list.sort((a, b) {
          final da = a.modifiedAt;
          final db = b.modifiedAt;
          if (da == null && db == null) return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          if (da == null) return 1;
          if (db == null) return -1;
          return db.compareTo(da);
        });
    }
    return list;
  }

  String get _sortLabel => switch (_sortMode) {
        'name' => 'Name',
        'size' => 'Size',
        _ => 'Newest',
      };

  void _cycleSortMode() {
    HapticFeedback.selectionClick();
    setState(() {
      _sortMode = switch (_sortMode) {
        'newest' => 'name',
        'name' => 'size',
        _ => 'newest',
      };
    });
  }

  double get _totalSelectedMb {
    double total = 0.0;
    for (final item in _items) {
      if (_selectedPaths.contains(item.path)) {
        total += item.sizeMb;
      }
    }
    return total;
  }

  void _toggleSelectAll() {
    HapticFeedback.selectionClick();
    final visible = _filteredItems;
    if (visible.isEmpty) return;

    final allSelected = visible.every((item) => _selectedPaths.contains(item.path));
    setState(() {
      if (allSelected) {
        for (final item in visible) {
          _selectedPaths.remove(item.path);
        }
      } else {
        for (final item in visible) {
          _selectedPaths.add(item.path);
        }
      }
    });
  }

  void _toggleItemSelection(SendSelectItem item) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedPaths.contains(item.path)) {
        _selectedPaths.remove(item.path);
      } else {
        _selectedPaths.add(item.path);
      }
    });
  }

  void _openMediaPlayer(SendSelectItem item) {
    HapticFeedback.selectionClick();
    VideoTheaterPlayer.open(
      context,
      source: MediaSourceDescriptor.fromFilePath(item.path, title: item.name),
    );
  }

  Future<void> _pickExternalFiles() async {
    HapticFeedback.selectionClick();
    List<String> picked = [];
    if (PlatformCapabilities.isAndroid) {
      picked = await AndroidNodeBridge.instance.pickContentUris();
    } else if (PlatformCapabilities.isWindows) {
      picked = await WindowsFileDialog.pickFiles();
    }

    if (picked.isNotEmpty && mounted) {
      setState(() {
        for (final p in picked) {
          final name = p.split(RegExp(r'[\\/]')).last;
          final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
          ReceivedFileCategory cat = ReceivedFileCategory.other;
          if (['jpg', 'jpeg', 'png', 'webp', 'dng', 'gif'].contains(ext)) {
            cat = ReceivedFileCategory.photos;
          } else if (['mp4', 'mkv', 'mov', 'webm'].contains(ext)) {
            cat = ReceivedFileCategory.videos;
          } else if (['mp3', 'wav', 'flac', 'aac', 'ogg'].contains(ext)) {
            cat = ReceivedFileCategory.audio;
          } else if (['pdf', 'doc', 'docx', 'txt'].contains(ext)) {
            cat = ReceivedFileCategory.documents;
          }

          final newItem = SendSelectItem(
            path: p,
            name: name,
            sizeMb: 1.0,
            origin: 'Picked',
            category: cat,
          );
          if (!_items.any((i) => i.path == p)) {
            _items.insert(0, newItem);
          }
          _selectedPaths.add(p);
        }
      });
      FileStagingService.instance.addPaths(picked);
    }
  }

  void _proceedToPeerRadar() {
    HapticFeedback.mediumImpact();
    if (_selectedPaths.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one item to send.'),
          backgroundColor: Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final selectedList = _selectedPaths.toList();
    FileStagingService.instance.addPaths(selectedList);

    if (widget.onPeerSelectCompleted != null) {
      widget.onPeerSelectCompleted!(selectedList);
    } else {
      PeerLinkSendRadarView.open(context, selectedPaths: selectedList);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleItems = _sortedFilteredItems;
    final allSelected = visibleItems.isNotEmpty &&
        visibleItems.every((item) => _selectedPaths.contains(item.path));

    return Scaffold(
      backgroundColor: colorBackground,
      body: SafeArea(
        child: Column(
          children: [
            // Contextual Header
            Container(
              decoration: const BoxDecoration(
                color: colorSurface,
                border: Border(
                  bottom: BorderSide(color: colorBorder, width: 1.0),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                    child: Row(
                      children: [
                        // Back Button
                        InkWell(
                          key: const Key('send_select_back_button'),
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => Navigator.of(context).maybePop(),
                          child: Container(
                            width: 34,
                            height: 34,
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.arrow_back_rounded,
                              size: 22,
                              color: colorTextPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Title & Operation Subtitle
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Select files',
                                key: Key('send_select_title'),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: colorTextPrimary,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                'Pick files to send',
                                key: Key('send_select_subtitle'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: colorTextSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        // Browse files button (compact)
                        IconButton(
                          key: const Key('send_select_browse_button'),
                          icon: const Icon(Icons.add_circle_outline_rounded, color: colorPrimary, size: 20),
                          tooltip: 'Browse device files',
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                          onPressed: _pickExternalFiles,
                        ),
                        // Layout Toggle (Curved-Square Grid / Row List)
                        IconButton(
                          key: const Key('send_select_layout_toggle'),
                          icon: Icon(
                            _isGridLayout ? Icons.view_agenda_outlined : Icons.grid_view_rounded,
                            color: colorTextSecondary,
                            size: 20,
                          ),
                          tooltip: _isGridLayout ? 'Switch to row view' : 'Switch to grid view',
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() => _isGridLayout = !_isGridLayout);
                          },
                        ),
                        // Search button (compact)
                        IconButton(
                          key: const Key('send_select_search_toggle'),
                          icon: Icon(
                            _isSearchVisible ? Icons.search_off_rounded : Icons.search_rounded,
                            color: colorTextSecondary,
                            size: 20,
                          ),
                          tooltip: 'Search items',
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                          onPressed: () {
                            setState(() {
                              _isSearchVisible = !_isSearchVisible;
                              if (!_isSearchVisible) {
                                _searchQuery = '';
                                _searchController.clear();
                              }
                            });
                          },
                        ),
                        const SizedBox(width: 4),
                        // Select all toggle
                        InkWell(
                          key: const Key('send_select_all_toggle'),
                          borderRadius: BorderRadius.circular(20),
                          onTap: _toggleSelectAll,
                          child: Container(
                            height: 30,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFECF2FC),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFFD6E4FA)),
                            ),
                            child: Text(
                              allSelected ? 'Clear all' : 'Select all',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: colorTextPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isSearchVisible)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: SizedBox(
                        height: 40,
                        child: TextField(
                          controller: _searchController,
                          autofocus: true,
                          decoration: InputDecoration(
                            hintText: 'Filter files by name...',
                            hintStyle: const TextStyle(fontSize: 13, color: colorTextSecondary),
                            prefixIcon: const Icon(Icons.search_rounded, size: 18, color: colorPrimary),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear_rounded, size: 16),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            filled: true,
                            fillColor: const Color(0xFFF1F5F9),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: colorBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: colorBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: colorPrimary, width: 1.5),
                            ),
                          ),
                          onChanged: (val) {
                            setState(() => _searchQuery = val.trim());
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // SHAREit Sliding Category Tab Bar
            Container(
              color: colorSurface,
              height: 46,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    _buildShareItTab(id: 'apps', keyName: 'send_cat_apps', label: 'Apps', icon: Icons.apps_rounded),
                    _buildShareItTab(id: 'photos', keyName: 'send_cat_photos', label: 'Photos', icon: Icons.photo_library_rounded),
                    _buildShareItTab(id: 'videos', keyName: 'send_cat_videos', label: 'Videos', icon: Icons.videocam_rounded),
                    _buildShareItTab(id: 'audio', keyName: 'send_cat_audio', label: 'Audio', icon: Icons.music_note_rounded),
                    _buildShareItTab(id: 'documents', keyName: 'send_cat_documents', label: 'Documents', icon: Icons.description_rounded),
                    _buildShareItTab(id: 'files', keyName: 'send_cat_files', label: 'Files', icon: Icons.folder_rounded),
                  ],
                ),
              ),
            ),
          const Divider(height: 1, thickness: 1, color: colorBorder),

          // Storage permission prompt banner on Android when All Files Access is missing
          if (PlatformCapabilities.isAndroid && !_hasAllFilesAccess)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.folder_off_rounded, size: 18, color: Color(0xFFD97706)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Allow storage access to see your photos, videos & files',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF92400E)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () async {
                      await AndroidNodeBridge.instance.requestAllFilesAccess();
                      await Future.delayed(const Duration(seconds: 1));
                      if (mounted) _loadItems();
                    },
                    child: const Text('Allow', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),

          // Security Status & Items Counter (Photo EXIF note only on Photos tab)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            color: colorBackground,
            child: Row(
              children: [
                if (_selectedCategoryTab == 'photos') ...[
                  const Icon(Icons.verified_user_rounded, size: 14, color: Color(0xFF197A55)),
                  const SizedBox(width: 5),
                  const Flexible(
                    child: Text(
                      'EXIF clean',
                      key: Key('send_select_privacy_shield_label'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF197A55),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                InkWell(
                  key: const Key('send_select_privacy_shield_button'),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Privacy Guard Active: EXIF GPS & metadata automatically cleaned on send.'),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  child: const Text(
                    'Privacy',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: colorPrimary),
                  ),
                ),
                const Spacer(),
                InkWell(
                  key: const Key('send_select_sort_button'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: _cycleSortMode,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECF2FC),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.sort_rounded, size: 13, color: Color(0xFF2B66BD)),
                        const SizedBox(width: 4),
                        Text(
                          _sortLabel,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF18478F),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${visibleItems.length} ${visibleItems.length == 1 ? 'item' : 'items'}',
                  key: const Key('send_select_items_count'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'monospace',
                    color: colorTextSecondary,
                  ),
                ),
              ],
            ),
          ),

          // Smart Selection Presets
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              children: [
                ('all', 'All', Icons.select_all_rounded),
                ('recent24h', 'Recent', Icons.schedule_rounded),
                ('largeVideos', 'Large', Icons.hd_rounded),
                ('screenshots', 'Shots', Icons.screenshot_rounded),
              ].map((entry) {
                final id = entry.$1;
                final label = entry.$2;
                final icon = entry.$3;
                final selected = _activePreset == id;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    key: Key('preset_$id'),
                    avatar: Icon(
                      icon,
                      size: 14,
                      color: selected ? colorPrimary : colorTextSecondary,
                    ),
                    label: Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: selected ? colorPrimary : colorTextSecondary,
                      ),
                    ),
                    selected: selected,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _activePreset = id;
                        if (id == 'largeVideos') {
                          _selectedCategoryTab = 'videos';
                        } else if (id == 'screenshots') {
                          _selectedCategoryTab = 'photos';
                        }
                      });
                    },
                    visualDensity: VisualDensity.compact,
                    selectedColor: const Color(0xFFEFF6FF),
                    backgroundColor: Colors.white,
                    side: BorderSide(
                      color: selected ? const Color(0xFFBFDBFE) : colorBorder,
                    ),
                    showCheckmark: false,
                  ),
                );
              }).toList(),
            ),
          ),

          // Main Category Content View
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: colorPrimary))
                : visibleItems.isEmpty
                    ? _buildEmptyState()
                    : _buildCategoryView(visibleItems),
          ),
        ],
      ),
    ),

    // Sticky Bottom Selection Action Dock
    bottomSheet: Container(
        decoration: const BoxDecoration(
          color: colorSurface,
          border: Border(
            top: BorderSide(color: colorBorder, width: 1.0),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        child: SafeArea(
          top: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Summary details
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_selectedPaths.length} selected',
                    key: const Key('send_select_summary_count'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colorTextPrimary,
                    ),
                  ),
                  Text(
                    '${_totalSelectedMb.toStringAsFixed(1)} MB total',
                    key: const Key('send_select_summary_size'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      fontFamily: 'monospace',
                      color: colorTextSecondary,
                    ),
                  ),
                ],
              ),
              // "Choose peer" Pill Button
              Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const Key('send_select_choose_peer_button'),
                  borderRadius: BorderRadius.circular(24),
                  onTap: _proceedToPeerRadar,
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [colorPrimary, colorPrimaryDark],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: colorPrimary.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Choose peer',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShareItTab({
    required String id,
    required String keyName,
    required String label,
    required IconData icon,
  }) {
    final isSelected = _selectedCategoryTab == id;

    return InkWell(
      key: Key(keyName),
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedCategoryTab = id);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: isSelected ? colorPrimary : colorTextSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected ? colorPrimary : colorTextSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              height: 3,
              width: 24,
              decoration: BoxDecoration(
                color: isSelected ? colorPrimary : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    IconData icon;
    String label;
    switch (_selectedCategoryTab) {
      case 'apps':
        icon = Icons.apps_rounded;
        label = 'No apps found';
        break;
      case 'photos':
        icon = Icons.photo_library_rounded;
        label = 'No photos found';
        break;
      case 'videos':
        icon = Icons.videocam_rounded;
        label = 'No videos found';
        break;
      case 'audio':
        icon = Icons.music_note_rounded;
        label = 'No audio tracks found';
        break;
      case 'documents':
        icon = Icons.description_rounded;
        label = 'No documents found';
        break;
      default:
        icon = Icons.folder_open_rounded;
        label = 'No files found';
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 32, color: colorPrimary),
            ),
            const SizedBox(height: 12),
            Text(
              label,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: colorTextPrimary,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickExternalFiles,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Pick from storage'),
              style: OutlinedButton.styleFrom(
                foregroundColor: colorPrimary,
                side: const BorderSide(color: colorPrimary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryView(List<SendSelectItem> items) {
    if (_isGridLayout && _selectedCategoryTab != 'photos' && _selectedCategoryTab != 'videos') {
      return _buildCurvedSquareGrid(items);
    }
    if (!_isGridLayout) {
      return _buildCurvedSquareRows(items);
    }
    if (_selectedCategoryTab == 'photos') {
      return _buildPhotosGrid(items);
    } else if (_selectedCategoryTab == 'videos') {
      return _buildVideosGrid(items);
    } else if (_selectedCategoryTab == 'apps') {
      return _buildAppsList(items);
    } else if (_selectedCategoryTab == 'audio') {
      return _buildAudioList(items);
    } else {
      return _buildDocumentsAndFilesList(items);
    }
  }

  IconData _iconForCategory(ReceivedFileCategory category) {
    switch (category) {
      case ReceivedFileCategory.photos:
        return Icons.photo_outlined;
      case ReceivedFileCategory.videos:
        return Icons.play_circle_fill_rounded;
      case ReceivedFileCategory.audio:
        return Icons.play_arrow_rounded;
      case ReceivedFileCategory.apps:
        return Icons.android_rounded;
      case ReceivedFileCategory.documents:
        return Icons.description_outlined;
      case ReceivedFileCategory.archives:
        return Icons.folder_zip_outlined;
      case ReceivedFileCategory.other:
        return Icons.insert_drive_file_outlined;
    }
  }

  bool _isPlayable(SendSelectItem item) =>
      item.category == ReceivedFileCategory.videos ||
      item.category == ReceivedFileCategory.audio;

  // Unified Curved-Square Grid (Column Arrangement)
  Widget _buildCurvedSquareGrid(List<SendSelectItem> items) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 88),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.96,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final isChecked = _selectedPaths.contains(item.path);
        final isPlayable = _isPlayable(item);

        return InkWell(
          key: Key('send_select_item_${item.name}'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => _toggleItemSelection(item),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isChecked ? const Color(0xFFECF2FC) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isChecked ? const Color(0xFF2B66BD) : const Color(0xFFE5EAF1),
                width: isChecked ? 1.5 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: isPlayable ? () => _openMediaPlayer(item) : null,
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: item.category == ReceivedFileCategory.apps
                              ? const Color(0xFFE9F7F1)
                              : const Color(0xFFECF2FC),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          _iconForCategory(item.category),
                          size: 26,
                          color: item.category == ReceivedFileCategory.apps
                              ? const Color(0xFF197A55)
                              : const Color(0xFF2B66BD),
                        ),
                      ),
                    ),
                    InkWell(
                      key: Key('send_select_check_${item.name}'),
                      onTap: () => _toggleItemSelection(item),
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: isChecked ? const Color(0xFF2B66BD) : Colors.transparent,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isChecked ? const Color(0xFF2B66BD) : const Color(0xFF94A3B8),
                            width: 1.5,
                          ),
                        ),
                        child: isChecked
                            ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                            : null,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF202B3C),
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.sizeAndDate,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF55647A),
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Unified Curved-Square Row List (Row Arrangement)
  Widget _buildCurvedSquareRows(List<SendSelectItem> items) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 88),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = items[index];
        final isChecked = _selectedPaths.contains(item.path);
        final isPlayable = _isPlayable(item);

        return InkWell(
          key: Key('send_select_item_${item.name}'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => _toggleItemSelection(item),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isChecked ? const Color(0xFFECF2FC) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isChecked ? const Color(0xFF2B66BD) : const Color(0xFFE5EAF1),
                width: isChecked ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: isPlayable ? () => _openMediaPlayer(item) : null,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: item.category == ReceivedFileCategory.apps
                          ? const Color(0xFFE9F7F1)
                          : const Color(0xFFECF2FC),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _iconForCategory(item.category),
                      size: 24,
                      color: item.category == ReceivedFileCategory.apps
                          ? const Color(0xFF197A55)
                          : const Color(0xFF2B66BD),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF202B3C),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.sizeAndDate,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF55647A),
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  key: Key('send_select_check_${item.name}'),
                  onTap: () => _toggleItemSelection(item),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isChecked ? const Color(0xFF2B66BD) : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isChecked ? const Color(0xFF2B66BD) : const Color(0xFF94A3B8),
                        width: 1.5,
                      ),
                    ),
                    child: isChecked
                        ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                        : null,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // 1. Photos View: SHAREit 4-Column Photo Thumbnail Grid
  Widget _buildPhotosGrid(List<SendSelectItem> items) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 92),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 0.90,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final isChecked = _selectedPaths.contains(item.path);
        final file = File(item.path);
        final canRenderFile = !item.isSample && item.path.isNotEmpty;

        return InkWell(
          key: Key('send_select_item_${item.name}'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => _toggleItemSelection(item),
          child: Container(
            decoration: BoxDecoration(
              color: colorSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isChecked ? const Color(0xFF2B66BD) : const Color(0xFFE5EAF1),
                width: isChecked ? 2.0 : 1.0,
              ),
            ),
            child: Stack(
              children: [
                // Real Photo Thumbnail + Caption
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: canRenderFile
                              ? Image.file(
                                  file,
                                  fit: BoxFit.cover,
                                  cacheWidth: 320,
                                  gaplessPlayback: true,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: const Color(0xFFF1F5F9),
                                    child: Center(
                                      child: Icon(
                                        Icons.image_rounded,
                                        size: 28,
                                        color: isChecked ? const Color(0xFF2B66BD) : const Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ),
                                )
                              : Container(
                                  color: const Color(0xFFF1F5F9),
                                  child: Center(
                                    child: Icon(
                                      Icons.image_rounded,
                                      size: 28,
                                      color: isChecked ? const Color(0xFF2B66BD) : const Color(0xFF94A3B8),
                                    ),
                                  ),
                                ),
                        ),
                        // Compact label bar
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          color: Colors.white,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: isChecked ? FontWeight.w700 : FontWeight.w500,
                                  color: const Color(0xFF202B3C),
                                ),
                              ),
                              Text(
                                item.formattedSize,
                                style: const TextStyle(fontSize: 8.5, color: Color(0xFF55647A)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Sleek SHAREit-style circular checkmark badge
                Positioned(
                  top: 6,
                  right: 6,
                  child: InkWell(
                    key: Key('send_select_check_${item.name}'),
                    onTap: () => _toggleItemSelection(item),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: isChecked ? const Color(0xFF2B66BD) : const Color(0x66000000),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white,
                          width: 1.6,
                        ),
                      ),
                      child: isChecked
                          ? const Icon(Icons.check_rounded, size: 13, color: Colors.white)
                          : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // 2. Videos View: SHAREit 3-Column Video Thumbnail Grid
  Widget _buildVideosGrid(List<SendSelectItem> items) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 84),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 0.9,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final isChecked = _selectedPaths.contains(item.path);

        return InkWell(
          key: Key('send_select_item_${item.name}'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => _toggleItemSelection(item),
          child: Container(
            decoration: BoxDecoration(
              color: colorSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isChecked ? colorPrimary : colorBorder,
                width: isChecked ? 2.0 : 1.0,
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _openMediaPlayer(item),
                            child: LayoutBuilder(
                              builder: (ctx, box) => Stack(
                                fit: StackFit.expand,
                                children: [
                                  PeerLinkFilePreviewThumbnail(
                                    file: ReceivedFileItem(
                                      path: item.path,
                                      name: item.name,
                                      sizeBytes: (item.sizeMb * 1024 * 1024).round(),
                                      lastModified: item.modifiedAt ?? DateTime.now(),
                                      category: ReceivedFileCategory.videos,
                                      extension: item.name.contains('.')
                                          ? item.name.split('.').last.toLowerCase()
                                          : 'mp4',
                                    ),
                                    size: box.maxWidth > box.maxHeight ? box.maxWidth : box.maxHeight,
                                    radius: 0,
                                  ),
                                  Container(color: Colors.black26),
                                  const Center(
                                    child: Icon(
                                      Icons.play_circle_fill_rounded,
                                      size: 36,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          color: Colors.white,
                          child: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: colorTextPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Top-right circular checkmark badge
                Positioned(
                  top: 5,
                  right: 5,
                  child: InkWell(
                    key: Key('send_select_check_${item.name}'),
                    onTap: () => _toggleItemSelection(item),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: isChecked ? colorPrimary : Colors.black.withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white,
                          width: 1.5,
                        ),
                      ),
                      child: isChecked
                          ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                          : null,
                    ),
                  ),
                ),
                // Bottom-right video size pill
                Positioned(
                  bottom: 22,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      item.formattedSize,
                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // 3. Apps View: High Density List
  Widget _buildAppsList(List<SendSelectItem> items) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 84),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final item = items[index];
        final isChecked = _selectedPaths.contains(item.path);

        return InkWell(
          key: Key('send_select_item_${item.name}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _toggleItemSelection(item),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isChecked ? const Color(0xFFEFF6FF) : colorSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isChecked ? colorPrimary : colorBorder,
                width: isChecked ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Center(
                    child: Icon(Icons.android_rounded, color: Color(0xFF059669), size: 24),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colorTextPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'v1.1.0 • ${item.formattedSize}',
                        style: const TextStyle(fontSize: 11.5, color: colorTextSecondary, fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  key: Key('send_select_check_${item.name}'),
                  onTap: () => _toggleItemSelection(item),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isChecked ? colorPrimary : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isChecked ? colorPrimary : const Color(0xFF94A3B8),
                        width: 1.5,
                      ),
                    ),
                    child: isChecked
                        ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                        : null,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // 4. Audio View: Track List
  Widget _buildAudioList(List<SendSelectItem> items) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 84),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final item = items[index];
        final isChecked = _selectedPaths.contains(item.path);

        return InkWell(
          key: Key('send_select_item_${item.name}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _toggleItemSelection(item),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isChecked ? const Color(0xFFEFF6FF) : colorSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isChecked ? colorPrimary : colorBorder,
                width: isChecked ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _openMediaPlayer(item),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFECF2FC),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Center(
                      child: Icon(Icons.play_arrow_rounded, color: Color(0xFF2B66BD), size: 24),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colorTextPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.formattedSize} · Audio',
                        style: const TextStyle(fontSize: 11.5, color: colorTextSecondary, fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  key: Key('send_select_check_${item.name}'),
                  onTap: () => _toggleItemSelection(item),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isChecked ? colorPrimary : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isChecked ? colorPrimary : const Color(0xFF94A3B8),
                        width: 1.5,
                      ),
                    ),
                    child: isChecked
                        ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                        : null,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // 5. Documents & Files View
  Widget _buildDocumentsAndFilesList(List<SendSelectItem> items) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 84),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final item = items[index];
        final isChecked = _selectedPaths.contains(item.path);

        // Extension color
        final nameLower = item.name.toLowerCase();
        Color badgeColor;
        IconData badgeIcon;
        if (nameLower.endsWith('.pdf')) {
          badgeColor = const Color(0xFFDC2626);
          badgeIcon = Icons.picture_as_pdf_rounded;
        } else if (nameLower.endsWith('.doc') || nameLower.endsWith('.docx')) {
          badgeColor = const Color(0xFF2563EB);
          badgeIcon = Icons.description_rounded;
        } else if (nameLower.endsWith('.xls') || nameLower.endsWith('.xlsx')) {
          badgeColor = const Color(0xFF16A34A);
          badgeIcon = Icons.table_chart_rounded;
        } else if (nameLower.endsWith('.zip') || nameLower.endsWith('.rar') || nameLower.endsWith('.7z')) {
          badgeColor = const Color(0xFFD97706);
          badgeIcon = Icons.folder_zip_rounded;
        } else {
          badgeColor = const Color(0xFF64748B);
          badgeIcon = Icons.insert_drive_file_rounded;
        }

        return InkWell(
          key: Key('send_select_item_${item.name}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _toggleItemSelection(item),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isChecked ? const Color(0xFFEFF6FF) : colorSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isChecked ? colorPrimary : colorBorder,
                width: isChecked ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Icon(badgeIcon, color: badgeColor, size: 24),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colorTextPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.formattedSize} · ${item.origin}',
                        style: const TextStyle(fontSize: 11.5, color: colorTextSecondary, fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  key: Key('send_select_check_${item.name}'),
                  onTap: () => _toggleItemSelection(item),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isChecked ? colorPrimary : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isChecked ? colorPrimary : const Color(0xFF94A3B8),
                        width: 1.5,
                      ),
                    ),
                    child: isChecked
                        ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                        : null,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
