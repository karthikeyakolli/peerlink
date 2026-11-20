import 'dart:math' as math;

/// A 2D point with normalized coordinates (0.0 to 1.0) or pixel coordinates.
class Point2D {
  final double x;
  final double y;

  const Point2D(this.x, this.y);

  Point2D copyWith({double? x, double? y}) {
    return Point2D(x ?? this.x, y ?? this.y);
  }

  Point2D clamp({double minX = 0.0, double maxX = 1.0, double minY = 0.0, double maxY = 1.0}) {
    return Point2D(
      x.clamp(minX, maxX),
      y.clamp(minY, maxY),
    );
  }

  double distanceTo(Point2D other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  factory Point2D.fromJson(Map<String, dynamic> json) {
    return Point2D(
      (json['x'] as num).toDouble(),
      (json['y'] as num).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Point2D && runtimeType == other.runtimeType && (x - other.x).abs() < 1e-6 && (y - other.y).abs() < 1e-6;

  @override
  int get hashCode => Object.hash(x.roundToDouble(), y.roundToDouble());

  @override
  String toString() => 'Point2D(${x.toStringAsFixed(4)}, ${y.toStringAsFixed(4)})';
}

/// A 4-vertex quadrilateral with normalized coordinates [0.0..1.0].
/// Vertices are ordered clockwise: Top-Left, Top-Right, Bottom-Right, Bottom-Left.
class NormalizedQuad {
  final Point2D topLeft;
  final Point2D topRight;
  final Point2D bottomRight;
  final Point2D bottomLeft;

  const NormalizedQuad({
    required this.topLeft,
    required this.topRight,
    required this.bottomRight,
    required this.bottomLeft,
  });

  /// Default full bounds with 5% margin inside image frame.
  factory NormalizedQuad.defaultBounds() {
    return const NormalizedQuad(
      topLeft: Point2D(0.05, 0.05),
      topRight: Point2D(0.95, 0.05),
      bottomRight: Point2D(0.95, 0.95),
      bottomLeft: Point2D(0.05, 0.95),
    );
  }

  /// Exact 100% full-frame quad.
  factory NormalizedQuad.fullFrame() {
    return const NormalizedQuad(
      topLeft: Point2D(0.0, 0.0),
      topRight: Point2D(1.0, 0.0),
      bottomRight: Point2D(1.0, 1.0),
      bottomLeft: Point2D(0.0, 1.0),
    );
  }

  List<Point2D> get vertices => [topLeft, topRight, bottomRight, bottomLeft];

  NormalizedQuad copyWith({
    Point2D? topLeft,
    Point2D? topRight,
    Point2D? bottomRight,
    Point2D? bottomLeft,
  }) {
    return NormalizedQuad(
      topLeft: topLeft ?? this.topLeft,
      topRight: topRight ?? this.topRight,
      bottomRight: bottomRight ?? this.bottomRight,
      bottomLeft: bottomLeft ?? this.bottomLeft,
    );
  }

  /// Clamps all vertices within [0.0..1.0].
  NormalizedQuad clamped() {
    return NormalizedQuad(
      topLeft: topLeft.clamp(),
      topRight: topRight.clamp(),
      bottomRight: bottomRight.clamp(),
      bottomLeft: bottomLeft.clamp(),
    );
  }

  /// Calculates the area of the quadrilateral using the Shoelace formula (Gauss's area formula).
  double get area {
    final v = vertices;
    double sum = 0.0;
    for (int i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      sum += (v[i].x * v[j].y) - (v[j].x * v[i].y);
    }
    return 0.5 * sum.abs();
  }

  /// Checks whether the quadrilateral is strictly convex (interior angles < 180°).
  /// Computes cross product z-components of consecutive edges; all must share the same sign.
  bool get isConvex {
    final v = vertices;
    bool? positive;
    for (int i = 0; i < 4; i++) {
      final p0 = v[i];
      final p1 = v[(i + 1) % 4];
      final p2 = v[(i + 2) % 4];

      final dx1 = p1.x - p0.x;
      final dy1 = p1.y - p0.y;
      final dx2 = p2.x - p1.x;
      final dy2 = p2.y - p1.y;

      final cross = (dx1 * dy2) - (dy1 * dx2);
      if (cross.abs() < 1e-7) return false; // Collinear points

      final isPos = cross > 0;
      if (positive == null) {
        positive = isPos;
      } else if (positive != isPos) {
        return false; // Sign change indicates non-convex or self-intersecting
      }
    }
    return true;
  }

  /// Checks whether diagonals cross cleanly (prevents self-intersecting "bowtie" polygons).
  bool get hasBowtie {
    return !_linesIntersect(topLeft, bottomRight, topRight, bottomLeft);
  }

  /// Determines if two line segments (p1-p2 and p3-p4) intersect.
  static bool _linesIntersect(Point2D p1, Point2D p2, Point2D p3, Point2D p4) {
    double ccw(Point2D a, Point2D b, Point2D c) {
      return (c.y - a.y) * (b.x - a.x) - (b.y - a.y) * (c.x - a.x);
    }

    final d1 = ccw(p1, p2, p3);
    final d2 = ccw(p1, p2, p4);
    final d3 = ccw(p3, p4, p1);
    final d4 = ccw(p3, p4, p2);

    return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
        ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0));
  }

  /// Overall document validity: must be convex, non-bowtie, and occupy reasonable area.
  bool isValidDocumentQuad({double minArea = 0.05, double maxArea = 1.01}) {
    if (!isConvex || hasBowtie) return false;
    final a = area;
    return a >= minArea && a <= maxArea;
  }

  Map<String, dynamic> toJson() => {
        'topLeft': topLeft.toJson(),
        'topRight': topRight.toJson(),
        'bottomRight': bottomRight.toJson(),
        'bottomLeft': bottomLeft.toJson(),
      };

  factory NormalizedQuad.fromJson(Map<String, dynamic> json) {
    return NormalizedQuad(
      topLeft: Point2D.fromJson(json['topLeft'] as Map<String, dynamic>),
      topRight: Point2D.fromJson(json['topRight'] as Map<String, dynamic>),
      bottomRight: Point2D.fromJson(json['bottomRight'] as Map<String, dynamic>),
      bottomLeft: Point2D.fromJson(json['bottomLeft'] as Map<String, dynamic>),
    );
  }
}
