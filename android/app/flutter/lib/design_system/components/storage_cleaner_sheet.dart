import 'package:flutter/material.dart';
import '../../core/storage_cleaner_service.dart';
import 'dedicated_tool_page.dart';

class StorageCleanerSheet extends StatefulWidget {
  final VoidCallback onCleaned;
  final bool isPage;

  const StorageCleanerSheet({
    super.key,
    required this.onCleaned,
    this.isPage = false,
  });

  static Future<void> show(BuildContext context, {required VoidCallback onCleaned}) {
    return DedicatedToolPage.open(
      context,
      title: 'Storage Hygiene & Cleaner',
      subtitle: 'Identify Orphaned Staging Files, Leftover Torrents & Redundant Cache',
      icon: Icons.cleaning_services_rounded,
      child: StorageCleanerSheet(onCleaned: onCleaned, isPage: true),
    );
  }

  @override
  State<StorageCleanerSheet> createState() => _StorageCleanerSheetState();
}

class _StorageCleanerSheetState extends State<StorageCleanerSheet> {
  final StorageCleanerService _service = StorageCleanerService.instance;
  StorageScrubSummary? _summary;
  final Set<String> _selectedPaths = {};
  bool _isLoading = true;
  bool _isPurging = false;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() => _isLoading = true);
    final res = await _service.scanJunk();
    if (mounted) {
      setState(() {
        _summary = res;
        _selectedPaths.clear();
        _selectedPaths.addAll(res.items.map((i) => i.path));
        _isLoading = false;
      });
    }
  }

  int get _selectedBytes {
    if (_summary == null) return 0;
    return _summary!.items
        .where((i) => _selectedPaths.contains(i.path))
        .fold(0, (acc, item) => acc + item.sizeBytes);
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  void _toggleSelectAll() {
    if (_summary == null) return;
    setState(() {
      if (_selectedPaths.length == _summary!.items.length) {
        _selectedPaths.clear();
      } else {
        _selectedPaths.clear();
        _selectedPaths.addAll(_summary!.items.map((i) => i.path));
      }
    });
  }

  Future<void> _purge() async {
    if (_summary == null || _selectedPaths.isEmpty || _isPurging) return;
    final itemsToPurge = _summary!.items.where((i) => _selectedPaths.contains(i.path)).toList();
    setState(() => _isPurging = true);
    final count = await _service.purgeItems(itemsToPurge, moveToTrash: true);
    if (!mounted) return;
    widget.onCleaned();
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Safely moved $count junk item(s) to Recycle Bin (${_formatBytes(_selectedBytes)})'),
        backgroundColor: const Color(0xFF15803D),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = _summary;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: widget.isPage ? BorderRadius.zero : const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.isPage) ...[
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: const Icon(Icons.cleaning_services_rounded, size: 20, color: Color(0xFF2563EB)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Storage Hygiene & Duplicate Cleaner',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        'Deep SHA-256 duplicate analysis, stubs, and temp cache',
                        style: theme.textTheme.bodySmall?.copyWith(color: const Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, size: 20, color: Color(0xFF64748B)),
                  tooltip: 'Rescan Storage',
                  onPressed: _isLoading ? null : _scan,
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
              )
            else if (summary == null || summary.items.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 40, color: Color(0xFF16A34A)),
                    const SizedBox(height: 8),
                    const Text(
                      'Storage is 100% Clean',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'No orphaned fragments, stubs, or duplicates found in Vault.',
                      style: theme.textTheme.bodySmall?.copyWith(color: const Color(0xFF64748B)),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.delete_sweep_rounded, color: Color(0xFFDC2626), size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${summary.count} Cleanable Items Detected',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF991B1B)),
                          ),
                          Text(
                            'Reclaim up to ${summary.formattedTotalSize} of storage space',
                            style: const TextStyle(fontSize: 11, color: Color(0xFFB91C1C)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Category pills
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (summary.duplicateCopies.isNotEmpty)
                    _buildPill('Duplicates', summary.duplicateCopies.length, const Color(0xFF8B5CF6)),
                  if (summary.fragments.isNotEmpty)
                    _buildPill('Fragments', summary.fragments.length, const Color(0xFFEF4444)),
                  if (summary.zeroByteFiles.isNotEmpty)
                    _buildPill('0-Byte Stubs', summary.zeroByteFiles.length, const Color(0xFFF59E0B)),
                  if (summary.emptyDirectories.isNotEmpty)
                    _buildPill('Empty Folders', summary.emptyDirectories.length, const Color(0xFF64748B)),
                  if (summary.scannerCaches.isNotEmpty)
                    _buildPill('Scan Cache', summary.scannerCaches.length, const Color(0xFF0D9488)),
                ],
              ),
              const SizedBox(height: 12),
              // Selection header row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_selectedPaths.length} of ${summary.items.length} selected (${_formatBytes(_selectedBytes)})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                  ),
                  TextButton(
                    onPressed: _toggleSelectAll,
                    child: Text(
                      _selectedPaths.length == summary.items.length ? 'Deselect All' : 'Select All',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Item List
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: summary.items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  itemBuilder: (context, index) {
                    final item = summary.items[index];
                    final isChecked = _selectedPaths.contains(item.path);

                    return CheckboxListTile(
                      dense: true,
                      value: isChecked,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: const Color(0xFFDC2626),
                      onChanged: (val) {
                        setState(() {
                          if (val == true) {
                            _selectedPaths.add(item.path);
                          } else {
                            _selectedPaths.remove(item.path);
                          }
                        });
                      },
                      title: Text(
                        item.name,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Row(
                        children: [
                          _buildCategoryBadge(item.category),
                          const SizedBox(width: 6),
                          Text(
                            item.formattedSize,
                            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const Key('purge_junk_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: Icon(_isPurging ? Icons.hourglass_top_rounded : Icons.delete_outline_rounded, size: 18),
                label: Text(
                  _isPurging
                      ? 'Purging to Recycle Bin...'
                      : 'Clean ${_selectedPaths.length} Selected (${_formatBytes(_selectedBytes)})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: (_isPurging || _selectedPaths.isEmpty) ? null : _purge,
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildPill(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        '$label: $count',
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }

  Widget _buildCategoryBadge(JunkCategory cat) {
    String label;
    Color color;

    switch (cat) {
      case JunkCategory.duplicateCopy:
        label = 'Duplicate';
        color = const Color(0xFF8B5CF6);
        break;
      case JunkCategory.orphanedFragment:
        label = 'Fragment';
        color = const Color(0xFFEF4444);
        break;
      case JunkCategory.zeroByteFile:
        label = '0-Byte';
        color = const Color(0xFFF59E0B);
        break;
      case JunkCategory.emptyDirectory:
        label = 'Empty Dir';
        color = const Color(0xFF64748B);
        break;
      case JunkCategory.scannerTempCache:
        label = 'Cache';
        color = const Color(0xFF0D9488);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}
