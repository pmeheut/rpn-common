import 'package:flutter/widgets.dart';
import 'package:skin/skin.dart' show SegmentCell, SegmentDisplay;

/// Segments of a seven-segment character: a (top), b (top right),
/// c (bottom right), d (bottom), e (bottom left), f (top left), g (middle).
const Map<String, String> sevenSegments = {
  '0': 'abcdef', '1': 'bc', '2': 'abdeg', '3': 'abcdg', '4': 'bcfg', //
  '5': 'acdfg', '6': 'acdefg', '7': 'abc', '8': 'abcdefg', '9': 'abcdfg',
  '-': 'g', ' ': '', 'A': 'abcefg', 'b': 'cdefg', 'C': 'adef', 'c': 'deg',
  'd': 'bcdeg', 'E': 'adefg', 'e': 'abdefg', 'F': 'aefg', 'G': 'acdef',
  'g': 'abcdfg', 'H': 'bcefg', 'h': 'cefg', 'i': 'c', 'I': 'bc', 'J': 'bcde',
  'L': 'def', 'n': 'ceg', 'o': 'cdeg', 'O': 'abcdef', 'P': 'abefg',
  'r': 'eg', 'S': 'acdfg', 't': 'defg', 'u': 'cde', 'U': 'bcdef',
  'y': 'bcdfg', 'Y': 'bcdfg', 'p': 'abefg', 'R': 'eg',
};

/// Colours of a segment LCD.
class LcdColors {
  const LcdColors({
    this.background = const Color(0xFFB8BFA8),
    this.ink = const Color(0xFF1C2018),
    this.ghost = const Color(0x0F000000),
  });
  final Color background, ink;

  /// Unlit segments, faintly visible as on a real LCD; transparent to hide.
  final Color ghost;
}

/// The faithful one-line display: a sign position, seven-segment cells with
/// point and comma, and the annunciators below.
class SegmentLcd extends StatelessWidget {
  const SegmentLcd(
    this.display, {
    super.key,
    this.colors = const LcdColors(),
    this.annunciatorNames = const ['USER', 'f', 'g', 'RAD', 'GRAD', 'PRGM'],
  });

  final SegmentDisplay display;
  final LcdColors colors;

  /// The annunciator slots, left to right; those present in the display's
  /// annunciators are lit.
  final List<String> annunciatorNames;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _LcdPainter(
        display,
        colors,
        annunciatorNames,
        // The app's font, which a painter does not inherit.
        DefaultTextStyle.of(context).style.fontFamily,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _LcdPainter extends CustomPainter {
  _LcdPainter(this.d, this.c, this.names, this.family);
  final SegmentDisplay d;
  final LcdColors c;
  final List<String> names;
  final String? family;

  static const cellCount = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height * 0.08),
    );
    canvas.drawRRect(bg, Paint()..color = c.background);

    // Digits take the top 72 %, annunciators the bottom strip.
    final cells = d.cells.length > cellCount ? d.cells.length : cellCount;
    final margin = size.width * 0.04;
    final digitsH = size.height * 0.62;
    // Cell width from the height (aspect of a Voyager digit), capped by width.
    final avail = size.width - 2 * margin;
    var cw = digitsH * 0.62;
    final signW = cw * 0.7;
    if (signW + cells * cw > avail) cw = avail / (cells + 0.7);
    final ch = cw / 0.62;
    final total = cw * 0.7 + cells * cw;
    final left = (size.width - total) / 2;
    final top = size.height * 0.08 + (digitsH - ch) / 2;

    final on = Paint()..color = c.ink;
    final off = Paint()..color = c.ghost;

    // Sign: a minus segment in the narrow first position.
    _segment(
      canvas,
      'g',
      Rect.fromLTWH(left, top, cw * 0.7, ch),
      d.negative ? on : off,
      signOnly: true,
    );

