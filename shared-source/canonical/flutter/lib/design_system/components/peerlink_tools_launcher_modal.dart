import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/ephemeral_burner_share_service.dart';
import '../../core/received_files_service.dart';
import '../../core/models/file_item.dart';
import '../../platform/windows_file_dialog.dart';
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
import 'bluetooth_share_modal.dart';
import 'bluetooth_chat_sheet.dart';
import 'bluetooth_calling_modal.dart';
import '../../core/bluetooth_service.dart';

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

/// Category metadata definition
class _ToolCategoryMeta {
  final String key;
  final String title;
  final IconData icon;
  final Color color;

  const _ToolCategoryMeta({
    required this.key,
    required this.title,
    required this.icon,
    required this.color,
  });
}

/// Expansive Stitch Design Tools Launcher Modal for PeerLink.
/// Displays all 28 distinct tools categorized into dedicated sections,
/// with instant search, category filtering, and direct file selection prompts.
class PeerLinkToolsLauncherModal extends StatefulWidget {
  final VoidCallback? onOpenAuditLedger;

  const PeerLinkToolsLauncherModal({
    super.key,
    this.onOpenAuditLedger,
  });

  static Future<void> show(BuildContext context, {VoidCallback? onOpenAuditLedger}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PeerLinkToolsLauncherModal(
        onOpenAuditLedger: onOpenAuditLedger,
      ),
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
  static const Color colorOnSurface = Color(0xFF191B23);
  static const Color colorOnSurfaceVariant = Color(0xFF424654);
  static const Color colorOutlineVariant = Color(0xFFC3C6D7);

  static const List<_ToolCategoryMeta> _categories = [
    _ToolCategoryMeta(key: 'collab', title: 'Collaboration', icon: Icons.hub_rounded, color: Color(0xFF003FA3)),
    _ToolCategoryMeta(key: 'storage', title: 'Storage & Clean', icon: Icons.cleaning_services_rounded, color: Color(0xFF006B57)),
    _ToolCategoryMeta(key: 'security', title: 'Security & Privacy', icon: Icons.security_rounded, color: Color(0xFFBA1A1A)),
    _ToolCategoryMeta(key: 'network', title: 'Network & Speed', icon: Icons.wifi_tethering_rounded, color: Color(0xFF8B1900)),
    _ToolCategoryMeta(key: 'utilities', title: 'File Utilities', icon: Icons.handyman_rounded, color: Color(0xFF6B4F00)),
  ];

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

  /// Reusable file selection prompt for tools that require user files.
  /// Queries real files from Vault and device storage with zero hardcoded sample data.
  Future<void> _selectAndLaunchTool(
    BuildContext context, {
    required String toolTitle,
    required String promptSubtitle,
    List<String>? extensions,
    bool allowMultiple = false,
    required void Function(List<FileItem> selectedFiles) onExecute,
  }) async {
    final recent = await ReceivedFilesService.instance.getReceivedFiles();
    final matchingFiles = recent.where((f) {
      if (extensions == null || extensions.isEmpty) return true;
      final ext = f.extension.toLowerCase();
      return extensions.contains(ext);
    }).toList();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetCtx).size.height * 0.75,
          ),
          decoration: const BoxDecoration(
            color: colorSurface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorOutlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colorPrimary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.file_open_rounded, color: colorPrimary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Select File for $toolTitle',
                          style: const TextStyle(
                            fontFamily: 'WixMadeforDisplay',
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: colorOnSurface,
                          ),
                        ),
                        Text(
                          promptSubtitle,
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
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(sheetCtx),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Browse Device Storage Button
              OutlinedButton.icon(
                onPressed: () async {
                  Navigator.pop(sheetCtx);
                  final pickedList = await WindowsFileDialog.pickFiles(
                    title: 'Select File for $toolTitle',
                  );
                  if (pickedList.isNotEmpty) {
                    final items = pickedList.map((p) {
                      final f = File(p);
                      final stat = f.statSync();
                      final name = p.split(Platform.isWindows ? '\\' : '/').last;
                      return FileItem(
                        path: p,
                        name: name,
                        size: stat.size,
                        modified: stat.modified,
                      );
                    }).toList();
                    onExecute(items);
                  }
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: colorPrimary,
                  side: const BorderSide(color: colorPrimary),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('Browse Device Storage...', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 12),
              const Text(
                'RECENT VAULT FILES',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: colorOnSurfaceVariant),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: matchingFiles.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20.0),
                          child: Text(
                            'No matching ${extensions != null ? "(${extensions.join(', ')})" : ""} files in Vault.\nTap "Browse Device Storage" above.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, color: colorOnSurfaceVariant),
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: matchingFiles.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (ctx, idx) {
                          final item = matchingFiles[idx];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: colorSurfaceContainerLow,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.insert_drive_file_rounded, size: 20, color: colorPrimary),
                            ),
                            title: Text(item.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600), maxLines: 1),
                            subtitle: Text('${(item.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB', style: const TextStyle(fontSize: 11)),
                            trailing: const Icon(Icons.arrow_forward_rounded, size: 16, color: colorPrimary),
                            onTap: () {
                              Navigator.pop(sheetCtx);
                              onExecute([
                                FileItem(
                                  path: item.path,
                                  name: item.name,
                                  size: item.sizeBytes,
                                  modified: item.lastModified,
                                )
                              ]);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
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
      _ToolEntry(
        id: 'bluetooth_share',
        title: 'Bluetooth File & Beam Share',
        subtitle: 'Offline Bluetooth/BLE zero-network file and text transmission',
        icon: Icons.bluetooth_rounded,
        color: const Color(0xFF0284C7),
        category: 'collab',
        categoryBadge: 'COLLABORATION',
        onLaunch: (ctx) => BluetoothShareModal.show(ctx),
      ),
      _ToolEntry(
        id: 'bluetooth_chat',
        title: 'Bluetooth Offline Text Chat',
        subtitle: 'Real-time peer-to-peer encrypted text messaging over BLE',
        icon: Icons.chat_bubble_outline_rounded,
        color: const Color(0xFF0284C7),
        category: 'collab',
        categoryBadge: 'COLLABORATION',
        onLaunch: (ctx) async {
          final devices = BluetoothService.instance.discoveredDevices;
          final target = devices.isNotEmpty ? devices.first : null;
          await BluetoothChatSheet.show(
            ctx,
            peerId: target?.id ?? 'nearby_peer',
            peerName: target?.name ?? 'Nearby Peer',
          );
        },
      ),
      _ToolEntry(
        id: 'bluetooth_calling',
        title: 'Bluetooth P2P Voice Intercom',
        subtitle: 'Direct peer-to-peer voice calling with zero internet router',
        icon: Icons.phone_in_talk_rounded,
        color: const Color(0xFF0284C7),
        category: 'collab',
        categoryBadge: 'COLLABORATION',
        onLaunch: (ctx) async {
          final devices = BluetoothService.instance.discoveredDevices;
          final target = devices.isNotEmpty ? devices.first : null;
          await BluetoothCallingModal.show(
            ctx,
            peerId: target?.id ?? 'nearby_peer',
            peerName: target?.name ?? 'Nearby Peer',
          );
        },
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
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'Duplicate Matcher',
          promptSubtitle: 'Select a photo or document to check for hash and perceptual duplicates',
          onExecute: (files) {
            if (files.isNotEmpty) {
              final f = File(files.first.path);
              DuplicateDiffSheet.show(ctx, leftFile: f, rightFile: f);
            }
          },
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
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'Video Trimmer',
          promptSubtitle: 'Select a video file to cut keyframes & extract audio',
          extensions: ['mp4', 'mkv', 'mov', 'webm', 'avi', '3gp'],
          onExecute: (files) {
            if (files.isNotEmpty) {
              final f = files.first;
              final ext = f.name.contains('.') ? f.name.split('.').last : 'mp4';
              VideoTrimmerSheet.show(
                ctx,
                fileItem: ReceivedFileItem(
                  path: f.path,
                  name: f.name,
                  sizeBytes: f.size,
                  lastModified: f.modified,
                  category: ReceivedFileCategory.videos,
                  extension: ext,
                ),
                videoDuration: const Duration(minutes: 1),
                onExported: () {},
              );
            }
          },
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
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'Batch Renamer',
          promptSubtitle: 'Select files to rename using pattern and regex rules',
          allowMultiple: true,
          onExecute: (files) {
            if (files.isNotEmpty) {
              BatchRenamerModal.show(
                ctx,
                filePaths: files.map((f) => f.path).toList(),
                onRenamed: () {},
              );
            }
          },
        ),
      ),
      _ToolEntry(
        id: 'auto_sort',
        title: 'Auto-Sort Rules Engine',
        subtitle: 'Automated file categorization rules & smart directory sorter',
        icon: Icons.rule_folder_rounded,
        color: const Color(0xFF006B57),
        category: 'storage',
        categoryBadge: 'STORAGE',
        onLaunch: (ctx) => AutoSortRulesSheet.show(ctx, onSorted: () {}),
      ),

      // 3. Security & Cryptography
      _ToolEntry(
        id: 'burner',
        title: 'Burner Self-Destruct Viewer',
        subtitle: 'Time-locked & read-once self-destructing file payload viewer',
        icon: Icons.local_fire_department_rounded,
        color: const Color(0xFFBA1A1A),
        category: 'security',
        categoryBadge: 'SECURITY',
        onLaunch: (ctx) => BurnerViewerModal.show(
          ctx,
          token: BurnerToken(
            id: 'burner-local',
            originalPath: '',
            fileName: 'confidential_payload.txt',
            sizeBytes: 1024 * 1024 * 2,
            expiresAt: DateTime.now().add(const Duration(minutes: 5)),
            maxViews: 1,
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
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'Ephemeral Links',
          promptSubtitle: 'Select a file to generate a self-destructing LAN beam link',
          onExecute: (files) {
            if (files.isNotEmpty) {
              ExpiringBeamLinkSheet.show(ctx, filePath: files.first.path);
            }
          },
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
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'EXIF Sanitizer',
          promptSubtitle: 'Select a photo to strip GPS coordinates, camera serials & metadata',
          extensions: ['jpg', 'jpeg', 'png', 'dng', 'heic'],
          onExecute: (files) {
            if (files.isNotEmpty) {
              ExifSanitizerSheet.show(ctx, files.first);
            }
          },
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
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'Virus Scanner',
          promptSubtitle: 'Select a file or APK to scan against SHA-256 signatures',
          onExecute: (files) {
            if (files.isNotEmpty) {
              VirusScannerSheet.show(ctx, files.first.path);
            }
          },
        ),
      ),
      _ToolEntry(
        id: 'shredder',
        title: 'Secure File Shredder',
        subtitle: 'DoD 5220.22-M 3-pass cryptographic zeroing with zero recovery',
        icon: Icons.delete_forever_rounded,
        color: const Color(0xFFBA1A1A),
        category: 'security',
        categoryBadge: 'SECURITY',
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'Secure Shredder',
          promptSubtitle: 'Select a file to securely zero-wipe with DoD 5220.22-M passes',
          onExecute: (files) {
            if (files.isNotEmpty) {
              SecureFileShredderSheet.show(ctx, files.first);
            }
          },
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
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'Format Converter',
          promptSubtitle: 'Select an image, document, video or audio file to convert',
          onExecute: (files) {
            if (files.isNotEmpty) {
              final f = files.first;
              final ext = f.name.contains('.') ? f.name.split('.').last : '';
              FileConverterSheet.show(
                ctx,
                ReceivedFileItem(
                  name: f.name,
                  path: f.path,
                  sizeBytes: f.size,
                  lastModified: f.modified,
                  category: ReceivedFilesService.instance.classifyExtension(ext),
                  extension: ext,
                ),
              );
            }
          },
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
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'Archive Studio',
          promptSubtitle: 'Select a ZIP, 7Z, TAR, or GZ archive to inspect & extract',
          extensions: ['zip', 'tar', 'gz', '7z', 'rar', 'bz2'],
          onExecute: (files) {
            if (files.isNotEmpty) {
              ArchiveStudioSheet.show(ctx, archivePath: files.first.path);
            }
          },
        ),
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
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'Visual Diff Comparator',
          promptSubtitle: 'Select a document, code or text file to compare',
          onExecute: (files) {
            if (files.isNotEmpty) {
              DuplicateDiffSheet.show(ctx, leftFile: File(files.first.path), rightFile: File(files.first.path));
            }
          },
        ),
      ),
      _ToolEntry(
        id: 'tagging',
        title: 'File Tagging & Color Taxonomy',
        subtitle: 'Organize files with color tags, custom flags & search facets',
        icon: Icons.label_outline_rounded,
        color: const Color(0xFF6B4F00),
        category: 'utilities',
        categoryBadge: 'UTILITIES',
        onLaunch: (ctx) => _selectAndLaunchTool(
          ctx,
          toolTitle: 'File Tagging',
          promptSubtitle: 'Select a file to organize with color tags and taxonomy',
          onExecute: (files) {
            if (files.isNotEmpty) {
              FileTaggingSheet.show(ctx, files.first);
            }
          },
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
                        '${_allTools.length} local offline tools • zero cloud exposure',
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
                  icon: const Icon(Icons.close_rounded, size: 22, color: colorOnSurfaceVariant),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          // Instant Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: colorSurfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colorOutlineVariant, width: 1),
              ),
              child: TextField(
                controller: _searchController,
                textAlignVertical: TextAlignVertical.center,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val.trim();
                  });
                },
                decoration: InputDecoration(
                  hintText: 'Search tools, commands, or categories...',
                  hintStyle: const TextStyle(
                    fontFamily: 'InstrumentSans',
                    fontSize: 13,
                    color: Color(0xFF737686),
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, color: colorPrimary, size: 20),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18, color: colorOnSurfaceVariant),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                style: const TextStyle(
                  fontFamily: 'InstrumentSans',
                  fontSize: 13,
                  color: colorOnSurface,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Category Chips Bar
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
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
          const SizedBox(height: 8),

          // Tools List Organized by Category Sections
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search_off_rounded, size: 48, color: colorOutlineVariant),
                          const SizedBox(height: 12),
                          const Text(
                            'No matching tools found',
                            style: TextStyle(
                              fontFamily: 'WixMadeforDisplay',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: colorOnSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Try a different keyword or reset the category filter',
                            style: TextStyle(
                              fontSize: 12,
                              color: colorOnSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    children: _buildCategorizedToolSections(context, filtered),
                  ),
          ),
        ],
      ),
    );
  }

  /// Builds grouped category sections with category headers and tool cards.
  /// Categorizes tools and displays names without category badges beside the titles.
  List<Widget> _buildCategorizedToolSections(BuildContext context, List<_ToolEntry> filtered) {
    final List<Widget> widgets = [];

    for (final cat in _categories) {
      final items = filtered.where((t) => t.category == cat.key).toList();
      if (items.isEmpty) continue;

      // Category Section Header (shown in All view to categorize tools)
      if (_selectedCategory == 'all') {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 8, left: 2),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 14,
                  decoration: BoxDecoration(
                    color: cat.color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${cat.title.toUpperCase()} (${items.length})',
                  style: const TextStyle(
                    fontFamily: 'WixMadeforDisplay',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: Color(0xFF424654),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      // Tool Cards in Category
      for (final tool in items) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildToolItemCard(context, tool),
          ),
        );
      }
    }

    return widgets;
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

  /// Individual Tool Card: displays clean title without category badge beside the name.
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
                    Text(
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
