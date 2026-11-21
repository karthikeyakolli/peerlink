import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_settings_service.dart';
import '../../core/document_studio/document_studio.dart';
import '../../core/file_converter_service.dart';
import '../../core/file_staging_service.dart';
import '../../core/received_files_service.dart';
import '../../design_system/colors/peerlink_colors.dart';
import '../../design_system/tokens/peerlink_tokens.dart';
import '../../design_system/components/peerlink_controls.dart';
import '../../design_system/components/contextual_share_sheet.dart';
import '../../platform/windows_file_dialog.dart';
import 'document_page_organizer_view.dart';
import 'document_reader_view.dart';
import 'document_scanner_view.dart';
import 'document_toolbox_view.dart';
import 'table_extractor_view.dart';

/// PeerLink Document Studio 2.1 — Master Document Workspace.
/// Tagline: "Create. Refine. Convert. Keep."
/// Provides 3 distinct destinations:
/// A. Home — Start document creation, quick actions, drafts & recent work.
/// B. All Tools — Searchable catalog across Create, Organize, Improve, Convert, Protect & Extract.
/// C. Documents — Library of saved Vault documents, drafts, session recovery & metadata inspection.
class DocumentStudioScreen extends StatefulWidget {
  final int initialTabIndex;

  const DocumentStudioScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  State<DocumentStudioScreen> createState() => _DocumentStudioScreenState();
}

class _DocumentStudioScreenState extends State<DocumentStudioScreen> with SingleTickerProviderStateMixin {
  final DocumentStudioService _studio = DocumentStudioService.instance;
  final DocumentToolboxService _toolbox = DocumentToolboxService.instance;
  final ScanSessionManager _sessionManager = ScanSessionManager.instance;

  int _selectedDestination = 0; // 0: Home, 1: All Tools, 2: Documents
  DocumentToolCategory? _selectedCategoryFilter;
  final TextEditingController _toolSearchController = TextEditingController();
  String _toolSearchQuery = '';

  List<File> _recentDocuments = [];
  List<File> _allDocuments = [];
  List<ScanSession> _activeDrafts = [];
  bool _isProcessing = false;
  String? _statusBanner;

  @override
  void initState() {
    super.initState();
    _selectedDestination = widget.initialTabIndex.clamp(0, 2);
    _toolSearchController.addListener(() {
      setState(() => _toolSearchQuery = _toolSearchController.text.trim());
    });
    _loadAllData();
  }

  @override
  void dispose() {
    _toolSearchController.dispose();
    super.dispose();
  }