    for (var i = 0; i < cells; i++) {
      final cell = i < d.cells.length ? d.cells[i] : SegmentCell.blank;
      final r = Rect.fromLTWH(left + cw * 0.7 + i * cw, top, cw, ch);
      final lit = sevenSegments[cell.char] ?? '';
      for (final s in 'abcdefg'.split('')) {
        _segment(canvas, s, r, lit.contains(s) ? on : off);
      }
      // Point and comma sit at the bottom right of the cell.
      final dot = Rect.fromCenter(
        center: Offset(r.right - cw * 0.06, r.bottom - ch * 0.06),
        width: cw * 0.13,
        height: cw * 0.13,
      );
      canvas.drawRect(dot, cell.point || cell.comma ? on : off);
      final tail = Path()
        ..moveTo(dot.left + dot.width * 0.3, dot.bottom)
        ..lineTo(dot.right, dot.bottom)
        ..lineTo(dot.left - dot.width * 0.2, dot.bottom + ch * 0.12)
        ..close();
      canvas.drawPath(tail, cell.comma ? on : off);
    }

    // Annunciators.
    final annTop = size.height * 0.74;
    final fs = size.height * 0.13;
    final slot = total / names.length;
    for (var i = 0; i < names.length; i++) {
      final lit = d.annunciators.contains(names[i]);
      final tp = TextPainter(
        text: TextSpan(
          text: names[i],
          style: TextStyle(
            fontFamily: family,
            color: lit ? c.ink : c.ghost,
            fontSize: fs,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(left + slot * i + (slot - tp.width) / 2, annTop));
    }
  }

  /// Draws segment [s] of a character in [r] (slanted slightly, as on the
  /// Voyager LCD).
  void _segment(
    Canvas canvas,
    String s,
    Rect r,
    Paint p, {
    bool signOnly = false,
  }) {
    final w = r.width * (signOnly ? 0.75 : 0.72);
    final h = r.height * 0.86;
    final x0 = r.left + r.width * 0.08, y0 = r.top + r.height * 0.07;
    final t = w * 0.15; // thickness
    const slant = 0.08; // horizontal shift per unit of height
    Offset pt(double x, double y) => Offset(x0 + x + (h - y) * slant, y0 + y);
    Path bar(Offset a, Offset b, bool horizontal) {
      final path = Path();
      if (horizontal) {
        path
          ..moveTo(a.dx, a.dy)
          ..lineTo(a.dx + t / 2, a.dy - t / 2)
          ..lineTo(b.dx - t / 2, b.dy - t / 2)
          ..lineTo(b.dx, b.dy)
          ..lineTo(b.dx - t / 2, b.dy + t / 2)
          ..lineTo(a.dx + t / 2, a.dy + t / 2)
          ..close();
      } else {
        path
          ..moveTo(a.dx, a.dy)
          ..lineTo(a.dx + t / 2, a.dy + t / 2)
          ..lineTo(b.dx + t / 2, b.dy - t / 2)
          ..lineTo(b.dx, b.dy)
          ..lineTo(b.dx - t / 2, b.dy - t / 2)
          ..lineTo(a.dx - t / 2, a.dy + t / 2)
          ..close();
      }
      return path;
    }

    const gap = 0.6;
    final g = t * gap;
    final mid = h / 2;
    final path = switch (s) {
      'a' => bar(pt(g, 0), pt(w - g, 0), true),
      'g' => bar(pt(g, mid), pt(w - g, mid), true),
      'd' => bar(pt(g, h), pt(w - g, h), true),
      'f' => bar(pt(0, g), pt(0, mid - g), false),
      'b' => bar(pt(w, g), pt(w, mid - g), false),
      'e' => bar(pt(0, mid + g), pt(0, h - g), false),
      'c' => bar(pt(w, mid + g), pt(w, h - g), false),
      _ => Path(),
    };
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_LcdPainter old) =>
      old.d != d || old.c != c || old.family != family;
}
