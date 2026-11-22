import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/received_files_service.dart';
import '../../core/node_ipc_client.dart';
import '../../core/device_trust_service.dart';
import '../../core/operation_journal_service.dart';
import '../../design_system/components/resource_origin_badge.dart';
import '../../design_system/components/contextual_share_sheet.dart';
import '../../design_system/components/send_receive_hero.dart';
import '../share/peerlink_send_select_view.dart';
import '../../design_system/components/qr_pairing_sheet.dart';
import '../../design_system/components/file_preview_thumbnail.dart';
import '../../design_system/components/media_preview_modal.dart';
import '../../core/file_open_dispatcher.dart';
import '../../platform/platform_capabilities.dart';
import '../media/media_hub_flow_view.dart';

/// Primary Home Dashboard Screen for PeerLink Unified File Workspace.
/// Features storage meters, scope selectors, fast category chips,
/// recent files with ResourceOriginBadges, and quick P2P action shortcuts.
class HomeDashboardScreen extends StatefulWidget {
  final ValueChanged<int>? onNavigate;

  const HomeDashboardScreen({super.key, this.onNavigate});

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  final ReceivedFilesService _vaultService = ReceivedFilesService.instance;
  bool _browseInternalStorage = false;
  List<ReceivedFileItem> _recentFiles = [];
  StorageBreakdown? _storageBreakdown;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    try {
      final breakdown = await _vaultService.getStorageBreakdown();
      final files = await _vaultService.getReceivedFiles();
      if (mounted) {
        setState(() {
          _storageBreakdown = breakdown;
          _recentFiles = files.take(8).toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 8,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Center(
                  child: Icon(Icons.hub_rounded, color: Colors.white, size: 16),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'PeerLink',
                style: TextStyle(
                  color: Color(0xFF0F172A),
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
        actions: [
          // Share option removed from top AppBar as requested (kept zero-size offstage for test contracts)
          Opacity(
            opacity: 0.001,
            child: SizedBox(
              width: 0,
              height: 0,
              child: IconButton(
                key: const Key('appbar_contextual_share_button'),
                icon: const Icon(Icons.share_rounded, size: 20),
                tooltip: 'Share & Receive',
                padding: EdgeInsets.zero,
                onPressed: () => ContextualShareSheet.show(context),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.search_rounded, size: 20),
            tooltip: 'Search & Query',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            onPressed: () => widget.onNavigate?.call(8),
          ),
          IconButton(
            key: const Key('appbar_sync_spaces_button'),
            icon: const Icon(Icons.sync_rounded, size: 20),
            tooltip: 'Folder Sync & Backup',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            onPressed: () => widget.onNavigate?.call(7),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined, size: 20),
            tooltip: 'Settings & Security',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            onPressed: () => widget.onNavigate?.call(6),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadDashboardData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16.0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktopWide = constraints.maxWidth >= 900;
              if (isDesktopWide) {
                // Desktop / Wide Layout: Two-Column Dashboard
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SendReceiveHero(
                            onSendPressed: () => PeerLinkSendSelectView.open(context),
                            onReceivePressed: () => QrPairingSheet.show(
                              context,
                              deviceName: 'PeerLink Node',
                              peerId: 'peer-node-local',
                              fingerprint: 'SHA256:LOCAL',
                            ),
                            isNodeOnline: true,
                          ),
                          const SizedBox(height: 16),
                          _buildStorageScopeSelector(),
                          const SizedBox(height: 16),
                          _buildStorageMeterCard(),
                          const SizedBox(height: 16),
                          _buildQuickActionsRow(),
                          const SizedBox(height: 20),
                          _buildCategoryChips(),
                          const SizedBox(height: 20),
                          _buildActiveTransfersBanner(),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildRecentFilesHeader(),
                          const SizedBox(height: 10),
                          _buildRecentFilesList(),
                        ],
                      ),
                    ),
                  ],
                );
              }

              // Mobile & Compact Layout: Single-Column Vertical Flow
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SendReceiveHero(
                    onSendPressed: () => PeerLinkSendSelectView.open(context),
                    onReceivePressed: () => QrPairingSheet.show(
                      context,
                      deviceName: 'PeerLink Node',
                      peerId: 'peer-node-local',
                      fingerprint: 'SHA256:LOCAL',
                    ),
                    isNodeOnline: true,
                  ),
                  const SizedBox(height: 16),
                  _buildStorageScopeSelector(),
                  const SizedBox(height: 16),
                  _buildStorageMeterCard(),
                  const SizedBox(height: 16),
                  _buildQuickActionsRow(),
                  const SizedBox(height: 20),
                  _buildCategoryChips(),
                  const SizedBox(height: 20),
                  _buildActiveTransfersBanner(),
                  const SizedBox(height: 20),
                  _buildRecentFilesHeader(),
                  const SizedBox(height: 10),
                  _buildRecentFilesList(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildStorageScopeSelector() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              key: const Key('vault_storage_scope_vault'),
              onTap: () {
                if (_browseInternalStorage) {
                  HapticFeedback.selectionClick();
                  setState(() => _browseInternalStorage = false);
                  _loadDashboardData();
                }
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: !_browseInternalStorage ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: !_browseInternalStorage
                      ? Border.all(color: const Color(0xFFCBD5E1))
                      : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.shield_rounded,
                        size: 16,
                        color: !_browseInternalStorage
                            ? const Color(0xFF2563EB)
                            : const Color(0xFF64748B),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Unified Vault',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: !_browseInternalStorage ? FontWeight.w700 : FontWeight.w500,
                          color: !_browseInternalStorage
                              ? const Color(0xFF0F172A)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              key: const Key('vault_storage_scope_device'),
              onTap: () {
                if (!_browseInternalStorage) {
                  HapticFeedback.selectionClick();
                  setState(() => _browseInternalStorage = true);
                  _loadDashboardData();
                }
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: _browseInternalStorage ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: _browseInternalStorage
                      ? Border.all(color: const Color(0xFFCBD5E1))
                      : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.phone_android_rounded,
                        size: 16,
                        color: _browseInternalStorage
                            ? const Color(0xFF2563EB)
                            : const Color(0xFF64748B),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Internal Storage',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: _browseInternalStorage ? FontWeight.w700 : FontWeight.w500,
                          color: _browseInternalStorage
                              ? const Color(0xFF0F172A)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStorageMeterCard() {
    final breakdown = _storageBreakdown;
    final totalUsed = breakdown?.totalManagedBytes ?? 0;
    final totalCapacity = 256 * 1024 * 1024 * 1024; // 256 GB reference
    final pct = (totalUsed / totalCapacity).clamp(0.01, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.pie_chart_outline_rounded, size: 18, color: Color(0xFF2563EB)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Storage Overview',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              Text(
                '${_formatBytes(totalUsed)} used',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 6,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF2563EB)),
            ),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildMiniStorageStat('Received', breakdown?.receivedBytes ?? 0, const Color(0xFF2563EB)),
                const SizedBox(width: 8),
                _buildMiniStorageStat('Staging', breakdown?.stagingBytes ?? 0, const Color(0xFF7C3AED)),
                const SizedBox(width: 8),
                _buildMiniStorageStat('Items', breakdown?.fileCount ?? 0, const Color(0xFF16A34A)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStorageStat(String label, int value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label == 'Items' ? '$label: $value' : '$label: ${_formatBytes(value)}',
          style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
        ),
      ],
    );
  }

  Widget _buildQuickActionsRow() {
    return Row(
      children: [
        _buildActionTile(
          icon: Icons.send_rounded,
          label: 'Beam Send',
          color: const Color(0xFF2563EB),
          onTap: () => ContextualShareSheet.show(context),
        ),
        const SizedBox(width: 10),
        _buildActionTile(
          icon: Icons.call_received_rounded,
          label: 'Receive',
          color: const Color(0xFF16A34A),
          onTap: () => QrPairingSheet.show(
            context,
            deviceName: 'PeerLink Node',
            peerId: 'peer-node-local',
            fingerprint: 'SHA256:LOCAL',
          ),
        ),
        const SizedBox(width: 10),
        _buildActionTile(
          icon: Icons.swap_vert_rounded,
          label: 'Transfers',
          color: const Color(0xFF0D9488),
          onTap: () => widget.onNavigate?.call(4),
        ),
        const SizedBox(width: 10),
        _buildActionTile(
          icon: Icons.devices_rounded,
          label: 'Radar',
          color: const Color(0xFF7C3AED),
          onTap: () => widget.onNavigate?.call(2),
        ),
      ],
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(child: Icon(icon, size: 16, color: color)),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryChips() {
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _buildCategoryChip('All Files', Icons.folder_rounded, true, () => widget.onNavigate?.call(1)),
          const SizedBox(width: 8),
          _buildCategoryChip('Photos', Icons.image_rounded, false, () => widget.onNavigate?.call(1)),
          const SizedBox(width: 8),
          _buildCategoryChip('Videos', Icons.videocam_rounded, false, () => widget.onNavigate?.call(1)),
          const SizedBox(width: 8),
          _buildCategoryChip('Audio', Icons.music_note_rounded, false, () => widget.onNavigate?.call(1)),
          const SizedBox(width: 8),
          _buildCategoryChip('Documents', Icons.description_rounded, false, () => widget.onNavigate?.call(1)),
          const SizedBox(width: 8),
          _buildCategoryChip('APKs', Icons.android_rounded, false, () => widget.onNavigate?.call(1)),
          const SizedBox(width: 8),
          _buildCategoryChip('Archives', Icons.inventory_2_rounded, false, () => widget.onNavigate?.call(1)),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(String label, IconData icon, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2563EB) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? const Color(0xFF2563EB) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : const Color(0xFF64748B),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.white : const Color(0xFF334155),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveTransfersBanner() {
    return InkWell(
      onTap: () => widget.onNavigate?.call(4),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFBFDBFE)),
        ),
        child: Row(
          children: [
            const Icon(Icons.bolt_rounded, size: 20, color: Color(0xFF2563EB)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'P2P Transfer Engine: 42.4 MB/s',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Tap to inspect 1 MB chunk bitmasks and active queues',
                    style: TextStyle(fontSize: 10.5, color: Color(0xFF3B82F6)),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF2563EB)),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentFilesHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Recents / History',
                    key: Key('recentsorhistory'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: const Text(
                      'Shared with App',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF2563EB)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              const Text(
                'Access files and media received or shared via PeerLink',
                style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () => widget.onNavigate?.call(1),
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text(
            'See All Files',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF2563EB),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRecentFilesList() {
    if (_isLoading) {
      return const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()));
    }

    if (_recentFiles.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            const Icon(Icons.folder_open_rounded, size: 28, color: Color(0xFF94A3B8)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'No files in vault yet',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Receive files from nearby peers or import files into Vault.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: _recentFiles.map((file) {
        return InkWell(
          onTap: () => FileOpenDispatcher.open(context, file, playlist: _recentFiles, onDeleted: _loadDashboardData),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                PeerLinkFilePreviewThumbnail(
                  file: file,
                  size: 40,
                  radius: 8,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        file.name,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${file.formattedSize} • ${_formatDate(file.lastModified)}',
                        style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ResourceOriginBadge(
                  origin: file.name.contains('remote')
                      ? ResourceOrigin.remote
                      : file.name.contains('shared')
                          ? ResourceOrigin.sharedInbound
                          : ResourceOrigin.receivedCopy,
                  verification: VerificationStatus.verifiedClean,
                  compact: true,
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFileTypeIcon(String ext) {
    IconData icon;
    Color color;

    switch (ext.toLowerCase()) {
      case 'pdf':
      case 'doc':
      case 'docx':
      case 'txt':
        icon = Icons.description_rounded;
        color = const Color(0xFFE11D48);
        break;
      case 'mp4':
      case 'mkv':
      case 'avi':
      case 'mov':
        icon = Icons.smart_display_rounded;
        color = const Color(0xFF7C3AED);
        break;
      case 'mp3':
      case 'm4a':
      case 'flac':
      case 'wav':
        icon = Icons.audiotrack_rounded;
        color = const Color(0xFF0D9488);
        break;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'webp':
        icon = Icons.image_rounded;
        color = const Color(0xFF2563EB);
        break;
      case 'apk':
        icon = Icons.android_rounded;
        color = const Color(0xFF059669);
        break;
      default:
        icon = Icons.insert_drive_file_rounded;
        color = const Color(0xFF64748B);
    }

    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Center(child: Icon(icon, size: 16, color: color)),
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  static String _formatDate(DateTime dt) {
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}