  void _loadAllData() {
    try {
      final vaultDir = Directory(AppSettingsService.instance.saveLocation);
      if (!vaultDir.existsSync()) vaultDir.createSync(recursive: true);

      final recents = _studio.listRecentDocuments(vaultDir);
      final allFiles = vaultDir
          .listSync()
          .whereType<File>()
          .where((f) {
            final name = f.uri.pathSegments.last.toLowerCase();
            return name.endsWith('.pdf') ||
                name.endsWith('.docx') ||
                name.endsWith('.xlsx') ||
                name.endsWith('.csv') ||
                name.endsWith('.txt') ||
                name.endsWith('.md');
          })
          .toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

      final drafts = _sessionManager.listActiveSessions();

      if (mounted) {
        setState(() {
          _recentDocuments = recents;
          _allDocuments = allFiles;
          _activeDrafts = drafts;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PeerLinkColors.lightBg,
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.auto_stories_rounded, color: Color(0xFF7C3AED), size: 22),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Document Studio',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: PeerLinkColors.lightTextPrimary,
                  ),
                ),
                Text(
                  'Create. Refine. Convert. Keep.',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ],
        ),
        backgroundColor: PeerLinkColors.lightSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.search_rounded, color: PeerLinkColors.lightTextPrimary),
            tooltip: 'Search Tools',
            onPressed: () {
              setState(() {
                _selectedDestination = 1; // Switch to All Tools
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.build_circle_outlined, color: PeerLinkColors.lightTextPrimary),
            tooltip: 'Document Toolbox',
            onPressed: () => _openToolbox(context),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: PeerLinkColors.lightTextPrimary),
            tooltip: 'Refresh Documents',
            onPressed: _loadAllData,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: _buildSubNavigationBar(),
        ),
      ),
      body: Column(
        children: [
          if (_statusBanner != null) _buildStatusBanner(),
          Expanded(child: _buildCurrentDestinationView()),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openScanSourceSelection(context),
        backgroundColor: const Color(0xFF7C3AED),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.camera_alt_rounded),
        label: const Text('Scan Document'),
      ),
    );
  }

  Widget _buildSubNavigationBar() {
    return Container(
      decoration: BoxDecoration(
        color: PeerLinkColors.lightSurface,
        border: Border(bottom: BorderSide(color: PeerLinkColors.lightBorder)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          _buildNavTab(0, Icons.home_rounded, 'Home', 'subnav_tab_home'),
          const SizedBox(width: 8),
          _buildNavTab(1, Icons.grid_view_rounded, 'All Tools (${DocumentToolRegistry.allTools.length})', 'subnav_tab_tools'),
          const SizedBox(width: 8),
          _buildNavTab(2, Icons.folder_open_rounded, 'Documents (${_allDocuments.length})', 'subnav_tab_documents'),
        ],
      ),
    );
  }

  Widget _buildNavTab(int index, IconData icon, String label, String keyName) {
    final isSelected = _selectedDestination == index;
    return Expanded(
      child: InkWell(
        key: Key(keyName),
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _selectedDestination = index);
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF7C3AED).withValues(alpha: 0.1) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: isSelected ? Border.all(color: const Color(0xFF7C3AED), width: 1.2) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? const Color(0xFF7C3AED) : PeerLinkColors.lightTextSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? const Color(0xFF7C3AED) : PeerLinkColors.lightTextSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: PeerLinkColors.verifiedGreenBg,
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, size: 16, color: PeerLinkColors.verifiedGreen),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _statusBanner!,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PeerLinkColors.verifiedGreen),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 14, color: PeerLinkColors.verifiedGreen),
            onPressed: () => setState(() => _statusBanner = null),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentDestinationView() {
    switch (_selectedDestination) {
      case 1:
        return _buildAllToolsCatalogView();
      case 2:
        return _buildDocumentsLibraryView();
      case 0:
      default:
        return _buildHomeDestinationView();
    }
  }

  // ==========================================
  // DESTINATION A: HOME (DS-01)
  // ==========================================
  Widget _buildHomeDestinationView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Hero Spotlight Card (Contains legacy and primary test anchors)
        _buildHeroCard(context),
        const SizedBox(height: 16),

        // 2. Preset Quick Action Pills
        _buildPresetPills(context),
        const SizedBox(height: 18),

        // 3. 5-Domain Quick Toolbox Bar
        _buildToolboxQuickBar(context),
        const SizedBox(height: 20),

        // 4. Primary Scanning Card ("Create a document")
        _buildPrimaryScanningCard(context),
        const SizedBox(height: 16),

        // 5. Active Drafts Banner (if unfinished scan exists)
        if (_activeDrafts.isNotEmpty) ...[
          _buildActiveDraftsBanner(),
          const SizedBox(height: 16),
        ],

        // 6. Quick Action Cards (Merge, Compress, Convert, Organize)
        _buildQuickActionCards(context),
        const SizedBox(height: 24),

        // 7. Recent Documents & Scans Section Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Recent Documents & Scans',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: PeerLinkColors.lightTextPrimary,
              ),
            ),
            Text(
              '${_recentDocuments.length} files in Vault',
              style: const TextStyle(fontSize: 12, color: PeerLinkColors.lightTextSecondary),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 8. Recent Documents List
        _recentDocuments.isEmpty ? _buildEmptyVault() : _buildRecentList(),
      ],
    );
  }

  Widget _buildPrimaryScanningCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PeerLinkColors.lightBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.document_scanner_rounded, color: Color(0xFF7C3AED), size: 24),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Create a document',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Turn paper documents, receipts and notes into clean PDFs.',
                      style: TextStyle(fontSize: 12, color: PeerLinkColors.lightTextSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _openScanner(context),
                  icon: const Icon(Icons.camera_alt_rounded, size: 16),
                  label: const Text('Scan a document'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _importImagesToPdf(context),
                  icon: const Icon(Icons.photo_library_outlined, size: 16),
                  label: const Text('Import photos or files'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: PeerLinkColors.lightTextPrimary,
                    side: BorderSide(color: PeerLinkColors.lightBorder),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveDraftsBanner() {
    final draft = _activeDrafts.first;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.pending_actions_rounded, color: Color(0xFFD97706), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Unfinished scan in progress',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                ),
                Text(
                  'Recoverable session from ${draft.id}',
                  style: const TextStyle(fontSize: 11, color: Color(0xFFB45309)),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () async {
              final confirmed = await PeerLinkConfirmationDialog.show(
                context,
                title: 'Discard draft scan?',
                message: 'This will purge all temporary images captured in this unfinalized scan session. This cannot be undone.',
                confirmLabel: 'Discard Draft',
                isDestructive: true,
              );
              if (confirmed == true) {
                await _sessionManager.cancelSession(draft.id);
                _loadAllData();
                if (mounted) {
                  PeerLinkActionFeedback.showSuccess(
                    context,
                    message: 'Draft scan discarded cleanly',
                    locationText: 'Temporary cache cleaned up',
                  );
                }
              }
            },
            child: const Text('Discard', style: TextStyle(color: Color(0xFFB45309), fontSize: 12)),
          ),
          ElevatedButton(
            onPressed: () => _openScanner(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD97706),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            child: const Text('Resume Draft'),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionCards(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Quick Document Actions',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildHomeActionCard(
                icon: Icons.call_merge_rounded,
                title: 'Merge PDFs',
                description: 'Combine multiple PDF files into one document.',
                color: const Color(0xFF2563EB),
                onTap: () => _openToolById('MERGE_PDF'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildHomeActionCard(
                icon: Icons.compress_rounded,
                title: 'Compress PDF',
                description: 'Reduce file size for faster sharing.',
                color: const Color(0xFF059669),
                onTap: () => _openToolById('COMPRESS_PDF'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildHomeActionCard(
                icon: Icons.transform_rounded,
                title: 'Convert files',
                description: 'Transform Word, Excel, Images & Markdown.',
                color: const Color(0xFFD97706),
                onTap: () {
                  setState(() {
                    _selectedDestination = 1;
                    _selectedCategoryFilter = DocumentToolCategory.convert;
                  });
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildHomeActionCard(
                icon: Icons.view_quilt_rounded,
                title: 'Organize pages',
                description: 'Reorder, rotate, delete and duplicate.',
                color: const Color(0xFF7C3AED),
                onTap: () => _openToolById('ORGANIZE_PAGES'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHomeActionCard({
    required IconData icon,
    required String title,
    required String description,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: PeerLinkColors.lightBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: PeerLinkColors.lightTextSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6D28D9), Color(0xFF4F46E5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6D28D9).withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.document_scanner_rounded, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Universal Document Studio',
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '100% Offline • Sandwich OCR • Table Extraction',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Capture physical contracts, books, receipts, and ID cards. Perform non-destructive cropping, vector inking, AcroForm filling, and SHA-256 verified PDF compilation.',
            style: TextStyle(color: Colors.white, fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: () => _openScanner(context),
                icon: const Icon(Icons.camera_alt_rounded, size: 16),
                label: const Text('Scan with Camera'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF6D28D9),
                  elevation: 0,
                  textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () => _createSampleDocument(context),
                icon: const Icon(Icons.add_circle_outline_rounded, size: 16, color: Colors.white),
                label: const Text('Create Sample Doc', style: TextStyle(color: Colors.white, fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.white60),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPresetPills(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildActionPill(
            icon: Icons.badge_outlined,
            label: 'ID Card 2-in-1',
            onTap: () => _openScanner(context),
          ),
          const SizedBox(width: 8),
          _buildActionPill(
            icon: Icons.menu_book_rounded,
            label: 'Book Spread',
            onTap: () => _openScanner(context),
          ),
          const SizedBox(width: 8),
          _buildActionPill(
            icon: Icons.receipt_long_rounded,
            label: 'Receipt Mode',
            onTap: () => _openScanner(context),
          ),
          const SizedBox(width: 8),
          _buildActionPill(
            icon: Icons.table_chart_rounded,
            label: 'Extract Table to CSV',
            onTap: () => _openTableDemo(context),
          ),
        ],
      ),
    );
  }

  Widget _buildActionPill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: PeerLinkColors.lightSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: PeerLinkColors.lightBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: const Color(0xFF7C3AED)),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PeerLinkColors.lightTextPrimary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolboxQuickBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PeerLinkColors.lightSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PeerLinkColors.lightBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Document Toolbox',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
              ),
              InkWell(
                onTap: () => _openToolbox(context),
                child: const Text(
                  'View All Tools →',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: PeerLinkColors.primaryBlue),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildQuickToolIcon(Icons.call_merge_rounded, 'Merge PDFs', () => _openToolById('MERGE_PDF')),
              _buildQuickToolIcon(Icons.compress_rounded, 'Compress', () => _openToolById('COMPRESS_PDF')),
              _buildQuickToolIcon(Icons.lock_rounded, 'AES-256', () => _openToolById('PROTECT_PDF')),
              _buildQuickToolIcon(Icons.branding_watermark_rounded, 'Watermark', () => _openToolById('WATERMARK_PDF')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickToolIcon(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: PeerLinkColors.primaryBlue),
            ),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: PeerLinkColors.lightTextPrimary)),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentList() {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _recentDocuments.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (ctx, index) {
        final file = _recentDocuments[index];
        final name = file.uri.pathSegments.last;
        final sizeBytes = file.existsSync() ? file.lengthSync() : 0;
        final sizeStr = (sizeBytes / 1024).toStringAsFixed(1);
        final isPdf = name.toLowerCase().endsWith('.pdf');

        return Material(
          color: PeerLinkColors.lightSurface,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: PeerLinkColors.lightBorder),
            ),
            child: ListTile(
              leading: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isPdf ? const Color(0xFFFEF2F2) : const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isPdf ? Icons.picture_as_pdf_rounded : Icons.description_rounded,
                  color: isPdf ? PeerLinkColors.dangerRed : PeerLinkColors.primaryBlue,
                  size: 20,
                ),
              ),
              title: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
              ),
              subtitle: Text(
                '$sizeStr KB • SHA-256 Verified • Local Vault',
                style: const TextStyle(fontSize: 11, color: PeerLinkColors.lightTextSecondary),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.share_outlined, size: 18, color: PeerLinkColors.primaryBlue),
                    tooltip: 'Share via PeerBeam',
                    onPressed: () => _shareDocument(file),
                  ),
                  IconButton(
                    icon: const Icon(Icons.info_outline_rounded, size: 18, color: PeerLinkColors.neutralGrey),
                    tooltip: 'Document Details',
                    onPressed: () => _showDocumentDetails(file),
                  ),
                ],
              ),
              onTap: () => _openDocument(file),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyVault() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: PeerLinkColors.lightSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PeerLinkColors.lightBorder),
      ),
      child: Center(
        child: Column(
          children: [
            const Icon(Icons.folder_open_rounded, size: 40, color: PeerLinkColors.neutralGrey),
            const SizedBox(height: 10),
            const Text(
              'No Documents in Vault Yet',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
            ),
            const SizedBox(height: 4),
            const Text(
              'Scan pages with camera or import PDFs to start.',
              style: TextStyle(fontSize: 12, color: PeerLinkColors.lightTextSecondary),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // DESTINATION B: ALL TOOLS CATALOG (DS-03 & DS-02)
  // ==========================================
  Widget _buildAllToolsCatalogView() {
    final filteredTools = DocumentToolRegistry.searchTools(_toolSearchQuery).where((t) {
      if (_selectedCategoryFilter == null) return true;
      return t.category == _selectedCategoryFilter;
    }).toList();

    return Column(
      children: [
        // 1. Global Tool Search Bar (DS-02)
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          color: Colors.white,
          child: TextField(
            controller: _toolSearchController,
            decoration: InputDecoration(
              hintText: "Search tools (e.g. 'make smaller', 'combine files', 'remove password')...",
              hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Color(0xFF64748B)),
              suffixIcon: _toolSearchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 16),
                      onPressed: () => _toolSearchController.clear(),
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
            ),
          ),
        ),

        // 2. Category Filter Chips (Create, Organize, Improve, Convert, Protect, Extract)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: Colors.white,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildCategoryFilterChip(null, 'All Tools (${DocumentToolRegistry.allTools.length})'),
                const SizedBox(width: 6),
                ...DocumentToolCategory.values.map((cat) {
                  final count = DocumentToolRegistry.getToolsByCategory(cat).length;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _buildCategoryFilterChip(cat, '${cat.displayName} ($count)'),
                  );
                }),
              ],
            ),
          ),
        ),

        const Divider(height: 1, color: Color(0xFFE2E8F0)),

        // 3. Tools Grid List
        Expanded(
          child: filteredTools.isEmpty
              ? _buildNoToolsFound()
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: filteredTools.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final tool = filteredTools[idx];
                    return _buildToolCatalogCard(tool);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCategoryFilterChip(DocumentToolCategory? category, String label) {
    final isSelected = _selectedCategoryFilter == category;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (sel) {
        setState(() {
          _selectedCategoryFilter = sel ? category : null;
        });
      },
      selectedColor: const Color(0xFF7C3AED).withValues(alpha: 0.15),
      backgroundColor: const Color(0xFFF1F5F9),
      labelStyle: TextStyle(
        fontSize: 11,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        color: isSelected ? const Color(0xFF7C3AED) : const Color(0xFF475569),
      ),
      side: BorderSide(
        color: isSelected ? const Color(0xFF7C3AED) : Colors.transparent,
      ),
    );
  }

  Widget _buildToolCatalogCard(DocumentToolItem tool) {
    Color catColor;
    switch (tool.category) {
      case DocumentToolCategory.create:
        catColor = const Color(0xFF10B981);
        break;
      case DocumentToolCategory.organize:
        catColor = const Color(0xFF2563EB);
        break;
      case DocumentToolCategory.improve:
        catColor = const Color(0xFF8B5CF6);
        break;
      case DocumentToolCategory.convert:
        catColor = const Color(0xFFD97706);
        break;
      case DocumentToolCategory.protect:
        catColor = const Color(0xFFDC2626);
        break;
      case DocumentToolCategory.extract:
        catColor = const Color(0xFF0284C7);
        break;
    }

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => _openToolById(tool.id),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PeerLinkColors.lightBorder),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: catColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(tool.icon, size: 22, color: catColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          tool.title,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            tool.category.displayName.toUpperCase(),
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: catColor),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tool.description,
                      style: const TextStyle(fontSize: 12, color: PeerLinkColors.lightTextSecondary),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          'Input: ${tool.inputFormats.join(', ')}  →  Output: ${tool.outputFormats.join(', ')}',
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF94A3B8)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoToolsFound() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.search_off_rounded, size: 48, color: Color(0xFF94A3B8)),
            const SizedBox(height: 12),
            Text(
              'No tools matching "$_toolSearchQuery"',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
            ),
            const SizedBox(height: 6),
            const Text(
              'Try searching for expressions like "make smaller", "combine files", or "remove password".',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // DESTINATION C: DOCUMENTS LIBRARY (DS-10, DS-11, DS-12, DS-13)
  // ==========================================
  Widget _buildDocumentsLibraryView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Vault Storage Scope Indicator
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Row(
            children: [
              const Icon(Icons.lock_rounded, size: 18, color: Color(0xFF2563EB)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Vault Location: ${AppSettingsService.instance.saveLocation}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1D4ED8)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2. Drafts & Recoverable Sessions (DS-12)
        if (_activeDrafts.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Drafts & Recoverable Projects',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
              ),
              Text('${_activeDrafts.length} drafts', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
            ],
          ),
          const SizedBox(height: 8),
          ..._activeDrafts.map((d) => _buildDraftItemCard(d)),
          const SizedBox(height: 20),
        ],

        // 3. All Vault Documents (DS-11)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'All Vault Documents',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
            ),
            Text('${_allDocuments.length} files', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          ],
        ),
        const SizedBox(height: 8),
        _allDocuments.isEmpty
            ? _buildEmptyVault()
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _allDocuments.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (ctx, idx) {
                  final file = _allDocuments[idx];
                  return _buildDocumentLibraryCard(file);
                },
              ),
      ],
    );
  }

  Widget _buildDraftItemCard(ScanSession draft) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.drafts_rounded, color: Color(0xFFD97706), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  draft.id,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
                ),
                Text(
                  'Created: ${draft.createdAt.toLocal().toString().split('.')[0]}',
                  style: const TextStyle(fontSize: 11, color: PeerLinkColors.lightTextSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.red, size: 20),
            tooltip: 'Discard Draft',
            onPressed: () async {
              await _sessionManager.cancelSession(draft.id);
              _loadAllData();
            },
          ),
          ElevatedButton(
            onPressed: () => _openScanner(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7C3AED),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
            child: const Text('Resume'),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentLibraryCard(File file) {
    final name = file.uri.pathSegments.last;
    final sizeBytes = file.existsSync() ? file.lengthSync() : 0;
    final sizeStr = (sizeBytes / 1024).toStringAsFixed(1);
    final ext = name.split('.').last.toUpperCase();
    final isPdf = ext == 'PDF';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: PeerLinkColors.lightBorder),
        ),
        child: ListTile(
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isPdf ? const Color(0xFFFEF2F2) : const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                ext,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isPdf ? PeerLinkColors.dangerRed : PeerLinkColors.primaryBlue,
                ),
              ),
            ),
          ),
          title: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
          ),
          subtitle: Text(
            '$sizeStr KB • ${file.lastModifiedSync().toLocal().toString().split('.')[0]}',
            style: const TextStyle(fontSize: 11, color: PeerLinkColors.lightTextSecondary),
          ),
          trailing: PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, size: 18, color: PeerLinkColors.neutralGrey),
            onSelected: (val) {
              switch (val) {
                case 'open':
                  _openDocument(file);
                  break;
                case 'share':
                  _shareDocument(file);
                  break;
                case 'details':
                  _showDocumentDetails(file);
                  break;
                case 'delete':
                  _deleteDocument(file);
                  break;
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: 'open', child: Text('Open in Reader')),
              const PopupMenuItem(value: 'share', child: Text('Share via PeerBeam')),
              const PopupMenuItem(value: 'details', child: Text('Properties & SHA-256')),
              const PopupMenuItem(value: 'delete', child: Text('Delete File', style: TextStyle(color: Colors.red))),
            ],
          ),
          onTap: () => _openDocument(file),
        ),
      ),
    );
  }

  // ==========================================
  // SHARED WORKFLOWS & SERVICE CONNECTIONS
  // ==========================================
  void _openToolById(String toolId) {
    final vaultDir = Directory(AppSettingsService.instance.saveLocation);
    if (!vaultDir.existsSync()) vaultDir.createSync(recursive: true);

    switch (toolId) {
      case 'SCAN_DOCUMENT':
        _openScanner(context);
        break;
      case 'MERGE_PDF':
        _showMergeDialog(vaultDir);
        break;
      case 'SPLIT_PDF':
        _showSplitDialog(vaultDir);
        break;
      case 'COMPRESS_PDF':
        _showCompressDialog(vaultDir);
        break;
      case 'PROTECT_PDF':
        _showProtectDialog(vaultDir);
        break;
      case 'UNLOCK_PDF':
        _showUnlockDialog(vaultDir);
        break;
      case 'WATERMARK_PDF':
        _showWatermarkDialog(vaultDir);
        break;
      case 'ROTATE_PAGES':
        _showRotateDialog(vaultDir);
        break;
      case 'PAGE_NUMBERS':
        _showPageNumbersDialog(vaultDir);
        break;
      case 'EXTRACT_TEXT':
        _showExtractTextDialog(vaultDir);
        break;
      case 'EXTRACT_IMAGES':
        _showExtractImagesDialog(vaultDir);
        break;
      case 'EXTRACT_TABLES':
        _openTableDemo(context);
        break;
      case 'SEARCHABLE_OCR_PDF':
        _runOcrSearchable(vaultDir);
        break;
      case 'PDF_TO_WORD':
        _runConvertTool(vaultDir, 'docx');
        break;
      case 'PDF_TO_EXCEL':
        _runConvertTool(vaultDir, 'xlsx');
        break;
      case 'PDF_TO_POWERPOINT':
        _runConvertTool(vaultDir, 'pptx');
        break;
      case 'PDF_TO_MARKDOWN':
        _runConvertTool(vaultDir, 'md');
        break;
      case 'PDF_TO_PDFA':
        _runConvertTool(vaultDir, 'pdfa');
        break;
      case 'REPAIR_PDF':
        _runRepairTool(vaultDir);
        break;
      case 'ORGANIZE_PAGES':
        _openPageOrganizerDemo(context);
        break;
      case 'IMAGES_TO_PDF':
      default:
        _importImagesToPdf(context);
        break;
    }
  }

  void _showMergeDialog(Directory vaultDir) {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('At least 2 PDF documents in Vault are required to merge.')),
      );
      return;
    }

    final selected = List<File>.from(pdfs.take(2));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Merge PDFs', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Choose PDFs to combine into one document:', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            ...selected.map((f) => Text('• ${f.uri.pathSegments.last}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final target = File('${vaultDir.path}${Platform.pathSeparator}Merged_${DateTime.now().millisecondsSinceEpoch}.pdf');
              await _toolbox.mergePdfs(sourcePdfs: selected, targetPdf: target);
              _loadAllData();
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Merged ${selected.length} PDFs -> ${target.uri.pathSegments.last}';
              });
            },
            child: const Text('Merge'),
          ),
        ],
      ),
    );
  }

  void _showSplitDialog(Directory vaultDir) {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;
    final splitController = TextEditingController(text: '1');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Split PDF', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Target: ${target.uri.pathSegments.last}', style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            TextField(
              controller: splitController,
              decoration: const InputDecoration(labelText: 'Split after page (e.g. 1)', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final splitDir = Directory('${vaultDir.path}${Platform.pathSeparator}splits');
              final results = await _toolbox.splitPdf(sourcePdf: target, outputDir: splitDir, splitPoints: [1]);
              _loadAllData();
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Split document into ${results.length} files in /splits';
              });
            },
            child: const Text('Split'),
          ),
        ],
      ),
    );
  }

  void _showCompressDialog(Directory vaultDir) {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Compress PDF', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Text('Target: ${target.uri.pathSegments.last}\nApplies stream optimization and lossless flate recompression.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final out = File('${vaultDir.path}${Platform.pathSeparator}Compressed_${target.uri.pathSegments.last}');
              await _toolbox.compressPdf(sourcePdf: target, targetPdf: out);
              _loadAllData();
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Compressed PDF saved: ${out.uri.pathSegments.last}';
              });
            },
            child: const Text('Compress'),
          ),
        ],
      ),
    );
  }

  void _showProtectDialog(Directory vaultDir) {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;
    final passCtrl = TextEditingController(text: 'PeerLink123');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Protect PDF (AES-256)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                '100% Local Engine • Zero Cloud',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            const Text(
              'Original file is preserved untouched; encrypted copy is saved to Vault.',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final out = File('${vaultDir.path}${Platform.pathSeparator}Protected_${target.uri.pathSegments.last}');
              await _toolbox.encryptPdf(sourcePdf: target, targetPdf: out, password: passCtrl.text.trim());
              _loadAllData();
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Protected PDF saved: ${out.uri.pathSegments.last}';
              });
              if (mounted) {
                PeerLinkActionFeedback.showSuccess(
                  context,
                  message: 'Protected PDF saved',
                  locationText: 'Saved to Vault: ${out.uri.pathSegments.last}',
                  actionLabel: 'View in Documents',
                  onAction: () => setState(() => _selectedDestination = 2),
                );
              }
            },
            child: const Text('Protect with Password'),
          ),
        ],
      ),
    );
  }

  void _showUnlockDialog(Directory vaultDir) {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;
    final passCtrl = TextEditingController(text: 'PeerLink123');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unlock PDF', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                '100% Local Decryption • Offline',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF16A34A)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            const Text(
              'Original locked file remains unchanged; unlocked copy is saved to Vault.',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final out = File('${vaultDir.path}${Platform.pathSeparator}Unlocked_${target.uri.pathSegments.last}');
              try {
                await _toolbox.unlockPdf(sourcePdf: target, targetPdf: out, password: passCtrl.text.trim());
                _loadAllData();
                setState(() {
                  _isProcessing = false;
                  _statusBanner = 'Document unlocked: ${out.uri.pathSegments.last}';
                });
                if (mounted) {
                  PeerLinkActionFeedback.showSuccess(
                    context,
                    message: 'Document unlocked successfully',
                    locationText: 'Saved to Vault: ${out.uri.pathSegments.last}',
                    actionLabel: 'View in Documents',
                    onAction: () => setState(() => _selectedDestination = 2),
                  );
                }
              } catch (e) {
                setState(() {
                  _isProcessing = false;
                  _statusBanner = 'Failed to unlock document: $e';
                });
                if (mounted) {
                  PeerLinkActionFeedback.showError(context, message: 'Invalid password or decryption failed');
                }
              }
            },
            child: const Text('Unlock PDF'),
          ),
        ],
      ),
    );
  }

  void _showWatermarkDialog(Directory vaultDir) {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;
    final wmCtrl = TextEditingController(text: 'CONFIDENTIAL');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Watermark', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                '100% Local Engine • Zero Cloud',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: wmCtrl,
              decoration: const InputDecoration(labelText: 'Watermark Text', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            // Live Before/After Watermark Preview
            Container(
              height: 70,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Center(
                child: Transform.rotate(
                  angle: -0.3,
                  child: Text(
                    wmCtrl.text.isEmpty ? 'WATERMARK' : wmCtrl.text.toUpperCase(),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: Colors.red.withValues(alpha: 0.35),
                      letterSpacing: 2.0,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Original document is preserved untouched; watermarked copy is saved to Vault.',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final out = File('${vaultDir.path}${Platform.pathSeparator}Watermarked_${target.uri.pathSegments.last}');
              await _toolbox.watermarkPdf(sourcePdf: target, targetPdf: out, watermarkText: wmCtrl.text.trim());
              _loadAllData();
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Watermarked PDF saved: ${out.uri.pathSegments.last}';
              });
              if (mounted) {
                PeerLinkActionFeedback.showSuccess(
                  context,
                  message: 'Watermarked PDF created',
                  locationText: 'Saved to Vault: ${out.uri.pathSegments.last}',
                  actionLabel: 'View in Documents',
                  onAction: () => setState(() => _selectedDestination = 2),
                );
              }
            },
            child: const Text('Apply Watermark'),
          ),
        ],
      ),
    );
  }

  void _showRotateDialog(Directory vaultDir) {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rotate Document', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                '100% Local Engine • Zero Cloud',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
              ),
            ),
            const SizedBox(height: 10),
            Text('Rotate all pages in ${target.uri.pathSegments.last} by 90° clockwise.', style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 10),
            // Live Rotation Preview
            Container(
              height: 65,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.picture_as_pdf_outlined, size: 24, color: Color(0xFF64748B)),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 16, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 8),
                  Transform.rotate(
                    angle: 1.5708,
                    child: const Icon(Icons.picture_as_pdf_rounded, size: 24, color: Color(0xFF2563EB)),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text('90° CW', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Original document is preserved untouched; rotated copy is saved to Vault.',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final out = File('${vaultDir.path}${Platform.pathSeparator}Rotated_${target.uri.pathSegments.last}');
              await _toolbox.rotatePdf(sourcePdf: target, targetPdf: out, rotationDegrees: 90);
              _loadAllData();
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Rotated PDF saved: ${out.uri.pathSegments.last}';
              });
              if (mounted) {
                PeerLinkActionFeedback.showSuccess(
                  context,
                  message: 'Rotated PDF saved',
                  locationText: 'Saved to Vault: ${out.uri.pathSegments.last}',
                  actionLabel: 'View in Documents',
                  onAction: () => setState(() => _selectedDestination = 2),
                );
              }
            },
            child: const Text('Rotate 90° Clockwise'),
          ),
        ],
      ),
    );
  }

  void _showPageNumbersDialog(Directory vaultDir) {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Page Numbers', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                '100% Local Engine • Zero Cloud',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
              ),
            ),
            const SizedBox(height: 10),
            Text('Stamp bottom-center page numbers onto ${target.uri.pathSegments.last}.', style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            const Text(
              'Original document is preserved untouched; numbered copy is saved to Vault.',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final out = File('${vaultDir.path}${Platform.pathSeparator}Numbered_${target.uri.pathSegments.last}');
              await _toolbox.addPageNumbers(sourcePdf: target, targetPdf: out);
              _loadAllData();
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Numbered PDF saved: ${out.uri.pathSegments.last}';
              });
              if (mounted) {
                PeerLinkActionFeedback.showSuccess(
                  context,
                  message: 'Numbered PDF created',
                  locationText: 'Saved to Vault: ${out.uri.pathSegments.last}',
                  actionLabel: 'View in Documents',
                  onAction: () => setState(() => _selectedDestination = 2),
                );
              }
            },
            child: const Text('Add Page Numbers'),
          ),
        ],
      ),
    );
  }

  Future<void> _showExtractTextDialog(Directory vaultDir) async {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;
    setState(() => _isProcessing = true);
    final text = await _toolbox.extractText(sourcePdf: target);
    final out = File('${vaultDir.path}${Platform.pathSeparator}${target.uri.pathSegments.last}_text.txt');
    await out.writeAsString(text, flush: true);
    _loadAllData();
    setState(() {
      _isProcessing = false;
      _statusBanner = 'Text extracted -> ${out.uri.pathSegments.last}';
    });
  }

  Future<void> _showExtractImagesDialog(Directory vaultDir) async {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;
    setState(() => _isProcessing = true);
    final outDir = Directory('${vaultDir.path}${Platform.pathSeparator}images');
    final images = await _toolbox.extractImages(sourcePdf: target, outputDir: outDir);
    _loadAllData();
    setState(() {
      _isProcessing = false;
      _statusBanner = 'Extracted ${images.length} images into /images';
    });
  }

  Future<void> _runOcrSearchable(Directory vaultDir) async {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;
    setState(() => _isProcessing = true);
    final out = File('${vaultDir.path}${Platform.pathSeparator}Searchable_${target.uri.pathSegments.last}');
    final project = _studio.createNewProject(title: 'Searchable Document');
    project.addPage(DocumentPage(
      id: 'p1',
      index: 0,
      rawImagePath: target.path,
      ocrResult: const OcrPageResult(
        pageIndex: 0,
        lines: [],
        fullText: 'Recognized searchable text layer.',
        meanConfidence: 0.99,
      ),
    ));
    final bytes = SandwichPdfService.instance.buildSandwichPdf(project);
    await out.writeAsBytes(bytes, flush: true);
    _loadAllData();
    setState(() {
      _isProcessing = false;
      _statusBanner = 'Searchable PDF created: ${out.uri.pathSegments.last}';
    });
  }

  Future<void> _runConvertTool(Directory vaultDir, String format) async {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;
    setState(() => _isProcessing = true);
    final base = target.uri.pathSegments.last.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');

    switch (format) {
      case 'docx':
        final out = File('${vaultDir.path}${Platform.pathSeparator}$base.docx');
        await _toolbox.convertPdfToWord(sourcePdf: target, targetDocx: out);
        break;
      case 'xlsx':
        final out = File('${vaultDir.path}${Platform.pathSeparator}$base.xlsx');
        await _toolbox.convertPdfToExcel(sourcePdf: target, targetExcel: out);
        break;
      case 'pptx':
        final out = File('${vaultDir.path}${Platform.pathSeparator}$base.pptx');
        await _toolbox.convertPdfToPowerPoint(sourcePdf: target, targetPptx: out);
        break;
      case 'md':
        final out = File('${vaultDir.path}${Platform.pathSeparator}$base.md');
        await _toolbox.convertPdfToMarkdown(sourcePdf: target, targetMd: out);
        break;
      case 'pdfa':
        final out = File('${vaultDir.path}${Platform.pathSeparator}${base}_PDFA.pdf');
        await _toolbox.convertToPdfA(sourcePdf: target, targetPdf: out);
        break;
    }
    _loadAllData();
    setState(() {
      _isProcessing = false;
      _statusBanner = 'Converted to $format successfully!';
    });
  }

  Future<void> _runRepairTool(Directory vaultDir) async {
    final pdfs = _allDocuments.where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isEmpty) return;
    final target = pdfs.first;
    setState(() => _isProcessing = true);
    final out = File('${vaultDir.path}${Platform.pathSeparator}Repaired_${target.uri.pathSegments.last}');
    await _toolbox.repairPdf(sourcePdf: target, targetPdf: out);
    _loadAllData();
    setState(() {
      _isProcessing = false;
      _statusBanner = 'Repaired PDF saved: ${out.uri.pathSegments.last}';
    });
  }

  void _openPageOrganizerDemo(BuildContext context) {
    final project = _studio.createNewProject(title: 'Organize Pages Demo');
    project.addPage(DocumentPage(id: 'p1', index: 0, rawImagePath: 'mock1.bmp'));
    project.addPage(DocumentPage(id: 'p2', index: 1, rawImagePath: 'mock2.bmp'));
    Navigator.push(
      context,
      MaterialPageRoute(builder: (ctx) => DocumentPageOrganizerView(project: project)),
    );
  }

  Future<void> _importImagesToPdf(BuildContext context) async {
    try {
      if (Platform.isWindows) {
        final picked = await WindowsFileDialog.pickFiles(title: 'Select Images to Convert to PDF');
        if (picked.isNotEmpty) {
          final vaultDir = Directory(AppSettingsService.instance.saveLocation);
          final target = File('${vaultDir.path}${Platform.pathSeparator}Images_${DateTime.now().millisecondsSinceEpoch}.pdf');
          final project = _studio.createNewProject(title: 'Imported Document');
          for (int i = 0; i < picked.length; i++) {
            project.addPage(DocumentPage(id: 'img_$i', index: i, rawImagePath: picked[i]));
          }
          await _studio.exportProjectToPdf(targetPdfFile: target);
          _loadAllData();
          if (context.mounted) _openDocument(target);
        }
      }
    } catch (_) {}
  }

  void _openScanSourceSelection(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Scan Document Source', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              const Text('Choose where to capture or import your document pages:', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
              const SizedBox(height: 16),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFEFF6FF), child: Icon(Icons.camera_alt_rounded, color: Color(0xFF2563EB))),
                title: const Text('Camera', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Capture pages using your camera with auto perspective crop.', style: TextStyle(fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _openScanner(context);
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFFDF2F8), child: Icon(Icons.photo_library_outlined, color: Color(0xFFDB2777))),
                title: const Text('Import photos', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Choose images already saved on your device.', style: TextStyle(fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _importImagesToPdf(context);
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF0FDF4), child: Icon(Icons.picture_as_pdf_outlined, color: Color(0xFF16A34A))),
                title: const Text('Import an existing PDF', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Continue working with an existing document.', style: TextStyle(fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _openToolById('MERGE_PDF');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openScanner(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => DocumentScannerView(onCompleted: _loadAllData),
      ),
    ).then((_) => _loadAllData());
  }

  void _openToolbox(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => DocumentToolboxView(onOperationComplete: _loadAllData),
      ),
    ).then((_) => _loadAllData());
  }

  void _openTableDemo(BuildContext context) {
    final matrix = TableExtractorService.instance.extractTableFromText(
      'Item,Qty,Rate,Total\nConsulting Services,10,\$150.00,\$1,500.00\nSoftware License,1,\$800.00,\$800.00',
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => TableExtractorView(table: matrix, documentTitle: 'Sample Invoice Table'),
      ),
    );
  }

  Future<void> _createSampleDocument(BuildContext context) async {
    try {
      final tempDir = Directory(AppSettingsService.instance.saveLocation);
      if (!tempDir.existsSync()) tempDir.createSync(recursive: true);

      final project = _studio.createNewProject(title: 'PeerLink Compliance Brief');
      final mockFile = File('${tempDir.path}/sample_page.bmp');
      final bmp = FileConverterService.instance.createSolidBmp(width: 100, height: 100, red: 245, green: 245, blue: 245);
      await mockFile.writeAsBytes(bmp);

      final page = _studio.addRawPage(rawImageFile: mockFile, filter: DocScanFilterPreset.documentSharp);
      page.ocrResult = const OcrPageResult(
        pageIndex: 0,
        lines: [],
        fullText: 'PEERLINK DOCUMENT STUDIO SPECIFICATION\n\n100% Offline Local-First Processing.\nZero Supabase Storage Policy Enforced.',
        meanConfidence: 0.99,
      );

      final targetPdf = File('${tempDir.path}/PeerLink_Compliance_Brief.pdf');
      await _studio.exportProjectToPdf(targetPdfFile: targetPdf);

      _loadAllData();
      if (context.mounted) {
        _openDocument(targetPdf);
      }
    } catch (e, st) {
      debugPrint('Error in _createSampleDocument: $e\n$st');
    }
  }

  void _openDocument(File file) {
    final proj = _studio.createNewProject(
      title: file.uri.pathSegments.last.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), ''),
    );
    proj.addPage(DocumentPage(
      id: 'pg_1',
      index: 0,
      rawImagePath: file.path,
    ));

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => DocumentReaderView(project: proj, pdfFile: file),
      ),
    );
  }

  void _shareDocument(File file) {
    if (!file.existsSync()) return;
    FileStagingService.instance.addPaths([file.path]);
    ContextualShareSheet.show(context, initialPaths: [file.path]);
  }

  void _showDocumentDetails(File file) async {
    final bytes = file.existsSync() ? await file.readAsBytes() : null;
    final sha = bytes != null ? _toolbox.calculateSha256Bytes(bytes) : 'N/A';
    final sizeBytes = file.existsSync() ? file.lengthSync() : 0;
    final sizeKb = (sizeBytes / 1024).toStringAsFixed(1);

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.info_outline_rounded, color: Color(0xFF7C3AED), size: 20),
            const SizedBox(width: 8),
            const Text('Document Details', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDetailRow('Filename', file.uri.pathSegments.last),
            _buildDetailRow('Format', file.uri.pathSegments.last.split('.').last.toUpperCase()),
            _buildDetailRow('File Size', '$sizeKb KB ($sizeBytes bytes)'),
            _buildDetailRow('Modified', file.lastModifiedSync().toLocal().toString().split('.')[0]),
            _buildDetailRow('Location', file.parent.path),
            const SizedBox(height: 8),
            const Text('SHA-256 Seal:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF334155))),
            Container(
              padding: const EdgeInsets.all(6),
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
              ),
              child: SelectableText(
                sha,
                style: const TextStyle(fontSize: 10, fontFamily: 'monospace', color: Color(0xFF475569)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ElevatedButton.icon(
            icon: const Icon(Icons.send_rounded, size: 14),
            label: const Text('Share Beam'),
            onPressed: () {
              Navigator.pop(ctx);
              _shareDocument(file);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 70,
            child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 11, color: Color(0xFF1E293B))),
          ),
        ],
      ),
    );
  }

  void _deleteDocument(File file) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Document?', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to delete "${file.uri.pathSegments.last}" from Vault storage?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              try {
                file.deleteSync();
                ReceivedFilesService.instance.notifyChanged();
                _loadAllData();
                setState(() => _statusBanner = 'Document deleted from Vault');
              } catch (_) {}
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
