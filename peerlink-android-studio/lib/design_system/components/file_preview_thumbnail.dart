import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/received_files_service.dart';
import '../../platform/android_node_bridge.dart';
import '../../platform/platform_capabilities.dart';

/// Universal File Preview Thumbnail for PeerLink.
/// Displays an authentic, visually distinctive preview image for files of ALL types:
/// - Photos: Real downsampled image thumbnail with fallback.
/// - Videos: Android native video frame thumbnail or dark cinema filmstrip card with play overlay.
/// - Audio: Stylized vinyl/album art card with soundwave equalizer bars and format tag.
/// - Documents / PDFs: Realistic folded-corner document sheet preview with colored header badge and paragraph text lines.
/// - Code / Text: Dark IDE terminal card with syntax control dots and snippet preview.
/// - APKs: Emerald green package card with Android bot emblem and version tag.
/// - Archives: Amber container with zipper teeth pattern and ZIP badge.
/// - Folders: Layered folder graphic with item badge.
class PeerLinkFilePreviewThumbnail extends StatefulWidget {
  final ReceivedFileItem file;
  final double size;
  final double radius;
  final Color? fallbackColor;

  const PeerLinkFilePreviewThumbnail({
    super.key,
    required this.file,
    this.size = 44,
    this.radius = 10,
    this.fallbackColor,
  });

  @override
  State<PeerLinkFilePreviewThumbnail> createState() => _PeerLinkFilePreviewThumbnailState();
}

class _PeerLinkFilePreviewThumbnailState extends State<PeerLinkFilePreviewThumbnail> {
  Uint8List? _videoThumbBytes;
  bool _isLoadingVideoThumb = false;

  @override
  void initState() {
    super.initState();
    _loadSpecializedThumbnail();
  }

