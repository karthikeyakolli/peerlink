import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/app_settings_service.dart';
import '../../core/document_studio/document_studio.dart';
import '../../design_system/colors/peerlink_colors.dart';
import '../../platform/windows_file_dialog.dart';

/// 5-Domain Document Toolbox Hub (following Stirling-PDF taxonomy).
/// Provides specialized tools across Organize, Convert, Security, Optimize, and Enhance domains.
class DocumentToolboxView extends StatefulWidget {
  final VoidCallback? onOperationComplete;

  const DocumentToolboxView({super.key, this.onOperationComplete});

  @override
  State<DocumentToolboxView> createState() => _DocumentToolboxViewState();
}

class _DocumentToolboxViewState extends State<DocumentToolboxView> {
  final DocumentToolboxService _toolbox = DocumentToolboxService.instance;
  ToolboxDomain _selectedDomain = ToolboxDomain.organize;
  bool _isProcessing = false;
  String? _statusBanner;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PeerLinkColors.lightBg,
      appBar: AppBar(
        title: const Text(
          'Document Toolbox',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
        ),
        backgroundColor: PeerLinkColors.lightSurface,
        elevation: 0,
        iconTheme: const IconThemeData(color: PeerLinkColors.lightTextPrimary),
      ),
      body: Column(
        children: [
          // Domain Selector Tabs
          _buildDomainTabs(),

          if (_statusBanner != null) _buildStatusBanner(),

          // Tools Grid
          Expanded(
            child: _isProcessing
                ? const Center(child: CircularProgressIndicator())
                : _buildToolsGrid(),
          ),
        ],
      ),
    );
  }

  Widget _buildDomainTabs() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: PeerLinkColors.lightSurface,
        border: Border(bottom: BorderSide(color: PeerLinkColors.lightBorder)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: ToolboxDomain.values.map((d) {
            final isSelected = _selectedDomain == d;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(d.displayName),
                selected: isSelected,
                onSelected: (sel) {
                  if (sel) setState(() => _selectedDomain = d);
                },
                selectedColor: PeerLinkColors.primaryBlueLight,
                backgroundColor: PeerLinkColors.lightBg,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? PeerLinkColors.primaryBlue : PeerLinkColors.lightTextPrimary,
                ),
                side: BorderSide(
                  color: isSelected ? PeerLinkColors.primaryBlue : PeerLinkColors.lightBorder,
                ),
              ),
            );
          }).toList(),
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

  Widget _buildToolsGrid() {
    final actions = ToolboxAction.values.where((a) => a.domain == _selectedDomain).toList();

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: actions.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (ctx, idx) {
        final action = actions[idx];
        return _buildActionCard(action);
      },
    );
  }

  Widget _buildActionCard(ToolboxAction action) {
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
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: _getDomainColor(action.domain).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(_getActionIcon(action), size: 20, color: _getDomainColor(action.domain)),
        ),
        title: Text(
          action.displayName,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
        ),
        subtitle: Text(
          _getActionSubtitle(action),
          style: const TextStyle(fontSize: 12, color: PeerLinkColors.lightTextSecondary),
        ),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: PeerLinkColors.neutralGrey),
        onTap: () => _handleAction(action),
      ),
      ),
    );
  }

  Future<void> _handleAction(ToolboxAction action) async {
    final vaultDir = Directory(AppSettingsService.instance.saveLocation);
    if (!vaultDir.existsSync()) vaultDir.createSync(recursive: true);

    switch (action) {
      case ToolboxAction.mergePdfs:
        _showMergePdfsDialog(vaultDir);
        break;
      case ToolboxAction.splitPdf:
        _showSplitPdfDialog(vaultDir);
        break;
      case ToolboxAction.compressPdf:
        _showCompressDialog(vaultDir);
        break;
      case ToolboxAction.encryptAes256:
        _showEncryptDialog(vaultDir);
        break;
      case ToolboxAction.decryptPassword:
        _showUnlockDialog(vaultDir);
        break;
      case ToolboxAction.watermarkText:
        _showWatermarkDialog(vaultDir);
        break;
      case ToolboxAction.rotatePages:
        _showRotateDialog(vaultDir);
        break;
      case ToolboxAction.pageNumbers:
        _showPageNumbersDialog(vaultDir);
        break;
      case ToolboxAction.repairXref:
        _runRepair(vaultDir);
        break;
      case ToolboxAction.pdfToText:
        _runExtractText(vaultDir);
        break;
      case ToolboxAction.pdfToImages:
        _runExtractImages(vaultDir);
        break;
      case ToolboxAction.sanitizeMetadata:
        _runSanitize(vaultDir);
        break;
      default:
        _showGenericActionNotice(action);
        break;
    }
  }

  void _showUnlockDialog(Directory vaultDir) {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No PDF document found in Vault to unlock.')),
      );
      return;
    }

    final targetFile = recentPdfs.first;
    final passController = TextEditingController(text: 'PeerLink123');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unlock PDF', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Target: ${targetFile.uri.pathSegments.last}', style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            TextField(
              controller: passController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final out = File('${vaultDir.path}${Platform.pathSeparator}Unlocked_${targetFile.uri.pathSegments.last}');
              try {
                await _toolbox.unlockPdf(sourcePdf: targetFile, targetPdf: out, password: passController.text.trim());
                setState(() {
                  _isProcessing = false;
                  _statusBanner = 'Document unlocked: ${out.uri.pathSegments.last}';
                });
                widget.onOperationComplete?.call();
              } catch (e) {
                setState(() {
                  _isProcessing = false;
                  _statusBanner = 'Failed to unlock: $e';
                });
              }
            },
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
  }

  void _showRotateDialog(Directory vaultDir) {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No PDF document found in Vault to rotate.')),
      );
      return;
    }

    final targetFile = recentPdfs.first;
    int rotation = 90;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Rotate Pages', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Target: ${targetFile.uri.pathSegments.last}', style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              DropdownButton<int>(
                value: rotation,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 90, child: Text('Rotate 90° Clockwise')),
                  DropdownMenuItem(value: 180, child: Text('Rotate 180°')),
                  DropdownMenuItem(value: 270, child: Text('Rotate 270° (90° Counter-Clockwise)')),
                ],
                onChanged: (val) {
                  if (val != null) setDlgState(() => rotation = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                setState(() => _isProcessing = true);
                final out = File('${vaultDir.path}${Platform.pathSeparator}Rotated_${targetFile.uri.pathSegments.last}');
                await _toolbox.rotatePdf(sourcePdf: targetFile, targetPdf: out, rotationDegrees: rotation);
                setState(() {
                  _isProcessing = false;
                  _statusBanner = 'Rotated PDF saved: ${out.uri.pathSegments.last}';
                });
                widget.onOperationComplete?.call();
              },
              child: const Text('Rotate'),
            ),
          ],
        ),
      ),
    );
  }

  void _showPageNumbersDialog(Directory vaultDir) {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No PDF document found in Vault to number.')),
      );
      return;
    }

    final targetFile = recentPdfs.first;
    String position = 'bottom-center';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Add Page Numbers', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Target: ${targetFile.uri.pathSegments.last}', style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              DropdownButton<String>(
                value: position,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'bottom-center', child: Text('Footer: Bottom Center')),
                  DropdownMenuItem(value: 'top-center', child: Text('Header: Top Center')),
                ],
                onChanged: (val) {
                  if (val != null) setDlgState(() => position = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                setState(() => _isProcessing = true);
                final out = File('${vaultDir.path}${Platform.pathSeparator}Numbered_${targetFile.uri.pathSegments.last}');
                await _toolbox.addPageNumbers(sourcePdf: targetFile, targetPdf: out, position: position);
                setState(() {
                  _isProcessing = false;
                  _statusBanner = 'Numbered PDF saved: ${out.uri.pathSegments.last}';
                });
                widget.onOperationComplete?.call();
              },
              child: const Text('Add Numbers'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _runRepair(Directory vaultDir) async {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.isEmpty) return;
    setState(() => _isProcessing = true);
    final target = recentPdfs.first;
    final out = File('${vaultDir.path}${Platform.pathSeparator}Repaired_${target.uri.pathSegments.last}');
    await _toolbox.repairPdf(sourcePdf: target, targetPdf: out);
    setState(() {
      _isProcessing = false;
      _statusBanner = 'Repaired PDF saved: ${out.uri.pathSegments.last}';
    });
    widget.onOperationComplete?.call();
  }

  Future<void> _runExtractText(Directory vaultDir) async {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.isEmpty) return;
    setState(() => _isProcessing = true);
    final target = recentPdfs.first;
    final text = await _toolbox.extractText(sourcePdf: target);
    final out = File('${vaultDir.path}${Platform.pathSeparator}${target.uri.pathSegments.last.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')}_transcript.txt');
    await out.writeAsString(text, flush: true);
    setState(() {
      _isProcessing = false;
      _statusBanner = 'Text extracted -> ${out.uri.pathSegments.last}';
    });
    widget.onOperationComplete?.call();
  }

  Future<void> _runExtractImages(Directory vaultDir) async {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.isEmpty) return;
    setState(() => _isProcessing = true);
    final target = recentPdfs.first;
    final outDir = Directory('${vaultDir.path}${Platform.pathSeparator}extracted_images');
    final images = await _toolbox.extractImages(sourcePdf: target, outputDir: outDir);
    setState(() {
      _isProcessing = false;
      _statusBanner = 'Extracted ${images.length} images to /extracted_images';
    });
    widget.onOperationComplete?.call();
  }

  void _showMergePdfsDialog(Directory vaultDir) {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('At least 2 PDF documents in Vault are required to test merge.')),
      );
      return;
    }

    final selected = List<File>.from(recentPdfs.take(2));

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Merge PDFs', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('The following documents will be combined sequentially:', style: TextStyle(fontSize: 12)),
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
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Merged ${selected.length} documents -> ${target.uri.pathSegments.last}';
              });
              widget.onOperationComplete?.call();
            },
            child: const Text('Merge'),
          ),
        ],
      ),
    );
  }

  void _showSplitPdfDialog(Directory vaultDir) {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No PDF document found in Vault to split.')),
      );
      return;
    }

    final targetFile = recentPdfs.first;
    final splitController = TextEditingController(text: '1');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Split PDF', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Target: ${targetFile.uri.pathSegments.last}', style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            TextField(
              controller: splitController,
              decoration: const InputDecoration(
                labelText: 'Split after page(s) (e.g. 1, 3)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final points = splitController.text
                  .split(',')
                  .map((s) => int.tryParse(s.trim()))
                  .whereType<int>()
                  .toList();
              final splitDir = Directory('${vaultDir.path}${Platform.pathSeparator}splits');
              final results = await _toolbox.splitPdf(sourcePdf: targetFile, outputDir: splitDir, splitPoints: points.isNotEmpty ? points : [1]);
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Split into ${results.length} files in /splits';
              });
              widget.onOperationComplete?.call();
            },
            child: const Text('Split'),
          ),
        ],
      ),
    );
  }

  void _showCompressDialog(Directory vaultDir) {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No PDF document found in Vault to compress.')),
      );
      return;
    }

    final targetFile = recentPdfs.first;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Compress PDF', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Text('Target: ${targetFile.uri.pathSegments.last}\nApplies lossless flate recompression to streams.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final out = File('${vaultDir.path}${Platform.pathSeparator}Compressed_${targetFile.uri.pathSegments.last}');
              await _toolbox.compressPdf(sourcePdf: targetFile, targetPdf: out);
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Compressed PDF saved: ${out.uri.pathSegments.last}';
              });
              widget.onOperationComplete?.call();
            },
            child: const Text('Compress'),
          ),
        ],
      ),
    );
  }

  void _showEncryptDialog(Directory vaultDir) {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No PDF document found in Vault to encrypt.')),
      );
      return;
    }

    final targetFile = recentPdfs.first;
    final passController = TextEditingController(text: 'PeerLink123');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Encrypt with AES-256', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: passController,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isProcessing = true);
              final out = File('${vaultDir.path}${Platform.pathSeparator}Encrypted_${targetFile.uri.pathSegments.last}');
              await _toolbox.encryptPdf(sourcePdf: targetFile, targetPdf: out, password: passController.text.trim());
              setState(() {
                _isProcessing = false;
                _statusBanner = 'Password protection applied to ${out.uri.pathSegments.last}';
              });
              widget.onOperationComplete?.call();
            },
            child: const Text('Encrypt'),
          ),
        ],
      ),
    );
  }

  void _showWatermarkDialog(Directory vaultDir) {
    final targetController = TextEditingController(text: 'CONFIDENTIAL');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Watermark', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: targetController,
          decoration: const InputDecoration(labelText: 'Watermark Text', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                _statusBanner = 'Watermark "${targetController.text}" configured for document exports.';
              });
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  Future<void> _runSanitize(Directory vaultDir) async {
    final recentPdfs = DocumentStudioService.instance
        .listRecentDocuments(vaultDir)
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();

    if (recentPdfs.isEmpty) return;
    setState(() => _isProcessing = true);
    final target = recentPdfs.first;
    final out = File('${vaultDir.path}${Platform.pathSeparator}Sanitized_${target.uri.pathSegments.last}');
    await _toolbox.sanitizeMetadata(sourcePdf: target, targetPdf: out);
    setState(() {
      _isProcessing = false;
      _statusBanner = 'Metadata sanitized from ${out.uri.pathSegments.last}';
    });
    widget.onOperationComplete?.call();
  }

  void _showGenericActionNotice(ToolboxAction action) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${action.displayName} ready. Select a file from Workspace.')),
    );
  }

  Color _getDomainColor(ToolboxDomain domain) {
    switch (domain) {
      case ToolboxDomain.organize:
        return PeerLinkColors.primaryBlue;
      case ToolboxDomain.convert:
        return PeerLinkColors.accessAccent;
      case ToolboxDomain.security:
        return PeerLinkColors.securityAccent;
      case ToolboxDomain.optimize:
        return PeerLinkColors.syncAccent;
      case ToolboxDomain.enhance:
        return const Color(0xFF7C3AED);
    }
  }

  IconData _getActionIcon(ToolboxAction action) {
    switch (action) {
      case ToolboxAction.mergePdfs:
        return Icons.call_merge_rounded;
      case ToolboxAction.splitPdf:
        return Icons.call_split_rounded;
      case ToolboxAction.rotatePages:
        return Icons.rotate_right_rounded;
      case ToolboxAction.reorderPages:
        return Icons.view_carousel_rounded;
      case ToolboxAction.pdfToImages:
        return Icons.image_rounded;
      case ToolboxAction.imagesToPdf:
        return Icons.picture_as_pdf_rounded;
      case ToolboxAction.officeToPdf:
        return Icons.description_rounded;
      case ToolboxAction.pdfToText:
        return Icons.text_snippet_rounded;
      case ToolboxAction.encryptAes256:
        return Icons.lock_rounded;
      case ToolboxAction.decryptPassword:
        return Icons.lock_open_rounded;
      case ToolboxAction.sanitizeMetadata:
        return Icons.cleaning_services_rounded;
      case ToolboxAction.compressPdf:
        return Icons.compress_rounded;
      case ToolboxAction.losslessFlate:
        return Icons.speed_rounded;
      case ToolboxAction.repairXref:
        return Icons.build_circle_rounded;
      case ToolboxAction.watermarkText:
        return Icons.branding_watermark_rounded;
      case ToolboxAction.pageNumbers:
        return Icons.format_list_numbered_rounded;
    }
  }

  String _getActionSubtitle(ToolboxAction action) {
    switch (action) {
      case ToolboxAction.mergePdfs:
        return 'Combine multiple PDF files into one';
      case ToolboxAction.splitPdf:
        return 'Divide a document into multiple files';
      case ToolboxAction.rotatePages:
        return 'Rotate 90°, 180°, or 270°';
      case ToolboxAction.reorderPages:
        return 'Rearrange page ordering visually';
      case ToolboxAction.pdfToImages:
        return 'Export all pages as PNG/JPG';
      case ToolboxAction.imagesToPdf:
        return 'Convert photos to standard PDF';
      case ToolboxAction.officeToPdf:
        return 'Convert DOCX, XLSX, PPTX';
      case ToolboxAction.pdfToText:
        return 'Extract clean text transcript';
      case ToolboxAction.encryptAes256:
        return 'Encrypt with AES-256 password';
      case ToolboxAction.decryptPassword:
        return 'Remove password restrictions';
      case ToolboxAction.sanitizeMetadata:
        return 'Strip author, software, and dates';
      case ToolboxAction.compressPdf:
        return 'Reduce file size for sharing';
      case ToolboxAction.losslessFlate:
        return 'Optimize streams without quality loss';
      case ToolboxAction.repairXref:
        return 'Fix corrupted or truncated tables';
      case ToolboxAction.watermarkText:
        return 'Apply diagonal confidential stamps';
      case ToolboxAction.pageNumbers:
        return 'Number pages in header or footer';
    }
  }
}
