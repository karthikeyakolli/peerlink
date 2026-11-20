import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/received_files_service.dart';
import '../../core/services/resumable_transfer_service.dart';
import '../../design_system/components/resource_origin_badge.dart';
import '../../design_system/components/contextual_share_sheet.dart';
import '../../design_system/components/web_beam_modal.dart';
import '../../design_system/components/hotspot_tether_qr_sheet.dart';
import '../converter/file_converter_flow_view.dart';
import '../media/media_hub_flow_view.dart';

/// Permission access scopes for shared resources.
enum ShareAccessScope {
  readOnly,
  readWrite,
}

/// Data model representing an active outbound or inbound share grant.
class ShareGrant {
  final String id;
  final String resourceName;
  final String resourcePath;
  final int sizeBytes;
  final ResourceOrigin origin;
  final ShareAccessScope scope;
  final String peerName;
  final DateTime expiresAt;
  final bool isRevoked;

  const ShareGrant({
    required this.id,
    required this.resourceName,
    required this.resourcePath,
    required this.sizeBytes,
    required this.origin,
    required this.scope,
    required this.peerName,
    required this.expiresAt,
    this.isRevoked = false,
  });
}

/// Unified Sharing Hub for PeerLink Work Part B.
/// Manages inbound resources (Shared With Me) and outbound hosted resources (Shared By Me)
/// with granular permission tokens, instant revocation, and zero-trust verification.
class SharedHubScreen extends StatefulWidget {
  final ValueChanged<int>? onNavigate;

  const SharedHubScreen({super.key, this.onNavigate});

  @override
  State<SharedHubScreen> createState() => _SharedHubScreenState();
}

class _SharedHubScreenState extends State<SharedHubScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final List<ShareGrant> _outboundGrants = [];
  final List<ShareGrant> _inboundGrants = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadSampleGrants();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadSampleGrants() async {
    final files = await ReceivedFilesService.instance.getReceivedFiles();
    if (mounted) {
      setState(() {
        _isLoading = false;
        // Inbound items (shared from nearby peers for on-demand access)
        _inboundGrants.clear();
        _inboundGrants.addAll([
          ShareGrant(
            id: 'grant-in-1',
            resourceName: 'Team_Sprint_Planning.pdf',
            resourcePath: '/remote/Pixel_8/Documents/Team_Sprint_Planning.pdf',
            sizeBytes: 3450000,
            origin: ResourceOrigin.sharedInbound,
            scope: ShareAccessScope.readOnly,
            peerName: 'Pixel 8 (Karthik)',
            expiresAt: DateTime.now().add(const Duration(hours: 12)),
          ),
          ShareGrant(
            id: 'grant-in-2',
            resourceName: 'Architecture_Review.mp4',
            resourcePath: '/remote/MacBook_Pro/Videos/Architecture_Review.mp4',
            sizeBytes: 125000000,
            origin: ResourceOrigin.sharedInbound,
            scope: ShareAccessScope.readOnly,
            peerName: 'MacBook Pro',
            expiresAt: DateTime.now().add(const Duration(hours: 48)),
          ),
        ]);

        // Outbound items (shared from host storage with authorized peers)
        _outboundGrants.clear();
        if (files.isNotEmpty) {
          final sample = files.first;
          _outboundGrants.add(
            ShareGrant(
              id: 'grant-out-1',
              resourceName: sample.name,
              resourcePath: sample.path,
              sizeBytes: sample.sizeBytes,
              origin: ResourceOrigin.sharedOutbound,
              scope: ShareAccessScope.readOnly,
              peerName: 'Nearby Network',
              expiresAt: DateTime.now().add(const Duration(hours: 24)),
            ),
          );
        } else {
          _outboundGrants.add(
            ShareGrant(
              id: 'grant-out-0',
              resourceName: 'Project_Assets_v2.zip',
              resourcePath: '/Vault/Project_Assets_v2.zip',
              sizeBytes: 45000000,
              origin: ResourceOrigin.sharedOutbound,
              scope: ShareAccessScope.readOnly,
              peerName: 'Design Workstation',
              expiresAt: DateTime.now().add(const Duration(hours: 24)),
            ),
          );
        }
      });
    }
  }

  void _showNewShareDialog() {
    ContextualShareSheet.show(context);
  }

  void _revokeGrant(ShareGrant grant) {
    HapticFeedback.mediumImpact();
    setState(() {
      _outboundGrants.removeWhere((g) => g.id == grant.id);
      _inboundGrants.removeWhere((g) => g.id == grant.id);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Access revoked for ${grant.resourceName}'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Shared Hub',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFF2563EB),
              labelColor: const Color(0xFF2563EB),
              unselectedLabelColor: const Color(0xFF64748B),
              labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              tabs: const [
                Tab(
                  key: Key('shared_tab_inbound'),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.link_rounded, size: 16),
                      SizedBox(width: 6),
                      Text('Shared With Me'),
                    ],
                  ),
                ),
                Tab(
                  key: Key('shared_tab_outbound'),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.arrow_upward_rounded, size: 16),
                      SizedBox(width: 6),
                      Text('Shared By Me'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_rounded),
            tooltip: 'Wi-Fi Hotspot Tether QR',
            onPressed: () => HotspotTetherQrSheet.show(context),
          ),
          IconButton(
            icon: const Icon(Icons.wifi_tethering_rounded),
            tooltip: 'WebBeam Browser Sharing',
            onPressed: () => WebBeamModal.showLive(context),
          ),
          IconButton(
            key: const Key('shared_hub_add_share_button'),
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Create New Share',
            onPressed: _showNewShareDialog,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildInboundList(),
                _buildOutboundList(),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showNewShareDialog,
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.share_rounded, size: 18),
        label: const Text('Share Resource', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _buildInboundList() {
    if (_inboundGrants.isEmpty) {
      return _buildEmptyState(
        icon: Icons.link_off_rounded,
        title: 'No Inbound Shared Resources',
        subtitle: 'Resources shared with you by nearby peers will appear here with on-demand streaming access.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _inboundGrants.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final grant = _inboundGrants[index];
        return _buildGrantCard(grant, isInbound: true);
      },
    );
  }

  Widget _buildOutboundList() {
    if (_outboundGrants.isEmpty) {
      return _buildEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'No Outbound Shares Active',
        subtitle: 'Files or folders you share with nearby peers or WebBeam will appear here with token controls.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _outboundGrants.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final grant = _outboundGrants[index];
        return _buildGrantCard(grant, isInbound: false);
      },
    );
  }

  Widget _buildGrantCard(ShareGrant grant, {required bool isInbound}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isInbound ? const Color(0xFFF0FDFA) : const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isInbound ? const Color(0xFF99F6E4) : const Color(0xFFFDE68A),
                  ),
                ),
                child: Center(
                  child: Icon(
                    isInbound ? Icons.link_rounded : Icons.arrow_upward_rounded,
                    size: 18,
                    color: isInbound ? const Color(0xFF0D9488) : const Color(0xFFD97706),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      grant.resourceName,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${isInbound ? "Host" : "Recipient"}: ${grant.peerName} • ${_formatBytes(grant.sizeBytes)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              ResourceOriginBadge(
                origin: grant.origin,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 13, color: const Color(0xFF94A3B8)),
              const SizedBox(width: 4),
              Text(
                'Expires in ${grant.expiresAt.difference(DateTime.now()).inHours}h',
                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _revokeGrant(grant),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFDC2626),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.block_rounded, size: 14),
                label: Text(
                  isInbound ? 'Disconnect' : 'Revoke Access',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Icon(icon, size: 28, color: const Color(0xFF94A3B8)),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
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
}