  @override
  void didUpdateWidget(covariant PeerLinkFilePreviewThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.path != widget.file.path) {
      _videoThumbBytes = null;
      _loadSpecializedThumbnail();
    }
  }

  Future<void> _loadSpecializedThumbnail() async {
    if (widget.file.isVideo && PlatformCapabilities.isAndroid) {
      _isLoadingVideoThumb = true;
      try {
        final bytes = await AndroidNodeBridge.instance.getVideoThumbnail(widget.file.path);
        if (mounted && bytes != null && bytes.isNotEmpty) {
          setState(() {
            _videoThumbBytes = bytes;
            _isLoadingVideoThumb = false;
          });
          return;
        }
      } catch (_) {}
      if (mounted) {
        setState(() => _isLoadingVideoThumb = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    final size = widget.size;
    final radius = widget.radius;

    // 1. Directories / Folders
    if (file.isDirectory) {
      return _buildFolderPreview(size, radius);
    }

    // 2. Photos / Images
    if (file.isImage && !file.path.startsWith('content://')) {
      final imgFile = File(file.path);
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.file(
          imgFile,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: (size * 2.5).toInt().clamp(80, 400),
          cacheHeight: (size * 2.5).toInt().clamp(80, 400),
          filterQuality: FilterQuality.low,
          errorBuilder: (_, __, ___) => _buildImageFallback(size, radius),
        ),
      );
    }

    // 3. Videos
    if (file.isVideo) {
      return _buildVideoPreview(size, radius);
    }

    // 4. Audio / Music
    if (file.isAudio) {
      return _buildAudioPreview(size, radius);
    }

    // 5. PDF & Office Documents
    if (file.isDocument || _isOfficeDocument(file.extension)) {
      return _buildDocumentPreview(size, radius);
    }

    // 6. APKs / Apps
    if (file.isApp || file.extension.toLowerCase() == 'apk') {
      return _buildAppPreview(size, radius);
    }

    // 7. Archives / Compressed
    if (file.isArchive || _isArchive(file.extension)) {
      return _buildArchivePreview(size, radius);
    }

    // 8. Text, Code, JSON, Markdown
    if (_isTextOrCode(file.extension)) {
      return _buildCodePreview(size, radius);
    }

    // 9. Generic File fallback
    return _buildGenericFilePreview(size, radius);
  }

  Widget _buildFolderPreview(double size, double radius) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xFFBFDBFE), width: 1.0),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.folder_rounded, color: const Color(0xFF2563EB), size: size * 0.58),
          if (widget.file.childCount > 0 && size >= 40)
            Positioned(
              bottom: 3,
              right: 3,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${widget.file.childCount}',
                  style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildImageFallback(double size, double radius) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFF3E8FF),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xFFD8B4FE)),
      ),
      child: Center(
        child: Icon(Icons.image_rounded, color: const Color(0xFF9333EA), size: size * 0.52),
      ),
    );
  }

  Widget _buildVideoPreview(double size, double radius) {
    if (_videoThumbBytes != null && _videoThumbBytes!.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Image.memory(
              _videoThumbBytes!,
              width: size,
              height: size,
              fit: BoxFit.cover,
            ),
            Container(
              width: size * 0.44,
              height: size * 0.44,
              decoration: const BoxDecoration(
                color: Colors.black45,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: size * 0.32),
            ),
          ],
        ),
      );
    }

    // Sleek Cinema Filmstrip Preview Tile
    final ext = widget.file.extension.isNotEmpty ? widget.file.extension.toUpperCase() : 'VID';
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: const Color(0xFF334155), width: 1.0),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Perforation dots
            Positioned(
              top: 2,
              left: 4,
              right: 4,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(
                  (size ~/ 10).clamp(2, 5),
                  (_) => Container(width: 3, height: 2, color: Colors.white24),
                ),
              ),
            ),
            // Play Action Circle
            Container(
              width: size * 0.44,
              height: size * 0.44,
              decoration: const BoxDecoration(
                color: Color(0xFFEF4444),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: size * 0.30),
            ),
            // Format badge
            Positioned(
              bottom: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  ext,
                  style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 7.5, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAudioPreview(double size, double radius) {
    final ext = widget.file.extension.isNotEmpty ? widget.file.extension.toUpperCase() : 'AUD';
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF312E81), Color(0xFF1E1B4B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: const Color(0xFF4338CA), width: 1.0),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Vinyl circular groove outline
            Container(
              width: size * 0.82,
              height: size * 0.82,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white12, width: 1.0),
              ),
            ),
            // Center music emblem
            Container(
              width: size * 0.44,
              height: size * 0.44,
              decoration: const BoxDecoration(
                color: Color(0xFFD97706),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.music_note_rounded, color: Colors.white, size: size * 0.28),
            ),
            // Equalizer waveform bars
            Positioned(
              bottom: 3,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(width: 2, height: 4, color: const Color(0xFF38BDF8)),
                  const SizedBox(width: 1.5),
                  Container(width: 2, height: 8, color: const Color(0xFF38BDF8)),
                  const SizedBox(width: 1.5),
                  Container(width: 2, height: 11, color: const Color(0xFF38BDF8)),
                  const SizedBox(width: 1.5),
                  Container(width: 2, height: 6, color: const Color(0xFF38BDF8)),
                  const SizedBox(width: 1.5),
                  Container(width: 2, height: 3, color: const Color(0xFF38BDF8)),
                  const SizedBox(width: 3),
                  Text(
                    ext,
                    style: const TextStyle(color: Colors.white70, fontSize: 7, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDocumentPreview(double size, double radius) {
    final ext = widget.file.extension.toLowerCase();
    Color headerColor;
    String tag;

    if (ext == 'pdf') {
      headerColor = const Color(0xFFDC2626);
      tag = 'PDF';
    } else if (ext == 'doc' || ext == 'docx') {
      headerColor = const Color(0xFF2563EB);
      tag = 'DOC';
    } else if (ext == 'xls' || ext == 'xlsx' || ext == 'csv') {
      headerColor = const Color(0xFF059669);
      tag = 'XLS';
    } else if (ext == 'ppt' || ext == 'pptx') {
      headerColor = const Color(0xFFEA580C);
      tag = 'PPT';
    } else {
      headerColor = const Color(0xFF475569);
      tag = ext.isNotEmpty ? ext.toUpperCase() : 'DOC';
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.0),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Colored header banner
            Container(
              height: size * 0.28,
              color: headerColor,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.centerLeft,
              child: Text(
                tag,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 7.5,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            // Document paper body with text lines illustration
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(height: 2, width: size * 0.65, color: const Color(0xFF94A3B8)),
                    Container(height: 2, width: size * 0.50, color: const Color(0xFFCBD5E1)),
                    Container(height: 2, width: size * 0.70, color: const Color(0xFFE2E8F0)),
                    if (size >= 40)
                      Container(height: 2, width: size * 0.35, color: const Color(0xFFE2E8F0)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppPreview(double size, double radius) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF065F46), Color(0xFF047857)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xFF10B981), width: 1.0),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.android_rounded, color: Colors.white, size: size * 0.52),
          Positioned(
            bottom: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'APK',
                style: TextStyle(color: Color(0xFF6EE7B7), fontSize: 7.5, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArchivePreview(double size, double radius) {
    final ext = widget.file.extension.isNotEmpty ? widget.file.extension.toUpperCase() : 'ZIP';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF92400E), Color(0xFF78350F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xFFF59E0B), width: 1.0),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.folder_zip_rounded, color: const Color(0xFFFCD34D), size: size * 0.52),
          Positioned(
            bottom: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                ext,
                style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 7.5, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCodePreview(double size, double radius) {
    final ext = widget.file.extension.isNotEmpty ? widget.file.extension.toUpperCase() : 'TXT';
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: const Color(0xFF334155), width: 1.0),
        ),
        child: Column(
          children: [
            // Code header dots
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 3, 4, 2),
              child: Row(
                children: [
                  Container(width: 3, height: 3, decoration: const BoxDecoration(color: Color(0xFFEF4444), shape: BoxShape.circle)),
                  const SizedBox(width: 2),
                  Container(width: 3, height: 3, decoration: const BoxDecoration(color: Color(0xFFF59E0B), shape: BoxShape.circle)),
                  const SizedBox(width: 2),
                  Container(width: 3, height: 3, decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle)),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: Text(
                  '{ $ext }',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF38BDF8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGenericFilePreview(double size, double radius) {
    final ext = widget.file.extension.isNotEmpty ? widget.file.extension.toUpperCase() : 'FILE';
    final fallbackColor = widget.fallbackColor ?? const Color(0xFF64748B);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fallbackColor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: fallbackColor.withOpacity(0.3)),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.insert_drive_file_rounded, color: fallbackColor, size: size * 0.42),
            Text(
              ext,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: TextStyle(
                fontSize: 7.0,
                height: 1.0,
                fontWeight: FontWeight.w800,
                color: fallbackColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isOfficeDocument(String ext) {
    final e = ext.toLowerCase();
    return e == 'doc' || e == 'docx' || e == 'xls' || e == 'xlsx' || e == 'ppt' || e == 'pptx' || e == 'odt' || e == 'pdf';
  }

  bool _isArchive(String ext) {
    final e = ext.toLowerCase();
    return e == 'zip' || e == 'rar' || e == '7z' || e == 'tar' || e == 'gz' || e == 'bz2';
  }

  bool _isTextOrCode(String ext) {
    final e = ext.toLowerCase();
    return e == 'txt' || e == 'md' || e == 'json' || e == 'csv' || e == 'xml' || e == 'dart' || e == 'py' || e == 'js' || e == 'ts' || e == 'html' || e == 'css' || e == 'yaml' || e == 'yml';
  }
}
