import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_settings_service.dart';
import '../../core/document_studio/document_studio.dart';
import '../../design_system/colors/peerlink_colors.dart';

/// Interactive Table Extractor and Editable Spreadsheet Grid Screen.
/// Allows reviewing OCR table cells, editing typos, adding/removing rows & columns,
/// and exporting directly to RFC 4180 CSV, TSV, or Markdown tables.
class TableExtractorView extends StatefulWidget {
  final TableMatrix table;
  final String documentTitle;
  final VoidCallback? onSaved;

  const TableExtractorView({
    super.key,
    required this.table,
    this.documentTitle = 'Extracted Table',
    this.onSaved,
  });

  @override
  State<TableExtractorView> createState() => _TableExtractorViewState();
}

class _TableExtractorViewState extends State<TableExtractorView> {
  late TableMatrix _matrix;
  bool _isExporting = false;
  String? _exportSuccessMessage;

  @override
  void initState() {
    super.initState();
    _matrix = widget.table;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PeerLinkColors.lightBg,
      appBar: AppBar(
        title: Text(
          widget.documentTitle,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
        ),
        backgroundColor: PeerLinkColors.lightSurface,
        elevation: 0,
        iconTheme: const IconThemeData(color: PeerLinkColors.lightTextPrimary),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_rounded, size: 20),
            tooltip: 'Copy as TSV (Spreadsheet)',
            onPressed: _copyTsvToClipboard,
          ),
          IconButton(
            icon: const Icon(Icons.file_download_outlined, size: 20),
            tooltip: 'Export CSV',
            onPressed: _exportCsvFile,
          ),
        ],
      ),
      body: Column(
        children: [
          // Telemetry and Status Header
          _buildStatusBanner(),

          // Table Grid
          Expanded(
            child: _matrix.headers.isEmpty && _matrix.rows.isEmpty
                ? _buildEmptyState()
                : _buildSpreadsheetGrid(),
          ),

          // Bottom Action Controls
          _buildBottomBar(),
        ],
      ),
    );
  }

  Widget _buildStatusBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: PeerLinkColors.lightSurface,
        border: Border(bottom: BorderSide(color: PeerLinkColors.lightBorder)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(Icons.table_chart_rounded, size: 18, color: PeerLinkColors.primaryBlue),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_matrix.rowCount} Rows • ${_matrix.columnCount} Columns',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
                ),
                const Text(
                  'Tap any cell to edit • Ready for Excel / Numbers export',
                  style: TextStyle(fontSize: 11, color: PeerLinkColors.lightTextSecondary),
                ),
              ],
            ),
          ),
          if (_exportSuccessMessage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: PeerLinkColors.verifiedGreenBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: PeerLinkColors.verifiedGreen.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.check_circle_rounded, size: 14, color: PeerLinkColors.verifiedGreen),
                  const SizedBox(width: 4),
                  Text(
                    _exportSuccessMessage!,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PeerLinkColors.verifiedGreen),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSpreadsheetGrid() {
    return SingleChildScrollView(
      scrollDirection: Axis.vertical,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(16),
        child: Container(
          decoration: BoxDecoration(
            color: PeerLinkColors.lightSurface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: PeerLinkColors.lightBorder),
          ),
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
            dataRowMinHeight: 38,
            dataRowMaxHeight: 46,
            horizontalMargin: 12,
            columnSpacing: 16,
            columns: _matrix.headers.asMap().entries.map((e) {
              final colIdx = e.key;
              final headerText = e.value;
              return DataColumn(
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      headerText.isEmpty ? 'Col ${colIdx + 1}' : headerText,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
                    ),
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert_rounded, size: 14, color: PeerLinkColors.lightTextSecondary),
                      itemBuilder: (ctx) => [
                        const PopupMenuItem(value: 'rename', child: Text('Rename Column')),
                        const PopupMenuItem(value: 'delete', child: Text('Delete Column')),
                      ],
                      onSelected: (action) {
                        if (action == 'rename') _showRenameColumnDialog(colIdx);
                        if (action == 'delete') {
                          setState(() => _matrix.removeColumn(colIdx));
                        }
                      },
                    ),
                  ],
                ),
              );
            }).toList(),
            rows: _matrix.rows.asMap().entries.map((rowEntry) {
              final rIdx = rowEntry.key;
              final rowCells = rowEntry.value;
              return DataRow(
                cells: rowCells.asMap().entries.map((cellEntry) {
                  final cIdx = cellEntry.key;
                  final text = cellEntry.value;
                  return DataCell(
                    InkWell(
                      onTap: () => _showEditCellDialog(rIdx, cIdx, text),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.centerLeft,
                        child: Text(
                          text.isEmpty ? '—' : text,
                          style: TextStyle(
                            fontSize: 12,
                            color: text.isEmpty ? PeerLinkColors.neutralGrey : PeerLinkColors.lightTextPrimary,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.grid_off_rounded, size: 48, color: PeerLinkColors.neutralGrey),
          const SizedBox(height: 12),
          const Text(
            'No Tabular Data Found',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: PeerLinkColors.lightTextPrimary),
          ),
          const SizedBox(height: 6),
          const Text(
            'Add columns and rows below to create a structured table.',
            style: TextStyle(fontSize: 12, color: PeerLinkColors.lightTextSecondary),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () {
              setState(() {
                _matrix.headers = ['Item', 'Quantity', 'Rate', 'Total'];
                _matrix.addRow(['Consulting', '1', '100.00', '100.00']);
              });
            },
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Add Default Table Layout'),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: PeerLinkColors.lightSurface,
        border: Border(top: BorderSide(color: PeerLinkColors.lightBorder)),
      ),
      child: Row(
        children: [
          OutlinedButton.icon(
            onPressed: () {
              setState(() {
                _matrix.addRow(List.filled(_matrix.columnCount, ''));
              });
            },
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Add Row'),
            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: () => _showAddColumnDialog(),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Add Column'),
            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
          ),
          const Spacer(),
          ElevatedButton.icon(
            onPressed: _exportCsvFile,
            icon: const Icon(Icons.check_rounded, size: 16),
            label: const Text('Save & Export CSV'),
            style: ElevatedButton.styleFrom(
              backgroundColor: PeerLinkColors.primaryBlue,
              foregroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
            ),
          ),
        ],
      ),
    );
  }

  void _showEditCellDialog(int row, int col, String currentText) {
    final controller = TextEditingController(text: currentText);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit Cell (R${row + 1}, C${col + 1})', style: const TextStyle(fontSize: 14)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              setState(() => _matrix.updateCell(row, col, controller.text.trim()));
              Navigator.pop(ctx);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  void _showRenameColumnDialog(int colIdx) {
    final current = _matrix.headers[colIdx];
    final controller = TextEditingController(text: current);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Column', style: TextStyle(fontSize: 14)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              setState(() => _matrix.headers[colIdx] = controller.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('Rename'),
          ),
        ],
      ),
    );
  }

  void _showAddColumnDialog() {
    final controller = TextEditingController(text: 'New Column');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Column', style: TextStyle(fontSize: 14)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              setState(() => _matrix.addColumn(controller.text.trim()));
              Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _copyTsvToClipboard() async {
    final tsv = _matrix.toTsv();
    await Clipboard.setData(ClipboardData(text: tsv));
    setState(() => _exportSuccessMessage = 'Copied to Clipboard!');
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _exportSuccessMessage = null);
    });
  }

  Future<void> _exportCsvFile() async {
    setState(() => _isExporting = true);
    try {
      final vaultDir = Directory(AppSettingsService.instance.saveLocation);
      if (!vaultDir.existsSync()) vaultDir.createSync(recursive: true);

      final safeTitle = widget.documentTitle.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]+'), '_');
      final targetFile = File('${vaultDir.path}${Platform.pathSeparator}${safeTitle}_table.csv');

      final csvContent = _matrix.toCsv();
      await targetFile.writeAsString(csvContent, flush: true);

      setState(() {
        _exportSuccessMessage = 'Exported: ${targetFile.uri.pathSegments.last}';
      });
      widget.onSaved?.call();
    } catch (_) {
    } finally {
      setState(() => _isExporting = false);
    }
  }
}
