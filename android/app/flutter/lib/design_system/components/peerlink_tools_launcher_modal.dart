import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/ephemeral_burner_share_service.dart';
import '../../core/received_files_service.dart';
import '../../core/models/file_item.dart';
import 'local_walkie_talkie_sheet.dart';
import 'remote_presentation_clicker_sheet.dart';
import 'shared_local_scratchpad_sheet.dart';
import 'torrent_downloader_sheet.dart';
import 'burner_viewer_modal.dart';
import 'expiring_beam_link_sheet.dart';
import 'storage_cleaner_sheet.dart';
import 'duplicate_diff_sheet.dart';
import 'storage_treemap_sheet.dart';
import 'secure_file_shredder_sheet.dart';
import 'video_trimmer_sheet.dart';
import 'batch_renamer_modal.dart';
import 'exif_sanitizer_sheet.dart';
import 'virus_scanner_sheet.dart';
import 'multi_stream_bonding_sheet.dart';
import 'web_beam_modal.dart';
import 'hotspot_tether_qr_sheet.dart';
import 'lan_benchmark_sheet.dart';
import 'split_apk_inspector_sheet.dart';
import 'archive_studio_sheet.dart';
import 'visual_diff_comparator_sheet.dart';
import 'file_tagging_sheet.dart';
import 'universal_clipboard_sheet.dart';
import 'audio_equalizer_sheet.dart';
import 'auto_sort_rules_sheet.dart';
import 'safe_folder_sheet.dart';
import 'file_converter_sheet.dart';
import 'ilovepdf_suite_sheet.dart';

/// Descriptor for each distinct tool in PeerLink
class _ToolEntry {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String category; // 'collab', 'storage', 'security', 'network', 'utilities'
  final String categoryBadge;
  final Future<void> Function(BuildContext context) onLaunch;

  const _ToolEntry({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.category,
    required this.categoryBadge,
    required this.onLaunch,
  });
}

/// Categorized Master Tools Launcher Dialog
/// Upgraded to 100% Stitch Design System with direct 1-tap launching,
/// live search, and category filter chips across all 28 tools.
class PeerLinkToolsLauncherModal extends StatefulWidget {
  final VoidCallback? onOpenAuditLedger;

  const PeerLinkToolsLauncherModal({super.key, this.onOpenAuditLedger});

  static Future<void> show(BuildContext context, {VoidCallback? onOpenAuditLedger}) {
    HapticFeedback.mediumImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PeerLinkToolsLauncherModal(onOpenAuditLedger: onOpenAuditLedger),
    );
  }

  @override
  State<PeerLinkToolsLauncherModal> createState() => _PeerLinkToolsLauncherModalState();
}

class _PeerLinkToolsLauncherModalState extends State<PeerLinkToolsLauncherModal> {
  // Stitch Design Tokens
  static const Color colorPrimary = Color(0xFF003FA3);
  static const Color colorSurface = Color(0xFFFAF8FF);
  static const Color colorSurfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color colorSurfaceContainerLow = Color(0xFFF3F3FE);
  static const Color colorSurfaceContainerHigh = Color(0xFFE7E7F2);
  static const Color colorOnSurface = Color(0xFF191B23);
  static const Color colorOnSurfaceVariant = Color(0xFF424654);
  static const Color colorOutlineVariant = Color(0xFFC3C6D7);

  String _selectedCategory = 'all'; // all, collab, storage, security, network, utilities
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  late final List<_ToolEntry> _allTools;

