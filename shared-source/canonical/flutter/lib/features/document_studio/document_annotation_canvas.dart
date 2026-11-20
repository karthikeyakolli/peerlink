import 'package:flutter/material.dart';
import '../../core/document_studio/document_studio.dart';
import '../../design_system/colors/peerlink_colors.dart';

/// Interactive vector annotation overlay canvas supporting freehand pen,
/// translucent highlighter, floating text notes, geometric shapes, signatures, and undo/redo.
class DocumentAnnotationCanvas extends StatefulWidget {
  final DocumentPage page;
  final VoidCallback? onAnnotationsChanged;

  const DocumentAnnotationCanvas({
    super.key,
    required this.page,
    this.onAnnotationsChanged,
  });

  @override
  State<DocumentAnnotationCanvas> createState() => _DocumentAnnotationCanvasState();
}

class _DocumentAnnotationCanvasState extends State<DocumentAnnotationCanvas> {
  AnnotationType _activeTool = AnnotationType.highlighter;
  String _selectedColorHex = '#FFF59D'; // Default amber highlighter
  double _strokeWidth = 14.0;
  ShapeType _selectedShape = ShapeType.rectangle;

  final List<List<Point2D>> _currentPaths = [];
  final List<AnnotationItem> _undoHistory = [];
  final List<AnnotationItem> _redoHistory = [];

  final List<String> _highlighterColors = [
    '#FFF59D', // Yellow
    '#A7F3D0', // Green
    '#BAE6FD', // Blue
    '#FBCFE8', // Pink
    '#FED7AA', // Orange
  ];

