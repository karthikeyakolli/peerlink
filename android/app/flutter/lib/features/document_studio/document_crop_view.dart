import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/document_studio/document_studio.dart';
import '../../design_system/colors/peerlink_colors.dart';

/// Full-screen Interactive 4-Corner Perspective Crop & Alignment Screen.
/// Features a 120px circular magnifier loupe floating 72dp above the active touch vertex,
/// real-time convexity & bowtie validation, and 90° discrete rotation.
class DocumentCropView extends StatefulWidget {
  final DocumentPage page;
  final VoidCallback onCropConfirmed;

  const DocumentCropView({
    super.key,
    required this.page,
    required this.onCropConfirmed,
  });

  @override
  State<DocumentCropView> createState() => _DocumentCropViewState();
}

class _DocumentCropViewState extends State<DocumentCropView> {
  late NormalizedQuad _quad;
  int? _activeCornerIndex; // 0: TL, 1: TR, 2: BR, 3: BL
  Offset? _activeTouchPosition;

  @override
  void initState() {
    super.initState();
    _quad = widget.page.cropQuad;
  }

  @override
  Widget build(BuildContext context) {
    final isValid = _quad.isValidDocumentQuad();

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text(
          'Perspective & Crop Adjustment',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: const Color(0xFF0F172A),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.rotate_right_rounded, color: Colors.white),
            tooltip: 'Rotate 90°',
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => widget.page.rotateClockwise());
            },
          ),
          IconButton(
            icon: const Icon(Icons.crop_free_rounded, color: Colors.white),
            tooltip: 'Full Frame',
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => _quad = NormalizedQuad.fullFrame());
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Crop Viewport with Interactive Touch Handles and Magnifier Loupe
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // Base Image Placeholder with orientation rotation
                    Center(
                      child: RotatedBox(
                        quarterTurns: widget.page.rotationDegrees ~/ 90,
                        child: Container(
                          width: constraints.maxWidth * 0.90,
                          height: constraints.maxHeight * 0.90,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF334155)),
                          ),
                          child: const Center(
                            child: Icon(Icons.document_scanner_rounded, size: 72, color: Color(0xFF64748B)),
                          ),
                        ),
                      ),
                    ),

                    // Gesture Detector for Quadrilateral Manipulation
                    GestureDetector(
                      onPanStart: (d) => _handlePanStart(d.localPosition, constraints),
                      onPanUpdate: (d) => _handlePanUpdate(d.localPosition, constraints),
                      onPanEnd: (_) => _handlePanEnd(),
                      child: CustomPaint(
                        size: Size(constraints.maxWidth, constraints.maxHeight),
                        painter: _CropOverlayPainter(
                          quad: _quad,
                          isValid: isValid,
                          activeCornerIndex: _activeCornerIndex,
                        ),
                      ),
                    ),

                    // Floating 120px Circular Magnifier Loupe (72dp above active touch)
                    if (_activeCornerIndex != null && _activeTouchPosition != null)
                      Positioned(
                        left: (_activeTouchPosition!.dx - 60).clamp(16.0, constraints.maxWidth - 136.0),
                        top: (_activeTouchPosition!.dy - 132.0).clamp(16.0, constraints.maxHeight - 136.0),
                        child: _buildMagnifierLoupe(),
                      ),
                  ],
                );
              },
            ),
          ),

          // Bottom Action Bar
          _buildBottomControls(isValid),
        ],
      ),
    );
  }

  Widget _buildMagnifierLoupe() {
    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF1E293B),
        border: Border.all(color: PeerLinkColors.primaryBlue, width: 3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Center(
            child: Icon(Icons.document_scanner_outlined, size: 40, color: Color(0xFF94A3B8)),
          ),
          // Crosshair overlay
          Center(
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: PeerLinkColors.primaryBlue, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomControls(bool isValid) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      color: const Color(0xFF1E293B),
      child: Row(
        children: [
          OutlinedButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => _quad = NormalizedQuad.defaultBounds());
            },
            icon: const Icon(Icons.auto_fix_high_rounded, size: 16, color: Colors.white),
            label: const Text('Auto-Detect', style: TextStyle(color: Colors.white, fontSize: 12)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color(0xFF475569)),
              visualDensity: VisualDensity.compact,
            ),
          ),
          const Spacer(),
          ElevatedButton.icon(
            onPressed: isValid
                ? () {
                    HapticFeedback.mediumImpact();
                    widget.page.cropQuad = _quad;
                    widget.onCropConfirmed();
                    Navigator.pop(context);
                  }
                : null,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Confirm Crop'),
            style: ElevatedButton.styleFrom(
              backgroundColor: PeerLinkColors.primaryBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  void _handlePanStart(Offset localPos, BoxConstraints constraints) {
    final normX = localPos.dx / constraints.maxWidth;
    final normY = localPos.dy / constraints.maxHeight;
    final touch = Point2D(normX, normY);

    int closest = 0;
    double minDistance = double.infinity;
    final vertices = _quad.vertices;

    for (int i = 0; i < vertices.length; i++) {
      final d = touch.distanceTo(vertices[i]);
      if (d < minDistance) {
        minDistance = d;
        closest = i;
      }
    }

    if (minDistance < 0.20) {
      HapticFeedback.selectionClick();
      setState(() {
        _activeCornerIndex = closest;
        _activeTouchPosition = localPos;
      });
    }
  }

  void _handlePanUpdate(Offset localPos, BoxConstraints constraints) {
    if (_activeCornerIndex == null) return;
    final normX = (localPos.dx / constraints.maxWidth).clamp(0.0, 1.0);
    final normY = (localPos.dy / constraints.maxHeight).clamp(0.0, 1.0);
    final newPoint = Point2D(normX, normY);

    setState(() {
      _activeTouchPosition = localPos;
      switch (_activeCornerIndex!) {
        case 0:
          _quad = _quad.copyWith(topLeft: newPoint);
          break;
        case 1:
          _quad = _quad.copyWith(topRight: newPoint);
          break;
        case 2:
          _quad = _quad.copyWith(bottomRight: newPoint);
          break;
        case 3:
          _quad = _quad.copyWith(bottomLeft: newPoint);
          break;
      }
    });
  }

  void _handlePanEnd() {
    setState(() {
      _activeCornerIndex = null;
      _activeTouchPosition = null;
    });
  }
}

class _CropOverlayPainter extends CustomPainter {
  final NormalizedQuad quad;
  final bool isValid;
  final int? activeCornerIndex;

  _CropOverlayPainter({
    required this.quad,
    required this.isValid,
    required this.activeCornerIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final p0 = Offset(quad.topLeft.x * w, quad.topLeft.y * h);
    final p1 = Offset(quad.topRight.x * w, quad.topRight.y * h);
    final p2 = Offset(quad.bottomRight.x * w, quad.bottomRight.y * h);
    final p3 = Offset(quad.bottomLeft.x * w, quad.bottomLeft.y * h);

    final quadPath = Path()
      ..moveTo(p0.dx, p0.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..close();

    // Dark semi-transparent scrim outside crop area
    final scrimPath = Path.combine(
      PathOperation.difference,
      Path()..addRect(Rect.fromLTWH(0, 0, w, h)),
      quadPath,
    );
    final scrimPaint = Paint()..color = Colors.black.withValues(alpha: 0.60);
    canvas.drawPath(scrimPath, scrimPaint);

    // Quad border
    final strokeColor = isValid ? PeerLinkColors.primaryBlue : PeerLinkColors.dangerRed;
    final borderPaint = Paint()
      ..color = strokeColor
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    canvas.drawPath(quadPath, borderPaint);

    // Corner handle circles
    final handlePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final handleBorder = Paint()
      ..color = strokeColor
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;

    final points = [p0, p1, p2, p3];
    for (int i = 0; i < points.length; i++) {
      final p = points[i];
      final isCurrent = activeCornerIndex == i;
      final radius = isCurrent ? 14.0 : 10.0;
      canvas.drawCircle(p, radius, handlePaint);
      canvas.drawCircle(p, radius, handleBorder);
    }
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) => true;
}
