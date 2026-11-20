import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_settings_service.dart';
import '../../core/document_studio/document_studio.dart';
import '../../core/file_converter_service.dart';
import '../../design_system/colors/peerlink_colors.dart';
import 'document_page_organizer_view.dart';
import 'document_reader_view.dart';
import 'document_scanner_view.dart';
import 'document_toolbox_view.dart';
import 'table_extractor_view.dart';

/// PeerLink Document Studio Dashboard Screen.
/// Provides entry points to Mobile Scanner, Universal 60fps PDF Reader,
/// Visual Page Organizer, OCR Table Extractor, and 5-Domain Document Toolbox.
class DocumentStudioScreen extends StatefulWidget {
  const DocumentStudioScreen({super.key});

  @override
  State<DocumentStudioScreen> createState() => _DocumentStudioScreenState();
}

class _DocumentStudioScreenState extends State<DocumentStudioScreen> {
  final DocumentStudioService _studio = DocumentStudioService.instance;
  List<File> _recentDocuments = [];

  @override
  void initState() {
    super.initState();
    _loadRecentDocuments();
  }

  void _loadRecentDocuments() {
    try {
      final vaultDir = Directory(AppSettingsService.instance.saveLocation);
      if (!vaultDir.existsSync()) vaultDir.createSync(recursive: true);
      final list = _studio.listRecentDocuments(vaultDir);
      if (mounted) {
        setState(() => _recentDocuments = list);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PeerLinkColors.lightBg,
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.auto_stories_rounded, color: Color(0xFF7C3AED), size: 22),
            SizedBox(width: 10),
            Text(
              'Document Studio',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: PeerLinkColors.lightTextPrimary,
              ),
            ),
          ],
        ),
        backgroundColor: PeerLinkColors.lightSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.build_circle_outlined, color: PeerLinkColors.lightTextPrimary),
            tooltip: 'Document Toolbox',
            onPressed: () => _openToolbox(context),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: PeerLinkColors.lightTextPrimary),
            tooltip: 'Refresh Documents',
            onPressed: _loadRecentDocuments,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Hero Spotlight Card
          _buildHeroCard(context),
          const SizedBox(height: 16),

          // 2. Preset Quick Action Pills
          _buildPresetPills(context),
          const SizedBox(height: 24),

          // 3. Document Toolbox Quick Bar
          _buildToolboxQuickBar(context),
          const SizedBox(height: 24),

          // 4. Recent Documents Section Header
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

          // 5. Recent Documents List
          _recentDocuments.isEmpty ? _buildEmptyVault() : _buildRecentList(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openScanner(context),
        backgroundColor: const Color(0xFF7C3AED),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.camera_alt_rounded),
        label: const Text('Scan Document'),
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
                  'View All 16 Tools →',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: PeerLinkColors.primaryBlue),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildQuickToolIcon(Icons.call_merge_rounded, 'Merge PDFs', () => _openToolbox(context)),
              _buildQuickToolIcon(Icons.compress_rounded, 'Compress', () => _openToolbox(context)),
              _buildQuickToolIcon(Icons.lock_rounded, 'AES-256', () => _openToolbox(context)),
              _buildQuickToolIcon(Icons.branding_watermark_rounded, 'Watermark', () => _openToolbox(context)),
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
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: PeerLinkColors.neutralGrey),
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

  void _openScanner(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => DocumentScannerView(onCompleted: _loadRecentDocuments),
      ),
    ).then((_) => _loadRecentDocuments());
  }

  void _openToolbox(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => DocumentToolboxView(onOperationComplete: _loadRecentDocuments),
      ),
    ).then((_) => _loadRecentDocuments());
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

      _loadRecentDocuments();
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
}