  final List<String> _inkColors = [
    '#2563EB', // Blue
    '#DC2626', // Red
    '#15803D', // Green
    '#0F172A', // Dark Slate
    '#7C3AED', // Purple
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top Annotation Toolbar
        _buildToolbar(),

        // Canvas Area
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                onPanStart: (details) => _onPanStart(details, constraints),
                onPanUpdate: (details) => _onPanUpdate(details, constraints),
                onPanEnd: (details) => _onPanEnd(details, constraints),
                child: CustomPaint(
                  size: Size(constraints.maxWidth, constraints.maxHeight),
                  painter: _AnnotationPainter(
                    annotations: widget.page.annotations,
                    currentPaths: _currentPaths,
                    activeTool: _activeTool,
                    strokeColor: _parseColor(_selectedColorHex),
                    strokeWidth: _strokeWidth,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildToolbar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: PeerLinkColors.lightSurface,
        border: Border(bottom: BorderSide(color: PeerLinkColors.lightBorder)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Tool Selectors
          _buildToolButton(
            icon: Icons.border_color_rounded,
            tooltip: 'Highlighter',
            type: AnnotationType.highlighter,
            defaultWidth: 14.0,
            defaultColor: '#FFF59D',
          ),
          _buildToolButton(
            icon: Icons.edit_rounded,
            tooltip: 'Freehand Pen',
            type: AnnotationType.ink,
            defaultWidth: 2.5,
            defaultColor: '#2563EB',
          ),
          _buildToolButton(
            icon: Icons.text_fields_rounded,
            tooltip: 'Text Note',
            type: AnnotationType.text,
            defaultWidth: 14.0,
            defaultColor: '#0F172A',
          ),
          _buildToolButton(
            icon: Icons.crop_square_rounded,
            tooltip: 'Shape',
            type: AnnotationType.shape,
            defaultWidth: 2.0,
            defaultColor: '#DC2626',
          ),
          _buildToolButton(
            icon: Icons.draw_rounded,
            tooltip: 'Signature',
            type: AnnotationType.signature,
            defaultWidth: 2.0,
            defaultColor: '#1E293B',
          ),

          const SizedBox(width: 8),
          Container(width: 1, height: 24, color: PeerLinkColors.lightBorder),
          const SizedBox(width: 8),

          // Color Palette Swatches
          ...(_activeTool == AnnotationType.highlighter ? _highlighterColors : _inkColors).map((c) {
            final isSelected = _selectedColorHex == c;
            return GestureDetector(
              onTap: () => setState(() => _selectedColorHex = c),
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: _parseColor(c),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? PeerLinkColors.primaryBlue : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
            );
          }),

          const SizedBox(width: 8),
          Container(width: 1, height: 24, color: PeerLinkColors.lightBorder),
          const SizedBox(width: 8),

          // Undo / Redo / Clear
          IconButton(
            icon: const Icon(Icons.undo_rounded, size: 18),
            tooltip: 'Undo',
            onPressed: widget.page.annotations.isNotEmpty ? _undo : null,
          ),
          IconButton(
            icon: const Icon(Icons.redo_rounded, size: 18),
            tooltip: 'Redo',
            onPressed: _redoHistory.isNotEmpty ? _redo : null,
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_rounded, size: 18, color: PeerLinkColors.dangerRed),
            tooltip: 'Clear Page Annotations',
            onPressed: widget.page.annotations.isNotEmpty ? _clearAll : null,
          ),
        ],
      ),
    );
  }

  Widget _buildToolButton({
    required IconData icon,
    required String tooltip,
    required AnnotationType type,
    required double defaultWidth,
    required String defaultColor,
  }) {
    final isSelected = _activeTool == type;
    return InkWell(
      onTap: () {
        setState(() {
          _activeTool = type;
          _strokeWidth = defaultWidth;
          _selectedColorHex = defaultColor;
        });
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: isSelected ? PeerLinkColors.primaryBlueLight : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected ? PeerLinkColors.primaryBlue : Colors.transparent,
          ),
        ),
        child: Icon(
          icon,
          size: 18,
          color: isSelected ? PeerLinkColors.primaryBlue : PeerLinkColors.lightTextSecondary,
        ),
      ),
    );
  }

  void _onPanStart(DragStartDetails details, BoxConstraints constraints) {
    final x = (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
    final y = (details.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0);
    setState(() {
      _currentPaths.clear();
      _currentPaths.add([Point2D(x, y)]);
    });
  }

  void _onPanUpdate(DragUpdateDetails details, BoxConstraints constraints) {
    final x = (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
    final y = (details.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0);
    setState(() {
      if (_currentPaths.isNotEmpty) {
        _currentPaths.last.add(Point2D(x, y));
      }
    });
  }

  void _onPanEnd(DragEndDetails details, BoxConstraints constraints) {
    if (_currentPaths.isEmpty || _currentPaths.first.isEmpty) return;

    final points = List<Point2D>.from(_currentPaths.first);
    final id = 'annot_${DateTime.now().millisecondsSinceEpoch}';

    AnnotationItem? newItem;

    switch (_activeTool) {
      case AnnotationType.highlighter:
        newItem = HighlighterStroke(
          id: id,
          pageIndex: widget.page.index,
          points: points,
          strokeWidth: _strokeWidth,
          colorHex: _selectedColorHex,
          opacity: 0.40,
        );
        break;

      case AnnotationType.ink:
        newItem = InkStroke(
          id: id,
          pageIndex: widget.page.index,
          points: points,
          strokeWidth: _strokeWidth,
          colorHex: _selectedColorHex,
        );
        break;

      case AnnotationType.shape:
        final start = points.first;
        final end = points.last;
        newItem = ShapeAnnotation(
          id: id,
          pageIndex: widget.page.index,
          shapeType: _selectedShape,
          startPoint: start,
          endPoint: end,
          strokeWidth: 2.0,
          colorHex: _selectedColorHex,
        );
        break;

      case AnnotationType.text:
        final start = points.first;
        newItem = TextAnnotation(
          id: id,
          pageIndex: widget.page.index,
          box: NormalizedRect(left: start.x, top: start.y, width: 0.30, height: 0.05),
          text: 'Note',
          colorHex: _selectedColorHex,
        );
        break;

      case AnnotationType.signature:
        final start = points.first;
        newItem = SignatureStamp(
          id: id,
          pageIndex: widget.page.index,
          box: NormalizedRect(left: start.x, top: start.y, width: 0.25, height: 0.08),
          signerName: 'Verified User',
          dateIso: DateTime.now().toIso8601String().substring(0, 10),
          strokePaths: [_currentPaths.first],
        );
        break;
    }

    if (newItem != null) {
      setState(() {
        widget.page.addAnnotation(newItem!);
        _undoHistory.add(newItem);
        _redoHistory.clear();
        _currentPaths.clear();
      });
      widget.onAnnotationsChanged?.call();
    }
  }

  void _undo() {
    if (widget.page.annotations.isEmpty) return;
    setState(() {
      final removed = widget.page.annotations.removeLast();
      _redoHistory.add(removed);
    });
    widget.onAnnotationsChanged?.call();
  }

  void _redo() {
    if (_redoHistory.isEmpty) return;
    setState(() {
      final restored = _redoHistory.removeLast();
      widget.page.addAnnotation(restored);
    });
    widget.onAnnotationsChanged?.call();
  }

  void _clearAll() {
    setState(() {
      _undoHistory.addAll(widget.page.annotations);
      widget.page.clearAnnotations();
      _currentPaths.clear();
    });
    widget.onAnnotationsChanged?.call();
  }

  Color _parseColor(String hex) {
    try {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return PeerLinkColors.primaryBlue;
    }
  }
}

class _AnnotationPainter extends CustomPainter {
  final List<AnnotationItem> annotations;
  final List<List<Point2D>> currentPaths;
  final AnnotationType activeTool;
  final Color strokeColor;
  final double strokeWidth;

  _AnnotationPainter({
    required this.annotations,
    required this.currentPaths,
    required this.activeTool,
    required this.strokeColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Paint stored annotations
    for (final annot in annotations) {
      if (annot is HighlighterStroke) {
        _drawStroke(canvas, size, annot.points, _parseColor(annot.colorHex).withValues(alpha: annot.opacity), annot.strokeWidth);
      } else if (annot is InkStroke) {
        _drawStroke(canvas, size, annot.points, _parseColor(annot.colorHex), annot.strokeWidth);
      } else if (annot is ShapeAnnotation) {
        _drawShape(canvas, size, annot);
      } else if (annot is TextAnnotation) {
        _drawText(canvas, size, annot);
      } else if (annot is SignatureStamp) {
        _drawSignature(canvas, size, annot);
      }
    }

    // 2. Paint active gesture stroke
    for (final path in currentPaths) {
      if (path.length > 1) {
        final color = activeTool == AnnotationType.highlighter ? strokeColor.withValues(alpha: 0.40) : strokeColor;
        _drawStroke(canvas, size, path, color, strokeWidth);
      }
    }
  }

  void _drawStroke(Canvas canvas, Size size, List<Point2D> points, Color color, double width) {
    if (points.length < 2) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final path = Path();
    path.moveTo(points.first.x * size.width, points.first.y * size.height);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].x * size.width, points[i].y * size.height);
    }
    canvas.drawPath(path, paint);
  }

  void _drawShape(Canvas canvas, Size size, ShapeAnnotation shape) {
    final paint = Paint()
      ..color = _parseColor(shape.colorHex)
      ..strokeWidth = shape.strokeWidth
      ..style = shape.isFilled ? PaintingStyle.fill : PaintingStyle.stroke;

    final x1 = shape.startPoint.x * size.width;
    final y1 = shape.startPoint.y * size.height;
    final x2 = shape.endPoint.x * size.width;
    final y2 = shape.endPoint.y * size.height;

    if (shape.shapeType == ShapeType.rectangle) {
      canvas.drawRect(Rect.fromPoints(Offset(x1, y1), Offset(x2, y2)), paint);
    } else if (shape.shapeType == ShapeType.ellipse) {
      canvas.drawOval(Rect.fromPoints(Offset(x1, y1), Offset(x2, y2)), paint);
    } else {
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
    }
  }

  void _drawText(Canvas canvas, Size size, TextAnnotation text) {
    final rect = Rect.fromLTWH(
      text.box.left * size.width,
      text.box.top * size.height,
      text.box.width * size.width,
      text.box.height * size.height,
    );

    final bgPaint = Paint()..color = const Color(0xFFFEF3C7);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)), bgPaint);

    final textPainter = TextPainter(
      text: TextSpan(
        text: text.text,
        style: TextStyle(
          color: _parseColor(text.colorHex),
          fontSize: text.fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout(maxWidth: rect.width);
    textPainter.paint(canvas, Offset(rect.left + 4, rect.top + 2));
  }

  void _drawSignature(Canvas canvas, Size size, SignatureStamp sig) {
    final rect = Rect.fromLTWH(
      sig.box.left * size.width,
      sig.box.top * size.height,
      sig.box.width * size.width,
      sig.box.height * size.height,
    );

    final borderPaint = Paint()
      ..color = const Color(0xFF10B981)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)), borderPaint);

    for (final path in sig.strokePaths) {
      _drawStroke(canvas, size, path, const Color(0xFF10B981), 2.0);
    }
  }

  Color _parseColor(String hex) {
    try {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return PeerLinkColors.primaryBlue;
    }
  }

  @override
  bool shouldRepaint(covariant _AnnotationPainter oldDelegate) => true;
}
