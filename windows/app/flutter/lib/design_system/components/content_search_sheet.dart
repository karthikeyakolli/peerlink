import 'package:flutter/material.dart';
import '../../core/offline_full_text_search_service.dart';
import '../../core/received_files_service.dart';
import '../colors/peerlink_colors.dart';
import '../../core/file_open_dispatcher.dart';

/// Minimalist Light-Only Full-Text Content Search Sheet.
/// Searches INSIDE files (.txt, .md, .csv, .json, .docx, .pdf) locally and extracts context snippets.
class ContentSearchSheet extends StatefulWidget {
  const ContentSearchSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ContentSearchSheet(),
    );
  }

  @override
  State<ContentSearchSheet> createState() => _ContentSearchSheetState();
}

class _ContentSearchSheetState extends State<ContentSearchSheet> {
  final OfflineFullTextSearchService _searcher = OfflineFullTextSearchService.instance;
  final TextEditingController _queryController = TextEditingController();
  List<SearchResultItem> _results = [];
  bool _hasSearched = false;
  bool _isIndexing = false;

  @override
  void initState() {
    super.initState();
    if (_searcher.indexedDocumentCount == 0) {
      _runAutoIndex();
    }
  }

  Future<void> _runAutoIndex() async {
    setState(() => _isIndexing = true);
    await _searcher.indexVaultDocuments();
    if (mounted) {
      setState(() => _isIndexing = false);
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  void _performSearch(String query) {
    final clean = query.trim();
    if (clean.isEmpty) {
      setState(() {
        _results = [];
        _hasSearched = false;
      });
      return;
    }
    final hits = _searcher.search(clean);
    setState(() {
      _results = hits;
      _hasSearched = true;
    });
  }

  Widget _buildSnippetRichText(String snippet, String query) {
    if (query.trim().isEmpty) {
      return Text(snippet, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Color(0xFF424654)));
    }
    final q = query.toLowerCase().trim();
    final lowerSnippet = snippet.toLowerCase();
    final spans = <TextSpan>[];
    int start = 0;

    while (true) {
      final index = lowerSnippet.indexOf(q, start);
      if (index == -1) {
        if (start < snippet.length) {
          spans.add(TextSpan(text: snippet.substring(start)));
        }
        break;
      }
      if (index > start) {
        spans.add(TextSpan(text: snippet.substring(start, index)));
      }
      final matchEnd = index + q.length;
      spans.add(
        TextSpan(
          text: snippet.substring(index, matchEnd),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: Color(0xFF003FA3),
            backgroundColor: Color(0xFFFEF08A),
          ),
        ),
      );
      start = matchEnd;
    }

    return RichText(
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: const TextStyle(fontSize: 11, color: Color(0xFF424654), height: 1.3),
        children: spans,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFFAF8FF),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFC3C6D7),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Header
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFF003FA3).withOpacity(0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF003FA3).withOpacity(0.25)),
                  ),
                  child: const Icon(Icons.manage_search_rounded, size: 22, color: Color(0xFF003FA3)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Full-Text Content Search',
                        style: TextStyle(
                          fontFamily: 'WixMadeforDisplay',
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: Color(0xFF191B23),
                        ),
                      ),
                      Text(
                        _isIndexing
                            ? 'Indexing documents in Vault...'
                            : 'Searches deep inside file text (${_searcher.indexedDocumentCount} indexed)',
                        style: const TextStyle(fontSize: 11.5, color: Color(0xFF737686)),
                      ),
                    ],
                  ),
                ),
                if (_isIndexing)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF003FA3)),
                    ),
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, size: 20, color: Color(0xFF737686)),
                    tooltip: 'Re-index Vault Documents',
                    onPressed: _runAutoIndex,
                  ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20, color: Color(0xFF737686)),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Search Input
            TextField(
              key: const Key('content_search_text_field'),
              controller: _queryController,
              autofocus: true,
              onChanged: _performSearch,
              style: const TextStyle(fontSize: 13, fontFamily: 'InstrumentSans'),
              decoration: InputDecoration(
                hintText: 'Search text inside notes, docs, CSV, JSON...',
                hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF737686)),
                prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Color(0xFF003FA3)),
                suffixIcon: _queryController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          _queryController.clear();
                          _performSearch('');
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFC3C6D7)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFC3C6D7)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF003FA3), width: 1.8),
                ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 14),

            // Search Results
            Expanded(
              child: !_hasSearched
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.article_outlined, size: 36, color: const Color(0xFF737686).withOpacity(0.5)),
                          const SizedBox(height: 8),
                          Text(
                            'Indexed ${_searcher.indexedDocumentCount} documents locally.',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF737686)),
                          ),
                          const SizedBox(height: 6),
                          TextButton.icon(
                            onPressed: _runAutoIndex,
                            icon: const Icon(Icons.sync_rounded, size: 14),
                            label: const Text('Index Vault Documents Now', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    )
                  : _results.isEmpty
                      ? const Center(
                          child: Text(
                            'No matching text found inside Vault documents.',
                            style: TextStyle(fontSize: 13, color: Color(0xFF737686)),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _results.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFE2E4EC)),
                          itemBuilder: (ctx, idx) {
                            final hit = _results[idx];
                            final ext = hit.fileName.contains('.') ? hit.fileName.split('.').last.toLowerCase() : '';
                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFE2E4EC)),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                leading: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF003FA3).withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFF003FA3).withOpacity(0.2)),
                                  ),
                                  child: Center(
                                    child: Text(
                                      ext.isEmpty ? 'FILE' : ext.toUpperCase().substring(0, ext.length > 4 ? 4 : ext.length),
                                      style: const TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF003FA3),
                                      ),
                                    ),
                                  ),
                                ),
                                title: Text(
                                  hit.fileName,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF191B23)),
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: _buildSnippetRichText(hit.snippet, _queryController.text),
                                ),
                                trailing: const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF737686)),
                                onTap: () {
                                  final item = ReceivedFileItem(
                                    path: hit.filePath,
                                    name: hit.fileName,
                                    sizeBytes: 0,
                                    lastModified: DateTime.now(),
                                    category: ReceivedFilesService.instance.classifyExtension(ext),
                                    extension: ext,
                                  );
                                  Navigator.pop(context);
                                  FileOpenDispatcher.open(context, item);
                                },
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
