/// The state of a one-line segment display, as a model produces it and a
/// renderer draws it. Pure data: the number formatting is the model's.
library;

/// One character position of a segment LCD, with its punctuation segments.
class SegmentCell {
  const SegmentCell(this.char, {this.point = false, this.comma = false});

  /// A digit, '-', ' ', or a letter the segments can form (E, r, o, P, …).
  final String char;
  final bool point;
  final bool comma;

  static const blank = SegmentCell(' ');

  @override
  bool operator ==(Object other) =>
      other is SegmentCell &&
      other.char == char &&
      other.point == point &&
      other.comma == comma;

  @override
  int get hashCode => Object.hash(char, point, comma);
}

/// Abstract state of a one-line display: a sign, character cells,
/// annunciators. Produced by a model, drawn by a renderer — either as LCD
/// segments (faithful mode) or as text (readable mode).
class SegmentDisplay {
  const SegmentDisplay({
    required this.negative,
    required this.cells,
    this.annunciators = const {},
    this.blinking = false,
    this.exponentAt,
  });

  final bool negative;
  final List<SegmentCell> cells;
  final Set<String> annunciators;
  final bool blinking;

  /// Index of the exponent-sign cell when an exponent is shown (the exponent
  /// digits follow it); null for plain numbers and messages.
  final int? exponentAt;

  bool get exponentShown => exponentAt != null;

  /// Text rendering: optional '-', then every cell with its punctuation,
  /// trailing blanks removed. E.g. `-1,234.5678`, `1.2346   05`.
  String get text => _render(cells, negative).trimRight();

  /// Sign, digits and punctuation of the mantissa, without the exponent.
  String get mantissaText =>
      _render(cells.sublist(0, exponentAt ?? cells.length), negative).trim();

  /// The exponent as a signed integer, or null.
  int? get exponentValue {
    final at = exponentAt;
    if (at == null) return null;
    final digits = cells.sublist(at + 1).map((c) => c.char).join().trim();
    final v = digits.isEmpty ? 0 : int.parse(digits);
    return cells[at].char == '-' ? -v : v;
  }

  static String _render(List<SegmentCell> cells, bool negative) {
    final b = StringBuffer(negative ? '-' : '');
    for (final c in cells) {
      b.write(c.char);
      if (c.comma) b.write(',');
      if (c.point) b.write('.');
    }
    return b.toString();
  }

  SegmentDisplay withAnnunciators(Set<String> a, {bool? blinking}) =>
      SegmentDisplay(
        negative: negative,
        cells: cells,
        annunciators: a,
        blinking: blinking ?? this.blinking,
        exponentAt: exponentAt,
      );

  @override
  String toString() => text;
}
