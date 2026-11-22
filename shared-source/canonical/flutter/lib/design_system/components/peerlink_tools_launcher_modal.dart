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

/// Categorized Master Tools Launcher Dialog
/// Translates the Stitch design system `peerlink_tools_launcher_skeletons_fallback_states` into Flutter.
class PeerLinkToolsLauncherModal extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 768;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFFAF8FF),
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
              color: const Color(0xFFC3C6D7),
              borderRadius: BorderRadius.circular(9999),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFF003FA3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.construction_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Categorized Tools Launcher',
                    style: TextStyle(
                      fontFamily: 'WixMadeforDisplay',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF191B23),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF424654)),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          const Divider(height: 1, thickness: 1, color: Color(0xFFC3C6D7)),

          // Scrollable Content
          Flexible(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Group 1: Mesh Collaboration
                _buildGroupHeader('Mesh Collaboration', const Color(0xFF003FA3)),
                const SizedBox(height: 8),
                _buildToolCard(
                  context,
                  icon: Icons.mic_rounded,
                  iconColor: const Color(0xFF003FA3),
                  title: 'Wi-Fi Walkie-Talkie & Clicker',
                  subtitle: 'Push-to-talk voice mesh & wireless presentation remote',
                  onTap: () {
                    Navigator.of(context).pop();
                    _showWalkieOrClickerChoice(context);
                  },
                ),
                const SizedBox(height: 8),
                _buildToolCard(
                  context,
                  icon: Icons.edit_note_rounded,
                  iconColor: const Color(0xFF003FA3),
                  title: 'Shared Scratchpad & P2P Torrent',
                  subtitle: 'Real-time collaborative text editor & decentralized downloader',
                  onTap: () {
                    Navigator.of(context).pop();
                    _showScratchpadOrTorrentChoice(context);
                  },
                ),
                const SizedBox(height: 8),
                _buildToolCard(
                  context,
                  icon: Icons.local_fire_department_rounded,
                  iconColor: const Color(0xFFBA1A1A),
                  title: 'Burner Viewer & Ephemeral Link',
                  subtitle: 'Self-destructing countdown viewer & expiring link policies',
                  onTap: () {
                    Navigator.of(context).pop();
                    _showBurnerOrEphemeralChoice(context);
                  },
                ),

                const SizedBox(height: 24),

                // Group 2: Storage Hygiene
                _buildGroupHeader('Storage Hygiene', const Color(0xFF006B57)),
                const SizedBox(height: 8),
                _buildToolCard(
                  context,
                  icon: Icons.cleaning_services_rounded,
                  iconColor: const Color(0xFF006B57),
                  title: 'Deep Cleaner & Duplicate Finder',
                  subtitle: 'Junk cache purge & perceptual hash duplicate photo grouper',
                  onTap: () {
                    Navigator.of(context).pop();
                    _showCleanerOrDuplicateChoice(context);
                  },
                ),
                const SizedBox(height: 8),
                _buildToolCard(
                  context,
                  icon: Icons.dashboard_rounded,
                  iconColor: const Color(0xFF006B57),
                  title: 'Storage Treemap Explorer',
                  subtitle: 'Interactive nested block disk space consumption explorer',
                  onTap: () {
                    Navigator.of(context).pop();
                    StorageTreemapSheet.show(context);
                  },
                ),
                const SizedBox(height: 8),
                _buildToolCard(
                  context,
                  icon: Icons.drive_file_rename_outline_rounded,
                  iconColor: const Color(0xFF006B57),
                  title: 'Video Trimmer & Batch Renamer',
                  subtitle: 'Lossless video segment extraction & sequential pattern renamer',
                  onTap: () {
                    Navigator.of(context).pop();
                    _showTrimmerOrRenamerChoice(context);
                  },
                ),

                const SizedBox(height: 24),

                // Group 3: Security & Telemetry
                _buildGroupHeader('Security & Telemetry', const Color(0xFF8B1900)),
                const SizedBox(height: 8),
                _buildToolCard(
                  context,
                  icon: Icons.verified_user_rounded,
                  iconColor: const Color(0xFF8B1900),
                  title: 'EXIF Sanitizer & Malware Scan',
                  subtitle: 'Strip photo GPS coordinates & SHA-256 signature threat check',
                  onTap: () {
                    Navigator.of(context).pop();
                    _showExifOrMalwareChoice(context);
                  },
                ),
                const SizedBox(height: 8),
                _buildToolCard(
                  context,
                  icon: Icons.speed_rounded,
                  iconColor: const Color(0xFF8B1900),
                  title: 'Speedometer & Audit Ledger',
                  subtitle: 'Multi-stream bonding gauge & cryptographic transfer journal',
                  onTap: () {
                    Navigator.of(context).pop();
                    _showSpeedOrAuditChoice(context);
                  },
                ),
                const SizedBox(height: 8),
                _buildToolCard(
                  context,
                  icon: Icons.wifi_tethering_rounded,
                  iconColor: const Color(0xFF8B1900),
                  title: 'Web Beam & Hotspot AP',
                  subtitle: 'Local browser portal on port 8080 & offline Wi-Fi tethering',
                  onTap: () {
                    Navigator.of(context).pop();
                    _showWebBeamOrHotspotChoice(context);
                  },
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupHeader(String title, Color color) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontFamily: 'WixMadeforDisplay',
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildToolCard(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFC3C6D7), width: 1),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'InstrumentSans',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF191B23),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontFamily: 'InstrumentSans',
                        fontSize: 12,
                        color: Color(0xFF424654),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF737686)),
            ],
          ),
        ),
      ),
    );
  }

  void _showWalkieOrClickerChoice(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.mic_rounded, color: Color(0xFF003FA3)),
                title: const Text('Wi-Fi Walkie-Talkie (Push-to-Talk)'),
                subtitle: const Text('Direct half-duplex voice mesh across local network'),
                onTap: () {
                  Navigator.pop(ctx);
                  LocalWalkieTalkieSheet.show(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.touch_app_rounded, color: Color(0xFF003FA3)),
                title: const Text('Remote Presentation Clicker'),
                subtitle: const Text('Control slide presentations & virtual laser pointer'),
                onTap: () {
                  Navigator.pop(ctx);
                  RemotePresentationClickerSheet.show(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showScratchpadOrTorrentChoice(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit_note_rounded, color: Color(0xFF003FA3)),
                title: const Text('Shared Local Scratchpad'),
                subtitle: const Text('Real-time text & code editor synchronized over LAN'),
                onTap: () {
                  Navigator.pop(ctx);
                  SharedLocalScratchpadSheet.show(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.downloading_rounded, color: Color(0xFF003FA3)),
                title: const Text('P2P Torrent Downloader'),
                subtitle: const Text('Magnet link & chunk bitmask downloader'),
                onTap: () {
                  Navigator.pop(ctx);
                  TorrentDownloaderSheet.show(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBurnerOrEphemeralChoice(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.local_fire_department_rounded, color: Color(0xFFBA1A1A)),
                title: const Text('Burner Self-Destruct Viewer'),
                subtitle: const Text('View-once files with countdown timers'),
                onTap: () {
                  Navigator.pop(ctx);
                  BurnerViewerModal.show(
                    context,
                    token: BurnerToken(
                      id: 'demo_burner',
                      originalPath: 'sample_vault/confidential_memo.pdf',
                      fileName: 'confidential_memo.pdf',
                      sizeBytes: 1024 * 512,
                      expiresAt: DateTime.now().add(const Duration(minutes: 15)),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.timer_outlined, color: Color(0xFF003FA3)),
                title: const Text('Ephemeral Link Policy Manager'),
                subtitle: const Text('Expiring beam links with download limits'),
                onTap: () {
                  Navigator.pop(ctx);
                  ExpiringBeamLinkSheet.show(
                    context,
                    filePath: 'sample_vault/shared_contract.pdf',
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCleanerOrDuplicateChoice(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.cleaning_services_rounded, color: Color(0xFF006B57)),
                title: const Text('Storage Deep Cleaner'),
                subtitle: const Text('Scan and purge app cache & temporary files'),
                onTap: () {
                  Navigator.pop(ctx);
                  StorageCleanerSheet.show(context, onCleaned: () {});
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded, color: Color(0xFF006B57)),
                title: const Text('Duplicate & Photo Grouper'),
                subtitle: const Text('Find identical files & burst photo duplicates'),
                onTap: () {
                  Navigator.pop(ctx);
                  DuplicateDiffSheet.show(
                    context,
                    leftFile: File('sample_vault/doc_v1.txt'),
                    rightFile: File('sample_vault/doc_v2.txt'),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_forever_rounded, color: Color(0xFFBA1A1A)),
                title: const Text('Secure File Shredder'),
                subtitle: const Text('DoD 5220.22-M 3-pass cryptographic file destruction'),
                onTap: () {
                  Navigator.pop(ctx);
                  final sampleFile = FileItem(
                    name: 'confidential_cache.tmp',
                    path: 'sample_vault/confidential_cache.tmp',
                    size: 1024 * 1024 * 4,
                    modified: DateTime.now(),
                  );
                  SecureFileShredderSheet.show(context, sampleFile);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTrimmerOrRenamerChoice(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.cut_rounded, color: Color(0xFF006B57)),
                title: const Text('Video Trimmer & Audio Extractor'),
                subtitle: const Text('Lossless cut & audio track extractor'),
                onTap: () {
                  Navigator.pop(ctx);
                  VideoTrimmerSheet.show(
                    context,
                    fileItem: ReceivedFileItem(
                      path: 'sample_vault/capture_4k.mp4',
                      name: 'capture_4k.mp4',
                      sizeBytes: 1024 * 1024 * 24,
                      lastModified: DateTime.now(),
                      category: ReceivedFileCategory.videos,
                      extension: 'mp4',
                    ),
                    videoDuration: const Duration(seconds: 45),
                    onExported: () {},
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.drive_file_rename_outline_rounded, color: Color(0xFF006B57)),
                title: const Text('Batch Renamer & Tagging'),
                subtitle: const Text('Find/replace & sequential numbering pattern renamer'),
                onTap: () {
                  Navigator.pop(ctx);
                  BatchRenamerModal.show(
                    context,
                    filePaths: ['sample_vault/IMG_001.jpg', 'sample_vault/IMG_002.jpg'],
                    onRenamed: () {},
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showExifOrMalwareChoice(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.location_off_rounded, color: Color(0xFF8B1900)),
                title: const Text('EXIF GPS Sanitizer'),
                subtitle: const Text('View and scrub GPS coordinates & camera metadata'),
                onTap: () {
                  Navigator.pop(ctx);
                  ExifSanitizerSheet.show(
                    context,
                    FileItem(
                      name: 'photo_camera.jpg',
                      path: 'sample_vault/photo_camera.jpg',
                      size: 1024 * 1024 * 2,
                      modified: DateTime.now(),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.security_rounded, color: Color(0xFF8B1900)),
                title: const Text('Malware Signature Scanner'),
                subtitle: const Text('SHA-256 signature and anomaly threat inspection'),
                onTap: () {
                  Navigator.pop(ctx);
                  VirusScannerSheet.show(context, 'sample_vault/package_installer.apk');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSpeedOrAuditChoice(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.speed_rounded, color: Color(0xFF8B1900)),
                title: const Text('Speedometer & Multi-Stream Bonding'),
                subtitle: const Text('Real-time transfer bandwidth gauge & bonded adapters'),
                onTap: () {
                  Navigator.pop(ctx);
                  MultiStreamBondingSheet.show(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.receipt_long_rounded, color: Color(0xFF8B1900)),
                title: const Text('Cryptographic Transfer Audit Ledger'),
                subtitle: const Text('Immutable operation journal & Ed25519 hash verification'),
                onTap: () {
                  Navigator.pop(ctx);
                  onOpenAuditLedger?.call();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showWebBeamOrHotspotChoice(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.language_rounded, color: Color(0xFF8B1900)),
                title: const Text('Web Beam Browser Portal'),
                subtitle: const Text('Share files with iOS / non-PeerLink devices via port 8080'),
                onTap: () {
                  Navigator.pop(ctx);
                  WebBeamModal.showLive(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.wifi_tethering_rounded, color: Color(0xFF8B1900)),
                title: const Text('Local Hotspot Tether AP'),
                subtitle: const Text('Create private local Wi-Fi when no router is present'),
                onTap: () {
                  Navigator.pop(ctx);
                  HotspotTetherQrSheet.show(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
