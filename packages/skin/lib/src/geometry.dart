/// Minimal geometry in logical pixels, independent of Flutter.
class SRect {
  const SRect(this.left, this.top, this.width, this.height);
  static const zero = SRect(0, 0, 0, 0);

  final double left, top, width, height;
  double get right => left + width;
  double get bottom => top + height;

  SRect deflate(SInsets i) => SRect(
    left + i.left,
    top + i.top,
    (width - i.left - i.right).clamp(0, double.infinity),
    (height - i.top - i.bottom).clamp(0, double.infinity),
  );

  @override
  bool operator ==(Object other) =>
      other is SRect &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height;
  @override
  int get hashCode => Object.hash(left, top, width, height);
  @override
  String toString() =>
      'SRect(${left.toStringAsFixed(1)}, ${top.toStringAsFixed(1)}, '
      '${width.toStringAsFixed(1)} × ${height.toStringAsFixed(1)})';
}

class SInsets {
  const SInsets(this.left, this.top, this.right, this.bottom);
  const SInsets.all(double v) : this(v, v, v, v);
  static const zero = SInsets.all(0);
  final double left, top, right, bottom;

  SInsets operator +(SInsets o) =>
      SInsets(left + o.left, top + o.top, right + o.right, bottom + o.bottom);

  /// Each side the larger of the two.
  SInsets max(SInsets o) => SInsets(
    left > o.left ? left : o.left,
    top > o.top ? top : o.top,
    right > o.right ? right : o.right,
    bottom > o.bottom ? bottom : o.bottom,
  );
}
