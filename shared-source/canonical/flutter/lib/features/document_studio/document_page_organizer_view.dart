import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_settings_service.dart';
import '../../core/document_studio/document_studio.dart';
import '../../design_system/colors/peerlink_colors.dart';

/// Visual Page Organizer Canvas.
/// Enables drag-and-drop reordering, per-page 90° rotation, page deletion,
/// page duplication, and compiling into an assembled PDF document.
class DocumentPageOrganizerView extends StatefulWidget {
  final DocumentProject project;
  final VoidCallback? onSaved;

  const DocumentPageOrganizerView({
    super.key,
    required this.project,
    this.onSaved,
  });

  @override
  State<DocumentPageOrganizerView> createState() => _DocumentPageOrganizerViewState();
}

class _DocumentPageOrganizerViewState extends State<DocumentPageOrganizerView> {
  final DocumentStudioService _studio = DocumentStudioService.instance;
  final Set<int> _selectedIndices = {};
  bool _isExporting = false;
  String? _statusMessage;

  @override
  Widget build(BuildContext context) {
    final pages = widget.project.pages;

    return Scaffold(
      backgroundColor: PeerLinkColors.lightBg,
      appBar: AppBar(
        title: Text(
          'Organize Pages • ${widget.project.title}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
        ),
        backgroundColor: PeerLinkColors.lightSurface,
        elevation: 0,
        iconTheme: const IconThemeData(color: PeerLinkColors.lightTextPrimary),
        actions: [
          IconButton(
            icon: const Icon(Icons.rotate_right_rounded, size: 20),
            tooltip: 'Rotate All 90°',
            onPressed: pages.isNotEmpty
                ? () {
                    HapticFeedback.selectionClick();
                    setState(() => widget.project.rotateAllPages());
                  }
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.file_download_outlined, size: 20),
            tooltip: 'Export Assembled PDF',
            onPressed: pages.isNotEmpty ? _exportAssembledPdf : null,
          ),
        ],
      ),
      body: Column(
        children: [
          // Subheader info bar
          _buildInfoBar(),

          if (_statusMessage != null) _buildStatusBanner(),

          // Page Reorder Grid
          Expanded(
            child: pages.isEmpty ? _buildEmptyState() : _buildPageGrid(),
          ),

          // Bottom Batch Action Bar
          if (_selectedIndices.isNotEmpty) _buildBatchActionBar(),
        ],
      ),
    );
  }

  Widget _buildInfoBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: PeerLinkColors.lightSurface,
        border: Border(bottom: BorderSide(color: PeerLinkColors.lightBorder)),
      ),
      child: Row(
        children: [
          const Icon(Icons.layers_outlined, size: 18, color: PeerLinkColors.primaryBlue),
          const SizedBox(width: 8),
          Text(
            '${widget.project.pageCount} Pages • Drag cards to reorder • Tap to select',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PeerLinkColors.lightTextPrimary),
          ),
          const Spacer(),
          if (_selectedIndices.isNotEmpty)
            Text(
              '${_selectedIndices.length} selected',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: PeerLinkColors.primaryBlue),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: PeerLinkColors.verifiedGreenBg,
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, size: 16, color: PeerLinkColors.verifiedGreen),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _statusMessage!,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PeerLinkColors.verifiedGreen),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPageGrid() {
    final pages = widget.project.pages;

    return ReorderableListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: pages.length,
      onReorder: (oldIdx, newIdx) {
        HapticFeedback.mediumImpact();
        setState(() {
          widget.project.reorderPages(oldIdx, newIdx > oldIdx ? newIdx - 1 : newIdx);
        });
      },
      itemBuilder: (ctx, index) {
        final page = pages[index];
        final isSelected = _selectedIndices.contains(index);

        return Card(
          key: ValueKey(page.id),
          elevation: isSelected ? 3 : 0,
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: isSelected ? PeerLinkColors.primaryBlue : PeerLinkColors.lightBorder,
              width: isSelected ? 2 : 1,
            ),
          ),
          color: PeerLinkColors.lightSurface,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // Drag handle icon
                const Icon(Icons.drag_indicator_rounded, color: PeerLinkColors.neutralGrey, size: 20),
                const SizedBox(width: 12),

                // Checkbox
                Checkbox(
                  value: isSelected,
                  activeColor: PeerLinkColors.primaryBlue,
                  onChanged: (val) {
                    setState(() {
                      if (val == true) {
                        _selectedIndices.add(index);
                      } else {
                        _selectedIndices.remove(index);
                      }
                    });
                  },
                ),
                const SizedBox(width: 8),

                // Page Thumbnail / Preview Icon
                Container(
                  width: 50,
                  height: 64,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: PeerLinkColors.lightBorder),
                  ),
                  child: Center(
                    child: RotatedBox(
                      quarterTurns: page.rotationDegrees ~/ 90,
                      child: const Icon(Icons.description_outlined, size: 28, color: PeerLinkColors.primaryBlue),
                    ),
                  ),
                ),
                const SizedBox(width: 16),

                // Page Information
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Page ${index + 1}',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Rotation: ${page.rotationDegrees}° • Filter: ${page.filter.displayName}',
                        style: const TextStyle(fontSize: 11, color: PeerLinkColors.lightTextSecondary),
                      ),
                      if (page.annotations.isNotEmpty)
                        Text(
                          '${page.annotations.length} Annotations attached',
                          style: const TextStyle(fontSize: 11, color: Color(0xFF7C3AED)),
                        ),
                    ],
                  ),
                ),

                // Per-page actions
                IconButton(
                  key: Key('rotate_page_$index'),
                  icon: const Icon(Icons.rotate_right_rounded, size: 18),
                  tooltip: 'Rotate 90°',
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() => widget.project.rotatePage(index));
                  },
                ),
                IconButton(
                  key: Key('duplicate_page_$index'),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  tooltip: 'Duplicate Page',
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() => widget.project.duplicatePage(index));
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: PeerLinkColors.dangerRed),
                  tooltip: 'Delete Page',
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      widget.project.deletePage(index);
                      _selectedIndices.remove(index);
                    });
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBatchActionBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Row(
        children: [
          Text(
            '${_selectedIndices.length} Pages Selected',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          const Spacer(),
          TextButton.icon(
            icon: const Icon(Icons.rotate_right_rounded, size: 16, color: Colors.white),
            label: const Text('Rotate Selected', style: TextStyle(color: Colors.white, fontSize: 12)),
            onPressed: () {
              setState(() {
                for (final idx in _selectedIndices) {
                  widget.project.rotatePage(idx);
                }
              });
            },
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFFCA5A5)),
            label: const Text('Delete Selected', style: TextStyle(color: Color(0xFFFCA5A5), fontSize: 12)),
            onPressed: () {
              setState(() {
                final sorted = _selectedIndices.toList()..sort((a, b) => b.compareTo(a));
                for (final idx in sorted) {
                  widget.project.deletePage(idx);
                }
                _selectedIndices.clear();
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.layers_clear_outlined, size: 48, color: PeerLinkColors.neutralGrey),
          SizedBox(height: 12),
          Text(
            'No Pages in Document',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
          ),
          SizedBox(height: 6),
          Text(
            'Add pages using the Document Scanner or import files.',
            style: TextStyle(fontSize: 12, color: PeerLinkColors.lightTextSecondary),
          ),
        ],
      ),
    );
  }

  Future<void> _exportAssembledPdf() async {
    setState(() => _isExporting = true);
    try {
      final vaultDir = Directory(AppSettingsService.instance.saveLocation);
      if (!vaultDir.existsSync()) vaultDir.createSync(recursive: true);

      final safeTitle = widget.project.title.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]+'), '_');
      final target = File('${vaultDir.path}${Platform.pathSeparator}${safeTitle}_Assembled.pdf');

      await _studio.exportProjectToPdf(targetPdfFile: target, addPageNumbers: true);

      setState(() {
        _statusMessage = 'Assembled PDF exported: ${target.uri.pathSegments.last}';
      });
      widget.onSaved?.call();
    } catch (_) {
    } finally {
      setState(() => _isExporting = false);
    }
  }
}