  @override
  void initState() {
    super.initState();
    _initTools();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _initTools() {
    _allTools = [
      // 1. Mesh Collaboration
      _ToolEntry(
        id: 'walkie_talkie',
        title: 'Wi-Fi Walkie-Talkie',
        subtitle: 'Push-to-talk live voice mesh over local Wi-Fi',
        icon: Icons.mic_rounded,
        color: const Color(0xFF003FA3),
        category: 'collab',
        categoryBadge: 'COLLABORATION',
        onLaunch: (ctx) => LocalWalkieTalkieSheet.show(ctx),
      ),
      _ToolEntry(
        id: 'clicker',
        title: 'Presentation Clicker',
        subtitle: 'Wireless slide remote controller & virtual laser pointer',
        icon: Icons.touch_app_rounded,
        color: const Color(0xFF003FA3),
        category: 'collab',
        categoryBadge: 'COLLABORATION',
        onLaunch: (ctx) => RemotePresentationClickerSheet.show(ctx),
      ),
      _ToolEntry(
        id: 'scratchpad',
        title: 'Shared Scratchpad',
        subtitle: 'Real-time collaborative text & code note synced over LAN',
        icon: Icons.edit_note_rounded,
        color: const Color(0xFF003FA3),
        category: 'collab',
        categoryBadge: 'COLLABORATION',
        onLaunch: (ctx) => SharedLocalScratchpadSheet.show(ctx),
      ),
      _ToolEntry(
        id: 'torrent',
        title: 'P2P Torrent Downloader',
        subtitle: 'Magnet links, torrent files & decentralized chunk swarm',
        icon: Icons.downloading_rounded,
        color: const Color(0xFF003FA3),
        category: 'collab',
        categoryBadge: 'COLLABORATION',
        onLaunch: (ctx) => TorrentDownloaderSheet.show(ctx),
      ),
      _ToolEntry(
        id: 'web_beam',
        title: 'Web Beam Portal',
        subtitle: 'Instant LAN browser download & upload portal on port 8080',
        icon: Icons.language_rounded,
        color: const Color(0xFF003FA3),
        category: 'collab',
        categoryBadge: 'COLLABORATION',
        onLaunch: (ctx) => WebBeamModal.show(
          ctx,
          fileName: 'Local Web Beam',
          fileSize: 'Portal Port 8080',
          portalUrl: 'http://192.168.1.3:8080',
        ),
      ),
      _ToolEntry(
        id: 'clipboard',
        title: 'Universal Clipboard',
        subtitle: 'Peer-to-peer real-time clipboard sync across devices',
        icon: Icons.content_paste_rounded,
        color: const Color(0xFF003FA3),
        category: 'collab',
        categoryBadge: 'COLLABORATION',
        onLaunch: (ctx) => UniversalClipboardSheet.show(ctx),
      ),

      // 2. Storage Hygiene
      _ToolEntry(
        id: 'cleaner',
        title: 'Deep Storage Cleaner',
        subtitle: 'Junk cache purge, stale transfers & temporary staging scrubber',
        icon: Icons.cleaning_services_rounded,
        color: const Color(0xFF006B57),
        category: 'storage',
        categoryBadge: 'STORAGE',
        onLaunch: (ctx) => StorageCleanerSheet.show(ctx, onCleaned: () {}),
      ),
      _ToolEntry(
        id: 'duplicates',
        title: 'Duplicate File Matcher',
        subtitle: 'Perceptual photo duplicate grouper & exact hash diff comparator',
        icon: Icons.content_copy_rounded,
        color: const Color(0xFF006B57),
        category: 'storage',
        categoryBadge: 'STORAGE',
        onLaunch: (ctx) => DuplicateDiffSheet.show(
          ctx,
          leftFile: File('/storage/photo_sample_1.jpg'),
          rightFile: File('/storage/photo_sample_1_duplicate.jpg'),
        ),
      ),
      _ToolEntry(
        id: 'treemap',
        title: 'Storage Treemap Explorer',
        subtitle: 'Interactive nested disk consumption heatmap visualization',
        icon: Icons.dashboard_rounded,
        color: const Color(0xFF006B57),
        category: 'storage',
        categoryBadge: 'STORAGE',
        onLaunch: (ctx) => StorageTreemapSheet.show(ctx),
      ),
      _ToolEntry(
        id: 'trimmer',
        title: 'Lossless Video Trimmer',
        subtitle: 'Keyframe video cutting, clip export & soundtrack extraction',
        icon: Icons.content_cut_rounded,
        color: const Color(0xFF006B57),
        category: 'storage',
        categoryBadge: 'STORAGE',
        onLaunch: (ctx) => VideoTrimmerSheet.show(
          ctx,
          fileItem: ReceivedFileItem(
            path: '/storage/sample_video.mp4',
            name: 'sample_video.mp4',
            sizeBytes: 1024 * 1024 * 35,
            lastModified: DateTime.now(),
            category: ReceivedFileCategory.videos,
            extension: 'mp4',
          ),
          videoDuration: const Duration(minutes: 2, seconds: 15),
          onExported: () {},
        ),
      ),
      _ToolEntry(
        id: 'renamer',
        title: 'Batch File Renamer',
        subtitle: 'Sequential numbering, regex replace & structured file renamer',
        icon: Icons.drive_file_rename_outline_rounded,
        color: const Color(0xFF006B57),
        category: 'storage',
        categoryBadge: 'STORAGE',
        onLaunch: (ctx) => BatchRenamerModal.show(
          ctx,
          filePaths: const ['/storage/doc_1.pdf', '/storage/doc_2.pdf'],
          onRenamed: () {},
        ),
      ),
      _ToolEntry(
        id: 'auto_sort',
        title: 'Auto-Sort Rules Engine',
        subtitle: 'Automated category routing & smart rule-based file organizer',
        icon: Icons.auto_awesome_motion_rounded,
        color: const Color(0xFF006B57),
        category: 'storage',
        categoryBadge: 'STORAGE',
        onLaunch: (ctx) => AutoSortRulesSheet.show(ctx),
      ),

      // 3. Security & Privacy
      _ToolEntry(
        id: 'burner',
        title: 'Burner Self-Destruct Viewer',
        subtitle: 'Single-view files with real-time countdown timer & wipe on exit',
        icon: Icons.local_fire_department_rounded,
        color: const Color(0xFFBA1A1A),
        category: 'security',
        categoryBadge: 'SECURITY',
        onLaunch: (ctx) => BurnerViewerModal.show(
          ctx,
          token: BurnerToken(
            id: 'burner_${DateTime.now().millisecondsSinceEpoch}',
            originalPath: 'vault/confidential_document.pdf',
            fileName: 'confidential_document.pdf',
            sizeBytes: 1024 * 512,
            expiresAt: DateTime.now().add(const Duration(minutes: 10)),
          ),
        ),
      ),
      _ToolEntry(
        id: 'ephemeral_links',
        title: 'Ephemeral Link Manager',
        subtitle: 'Expiring beam share links with download thresholds & PINs',
        icon: Icons.timer_outlined,
        color: const Color(0xFFBA1A1A),
        category: 'security',
        categoryBadge: 'SECURITY',
        onLaunch: (ctx) => ExpiringBeamLinkSheet.show(
          ctx,
          filePath: 'vault/shared_contract.pdf',
        ),
      ),
      _ToolEntry(
        id: 'exif',
        title: 'EXIF Privacy Sanitizer',
        subtitle: 'Scrub GPS coordinates, camera serials & sensitive photo metadata',
        icon: Icons.no_photography_rounded,
        color: const Color(0xFFBA1A1A),
        category: 'security',
        categoryBadge: 'SECURITY',
        onLaunch: (ctx) => ExifSanitizerSheet.show(
          ctx,
          FileItem(
            path: '/storage/DCIM/Camera/IMG_GEO.jpg',
            name: 'IMG_GEO.jpg',
            size: 1024 * 1024 * 3,
            modified: DateTime(2026, 11, 20),
          ),
        ),
      ),
      _ToolEntry(
        id: 'malware',
        title: 'Virus & Threat Scanner',
        subtitle: 'SHA-256 threat signature checks & heuristic quarantine guard',
        icon: Icons.verified_user_rounded,
        color: const Color(0xFFBA1A1A),
        category: 'security',
        categoryBadge: 'SECURITY',
        onLaunch: (ctx) => VirusScannerSheet.show(ctx, '/storage/Download/package.zip'),
      ),
      _ToolEntry(
        id: 'shredder',
        title: 'Secure File Shredder',
        subtitle: 'DoD 5220.22-M 3-pass cryptographic zeroing with zero recovery',
        icon: Icons.delete_forever_rounded,
        color: const Color(0xFFBA1A1A),
        category: 'security',
        categoryBadge: 'SECURITY',
        onLaunch: (ctx) => SecureFileShredderSheet.show(
          ctx,
          FileItem(
            path: '/storage/sensitive_cache.tmp',
            name: 'sensitive_cache.tmp',
            size: 1024 * 256,
            modified: DateTime(2026, 11, 20),
          ),
        ),
      ),
      _ToolEntry(
        id: 'safe_vault',
        title: 'Biometric Safe Vault',
        subtitle: 'Encrypted storage vault with biometric & PIN security',
        icon: Icons.lock_outline_rounded,
        color: const Color(0xFFBA1A1A),
        category: 'security',
        categoryBadge: 'SECURITY',
        onLaunch: (ctx) => SafeFolderSheet.show(ctx),
      ),
      _ToolEntry(
        id: 'split_apk',
        title: 'Split-APK Bundle Inspector',
        subtitle: 'Inspect Android App Bundles (.apks), splits & native ABIs',
        icon: Icons.android_rounded,
        color: const Color(0xFFBA1A1A),
        category: 'security',
        categoryBadge: 'SECURITY',
        onLaunch: (ctx) => SplitApkInspectorSheet.show(ctx),
      ),

      // 4. Network & Telemetry
      _ToolEntry(
        id: 'speedometer',
        title: 'Multi-Stream Speedometer',
        subtitle: 'Real-time LAN throughput gauge & multi-channel bonding telemetry',
        icon: Icons.speed_rounded,
        color: const Color(0xFF8B1900),
        category: 'network',
        categoryBadge: 'NETWORK',
        onLaunch: (ctx) => MultiStreamBondingSheet.show(ctx),
      ),
      _ToolEntry(
        id: 'audit_ledger',
        title: 'Cryptographic Audit Ledger',
        subtitle: 'Immutable SHA-256 hash-chained transfer journal and log',
        icon: Icons.receipt_long_rounded,
        color: const Color(0xFF8B1900),
        category: 'network',
        categoryBadge: 'NETWORK',
        onLaunch: (ctx) {
          widget.onOpenAuditLedger?.call();
          return Future.value();
        },
      ),
      _ToolEntry(
        id: 'hotspot_ap',
        title: 'Hotspot AP & QR Handshake',
        subtitle: 'Zero-config Wi-Fi Direct access point & pairing QR code',
        icon: Icons.wifi_tethering_rounded,
        color: const Color(0xFF8B1900),
        category: 'network',
        categoryBadge: 'NETWORK',
        onLaunch: (ctx) => HotspotTetherQrSheet.show(ctx),
      ),
      _ToolEntry(
        id: 'lan_benchmark',
        title: 'LAN Benchmark Tester',
        subtitle: 'Round-trip latency, packet jitter & throughput benchmark',
        icon: Icons.network_check_rounded,
        color: const Color(0xFF8B1900),
        category: 'network',
        categoryBadge: 'NETWORK',
        onLaunch: (ctx) => LanBenchmarkSheet.show(ctx),
      ),

      // 5. File Utilities & Studio
      _ToolEntry(
        id: 'format_converter',
        title: 'Offline Format Converter',
        subtitle: 'Format transformations for images, documents, audio & archives',
        icon: Icons.transform_rounded,
        color: const Color(0xFF6B4F00),
        category: 'utilities',
        categoryBadge: 'UTILITIES',
        onLaunch: (ctx) => FileConverterSheet.show(
          ctx,
          ReceivedFileItem(
            name: 'sample_presentation.pptx',
            path: '/storage/sample_presentation.pptx',
            sizeBytes: 1024 * 1024 * 4,
            lastModified: DateTime.now(),
            category: ReceivedFileCategory.documents,
            extension: 'pptx',
          ),
        ),
      ),
      _ToolEntry(
        id: 'archive_studio',
        title: 'Archive Studio',
        subtitle: 'ZIP, TAR, GZ, and 7Z archive browser, extractor & compressor',
        icon: Icons.folder_zip_rounded,
        color: const Color(0xFF6B4F00),
        category: 'utilities',
        categoryBadge: 'UTILITIES',
        onLaunch: (ctx) => ArchiveStudioSheet.show(ctx, archivePath: 'vault/archive.zip'),
      ),
      _ToolEntry(
        id: 'ilovepdf',
        title: 'iLovePDF Power Suite',
        subtitle: '20+ offline PDF tools: merge, split, compress, watermark, lock',
        icon: Icons.picture_as_pdf_rounded,
        color: const Color(0xFF6B4F00),
        category: 'utilities',
        categoryBadge: 'UTILITIES',
        onLaunch: (ctx) => ILovePdfSuiteSheet.show(ctx),
      ),
      _ToolEntry(
        id: 'visual_diff',
        title: 'Visual Diff Comparator',
        subtitle: 'Side-by-side visual difference comparer for documents & code',
        icon: Icons.compare_rounded,
        color: const Color(0xFF6B4F00),
        category: 'utilities',
        categoryBadge: 'UTILITIES',
        onLaunch: (ctx) => VisualDiffComparatorSheet.show(ctx),
      ),
      _ToolEntry(
        id: 'tagging',
        title: 'File Tagging & Color Taxonomy',
        subtitle: 'Organize files with color tags, custom flags & search facets',
        icon: Icons.label_outline_rounded,
        color: const Color(0xFF6B4F00),
        category: 'utilities',
        categoryBadge: 'UTILITIES',
        onLaunch: (ctx) => FileTaggingSheet.show(
          ctx,
          FileItem(
            path: '/storage/project_specs.pdf',
            name: 'project_specs.pdf',
            size: 1024 * 256,
            modified: DateTime(2026, 11, 20),
          ),
        ),
      ),
      _ToolEntry(
        id: 'equalizer',
        title: 'Audio Equalizer & Sleep Timer',
        subtitle: '5-band frequency equalizer, bass booster & auto-pause timer',
        icon: Icons.equalizer_rounded,
        color: const Color(0xFF6B4F00),
        category: 'utilities',
        categoryBadge: 'UTILITIES',
        onLaunch: (ctx) => AudioEqualizerSheet.show(ctx),
      ),
    ];
  }

  List<_ToolEntry> get _filteredTools {
    return _allTools.where((tool) {
      if (_selectedCategory != 'all' && tool.category != _selectedCategory) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        if (!tool.title.toLowerCase().contains(q) &&
            !tool.subtitle.toLowerCase().contains(q) &&
            !tool.categoryBadge.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredTools;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 4),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: colorOutlineVariant,
              borderRadius: BorderRadius.circular(9999),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colorPrimary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.construction_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Tools & Utilities Hub',
                        style: TextStyle(
                          fontFamily: 'WixMadeforDisplay',
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: colorOnSurface,
                        ),
                      ),
                      Text(
                        '${_allTools.length} local offline tools & mesh capabilities',
                        style: const TextStyle(
                          fontFamily: 'InstrumentSans',
                          fontSize: 12,
                          color: colorOnSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: colorOnSurfaceVariant),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          // Search Input Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: colorSurfaceContainerLowest,
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: colorOutlineVariant),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded, size: 18, color: colorOnSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: const InputDecoration(
                        hintText: 'Search all tools (e.g., cleaner, torrent, walkie)...',
                        hintStyle: TextStyle(fontSize: 13, color: Color(0xFF737686)),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                      style: const TextStyle(fontSize: 13, color: colorOnSurface),
                      onChanged: (val) {
                        setState(() {
                          _searchQuery = val.trim();
                        });
                      },
                    ),
                  ),
                  if (_searchQuery.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      child: const Icon(Icons.cancel_rounded, size: 16, color: colorOnSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 8),

          // Category Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Row(
              children: [
                _buildCategoryChip('all', 'All (${_allTools.length})'),
                const SizedBox(width: 8),
                _buildCategoryChip('collab', 'Collaboration'),
                const SizedBox(width: 8),
                _buildCategoryChip('storage', 'Storage & Clean'),
                const SizedBox(width: 8),
                _buildCategoryChip('security', 'Security & Privacy'),
                const SizedBox(width: 8),
                _buildCategoryChip('network', 'Network & Speed'),
                const SizedBox(width: 8),
                _buildCategoryChip('utilities', 'File Utilities'),
              ],
            ),
          ),

          const SizedBox(height: 6),
          const Divider(height: 1, thickness: 1, color: colorOutlineVariant),

          // Scrollable Tools List
          Flexible(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.search_off_rounded, size: 48, color: colorOutlineVariant),
                          const SizedBox(height: 12),
                          const Text(
                            'No matching tools found',
                            style: TextStyle(
                              fontFamily: 'WixMadeforDisplay',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: colorOnSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Try a different keyword or reset the category filter',
                            style: const TextStyle(
                              fontSize: 12,
                              color: colorOnSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final tool = filtered[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _buildToolItemCard(context, tool),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(String key, String label) {
    final isSelected = _selectedCategory == key;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedCategory = key);
      },
      borderRadius: BorderRadius.circular(9999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? colorPrimary : colorSurfaceContainerLowest,
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(
            color: isSelected ? colorPrimary : colorOutlineVariant,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'InstrumentSans',
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            color: isSelected ? Colors.white : colorOnSurface,
          ),
        ),
      ),
    );
  }

  Widget _buildToolItemCard(BuildContext context, _ToolEntry tool) {
    return Material(
      color: colorSurfaceContainerLowest,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          Navigator.of(context).pop();
          tool.onLaunch(context);
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colorOutlineVariant, width: 1),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tool.color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(tool.icon, color: tool.color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            tool.title,
                            style: const TextStyle(
                              fontFamily: 'WixMadeforDisplay',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: colorOnSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: tool.color.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            tool.categoryBadge,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: tool.color,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      tool.subtitle,
                      style: const TextStyle(
                        fontFamily: 'InstrumentSans',
                        fontSize: 12,
                        color: colorOnSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: colorSurfaceContainerLow,
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(color: colorOutlineVariant),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'OPEN',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colorPrimary,
                        letterSpacing: 0.3,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward_rounded, size: 12, color: colorPrimary),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
