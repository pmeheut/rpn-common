import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:skin/skin.dart';

import '../skin_renderer.dart' show KeyLegend;
import 'label_sizes.dart';

/// Width of [text] drawn at [fontSize] in the labels' font.
typedef MeasureText = double Function(String text, double fontSize);

/// Where one key's label above is drawn: the text (f, and g when the style
/// draws it above too), the box it is fitted into (shrunk only if wider),
/// and its font size before fitting. Coordinates are the screen's.
class AboveLabel {
  const AboveLabel({
    required this.keyId,
    required this.f,
    required this.g,
    required this.box,
    required this.fontSize,
    this.bracketed = false,
  });
  final String keyId, f, g;
  final Rect box;
  final double fontSize;

  /// Under a bracket heading: [f] has lost the heading's word, and the
  /// text is set tight (line height 1) in the lower half of the strip.
  final bool bracketed;

  /// f and g as one line, as drawn and measured.
  String get text => [if (f.isNotEmpty) f, if (g.isNotEmpty) g].join('   ');
}

/// A bracket heading ([LabelBracket]) as drawn: [text] centred in [band]
/// (the upper half of the strip over the run), with a line on each side
/// and ticks down at the ends; [color] is the first key's f colour.
class BracketHeading {
  const BracketHeading({
    required this.text,
    required this.band,
    required this.fontSize,
    required this.color,
    required this.keys,
  });
  final String text;
  final Rect band;
  final double fontSize;
  final int color;
  final List<String> keys;
}

/// The labels above the keys of [r], and the bracket headings, for the
/// model's [legends]. Brackets, label spans and even labels are the skin's;
/// [measure] gives text widths (needed for keys with a `labelSpan` and for
/// keyboards with `evenLabels`).
///
/// [SkinView] draws from this and [drawnLabelProblems] checks it, so what
/// is checked is what is drawn.
({Map<String, AboveLabel> labels, List<BracketHeading> headings})
layoutAboveLabels(
  ResolvedSkin r,
  Skin skin,
  Map<String, KeyLegend> legends,
  MeasureText measure,
) {
  final labels = <String, AboveLabel>{};
  final headings = <BracketHeading>[];
  final byId = {for (final k in r.keys) k.id: k};

  AboveLabel? plain(ResolvedKey k) {
    final l = legends[k.id];
    if (l == null || k.label.height < 1) return null;
    final st = skin.styleOf(k.id);
    final g = st.gAbove ? l.g : '';
    if (l.f.isEmpty && g.isEmpty) return null;
    return AboveLabel(
      keyId: k.id,
      f: l.f,
      g: g,
      box: _rect(k.label),
      fontSize: keyFontSizes(k, st).f,
    );
  }

  for (final k in r.keys) {
    if (plain(k) case final a?) labels[k.id] = a;
  }

  // Brackets: every key of the run must carry the heading's word.
  final done = <String>{};
  for (final k in r.keys) {
    final def = skin.keyboards[k.keyboard];
    if (def == null || !done.add(k.keyboard)) continue;
    for (final b in def.brackets) {
      final a = byId[b.first], z = byId[b.last];
      if (a == null || z == null || a.keyboard != z.keyboard) continue;
      final run = [
        for (final x in r.keys)
          if (x.keyboard == a.keyboard &&
              (x.label.top - a.label.top).abs() < 0.5 &&
              x.cell.left >= a.cell.left - 0.5 &&
              x.cell.left + x.cell.width <= z.cell.left + z.cell.width + 0.5)
            x,
      ]..sort((p, q) => p.cell.left.compareTo(q.cell.left));
      String? rest(ResolvedKey x) {
        final f = legends[x.id]?.f ?? '';
        if (f == b.text) return '';
        if (f.startsWith('${b.text} ')) return f.substring(b.text.length + 1);
        return null;
      }

      // A model whose keys lack the word gets no bracket; where brackets
      // overlap, the first that applies wins (12C 32-36, then 15C 32-35).
      if (run.isEmpty ||
          run.any((x) => rest(x) == null || labels[x.id]?.bracketed == true)) {
        continue;
      }
      final h = a.label.height;
      final half = h / 2;
      double? font;
      for (final x in run) {
        final base = labels[x.id] ?? plain(x);
        // 0.85 of the half, for a gap between the heading and the parts,
        // but the gap gives way before the family floor (0.20 F).
        final floor =
            (familyShiftedCap.front + 0.01) * x.unitFace / legendCapHeight;
        final size = math.min(
          keyFontSizes(x, skin.styleOf(x.id)).f,
          math.min(half, math.max(half * 0.85, floor)),
        );
        font = math.min(font ?? size, size);
        labels[x.id] = AboveLabel(
          keyId: x.id,
          f: rest(x)!,
          g: base?.g ?? '',
          box: Rect.fromLTWH(
            x.label.left,
            x.label.top + half,
            x.label.width,
            h - half,
          ),
          fontSize: size,
          bracketed: true,
        );
      }
      headings.add(
        BracketHeading(
          text: b.text,
          band: Rect.fromLTWH(
            a.cell.left,
            a.label.top,
            z.cell.left + z.cell.width - a.cell.left,
            half,
          ),
          fontSize: font!,
          color: skin.styleOf(a.id).legendF,
          keys: [for (final x in run) x.id],
        ),
      );
    }
  }

  // Label spans: grow into the free part of the neighbours' strips. Two
  // neighbours that both span share the room between them.
  final grown = <String, AboveLabel>{};
  for (final k in r.keys) {
    final span = skin.keys[k.id]?.labelSpan;
    final mine = labels[k.id];
    if (span == null || span <= 1 || mine == null || mine.bracketed) continue;
    // Rule 2 sizes each label from its own room (below): no spans.
    if (skin.keyboards[k.keyboard]?.labelRule == 2) continue;
    final box = mine.box;
    final cx = box.center.dx;
    final gap = mine.fontSize * 0.3;
    var left = cx - span * box.width / 2;
    var right = cx + span * box.width / 2;
    for (final n in r.keys) {
      if (n.id == k.id || n.keyboard != k.keyboard) continue;
      final o = labels[n.id];
      final nb = o?.box ?? _rect(n.label);
      if (o == null || nb.bottom <= box.top || nb.top >= box.bottom) continue;
      final dist = (nb.center.dx - cx).abs();
      final need = measure(o.text, o.fontSize) / 2;
      final own = nb.width / 2 - 1;
      final spans = (skin.keys[n.id]?.labelSpan ?? 1) > 1 && !o.bracketed;
      final half = math.min(
        need,
        spans ? math.max(own, (dist - gap) / 2) : own,
      );
      if (nb.center.dx < cx) {
        left = math.max(left, nb.center.dx + half + gap);
      } else {
        right = math.min(right, nb.center.dx - half - gap);
      }
    }
    // Into the margin around the keyboard if need be, but never off the
    // screen: a gap from its safe edges.
    final safe = r.screen.safeArea;
    final edgeL = safe.left + gap;
    final edgeR = r.screen.width - safe.right - gap;
    final atLeft = left < edgeL, atRight = right > edgeR;
    left = math.max(left, edgeL);
    right = math.min(right, edgeR);
    // A bracket heading beside the key is in the way too.
    for (final h in headings) {
      if (h.band.bottom <= box.top || h.band.top >= box.bottom) continue;
      if (h.band.right <= cx) left = math.max(left, h.band.right + gap);
      if (h.band.left >= cx) right = math.min(right, h.band.left - gap);
    }
    final halfW = math.max(box.width / 2, math.min(cx - left, right - cx));
    var grownBox = Rect.fromLTWH(cx - halfW, box.top, 2 * halfW, box.height);
    // Near the screen's edge, where the centred box is too small for the
    // word, the box moves inwards just as far as the word needs.
    if (atLeft != atRight) {
      final need = measure(mine.text, mine.fontSize) + 2;
      final w = math.max(
        box.width,
        math.min(right - left, math.max(2 * halfW, need)),
      );
      final l = (cx - w / 2).clamp(left, math.max(left, right - w)).toDouble();
      grownBox = Rect.fromLTWH(l, box.top, w, box.height);
    }
    grown[k.id] = AboveLabel(
      keyId: k.id,
      f: mine.f,
      g: mine.g,
      box: grownBox,
      fontSize: mine.fontSize,
    );
  }
  labels.addAll(grown);

  // Rule 2 (the keyboard's labelRule): each label is as
  // large as its size allows, but no more than half a cap wider than its
  // key face and half a cap from its neighbours' ink; a word that does not
  // fit is drawn smaller. Centred on the key, never shrunk by the box.
  bool v2(ResolvedKey k) => skin.keyboards[k.keyboard]?.labelRule == 2;
  final unitW = <String, double>{};
  final own = <String, double>{};
  for (final a in labels.values) {
    final k = byId[a.keyId]!;
    if (!v2(k) || a.bracketed || a.fontSize <= 0) continue;
    final t = measure(a.text, a.fontSize) / a.fontSize;
    unitW[a.keyId] = t;
    own[a.keyId] = t <= 0
        ? a.fontSize
        : math.min(
            a.fontSize,
            (k.face.width - 2) / math.max(t - 0.5 * legendCapHeight, 1e-6),
          );
  }
  if (own.isNotEmpty) {
    // Ink of the others in each strip row: fixed bracketed parts and
    // headings, and the rule-2 labels at their own size.
    final rowInk = <String, List<(String?, double, double)>>{};
    String rowOf(ResolvedKey k) => '${k.keyboard}:${k.label.top.round()}';
    for (final a in labels.values) {
      final k = byId[a.keyId]!;
      final double w;
      if (own[a.keyId] case final z?) {
        w = unitW[a.keyId]! * z;
      } else {
        w = math.min(measure(a.text, a.fontSize), a.box.width - 2);
      }
      final cx = own.containsKey(a.keyId)
          ? k.face.left + k.face.width / 2
          : a.box.center.dx;
      rowInk.putIfAbsent(rowOf(k), () => []).add((
        a.keyId,
        cx - w / 2,
        cx + w / 2,
      ));
    }
    for (final h in headings) {
      final k = byId[h.keys.first]!;
      rowInk.putIfAbsent(rowOf(k), () => []).add((
        null,
        h.band.left,
        h.band.right,
      ));
    }
    final room = <String, double>{};
    for (final e in own.entries) {
      final k = byId[e.key]!;
      final t = unitW[e.key]!;
      final cx = k.face.left + k.face.width / 2;
      var z = e.value;
      for (final (id, l, rr) in rowInk[rowOf(k)]!) {
        if (id == e.key) continue;
        // t z / 2 + c z / 2 <= distance to the other's near edge.
        final d = rr <= cx ? cx - rr : (l >= cx ? l - cx : 0.0);
        z = math.min(z, d / (t / 2 + 0.5 * legendCapHeight));
      }
      room[e.key] = math.max(z, 0);
    }
    for (final e in room.entries) {
      final a = labels[e.key]!;
      final k = byId[e.key]!;
      labels[e.key] = AboveLabel(
        keyId: a.keyId,
        f: a.f,
        g: a.g,
        box: Rect.fromCenter(
          center: Offset(k.face.left + k.face.width / 2, a.box.center.dy),
          width: math.max(unitW[e.key]! * e.value + 4, 1),
          height: a.box.height,
        ),
        fontSize: e.value,
      );
    }
  }

  // Even labels (the keyboard's evenLabels): one size for every label of
  // the keyboard, the smallest at which each fits its box, but never below
  // the family floor; a word that cannot fit even there shrinks alone.
  // Bracketed labels keep their own size (set to the half strip).
  final fitted = <String, double>{};
  for (final a in labels.values) {
    final k = byId[a.keyId]!;
    if (a.bracketed || skin.keyboards[k.keyboard]?.evenLabels != true) {
      continue;
    }
    var fit =
        a.fontSize *
        math.min(1.0, (a.box.width - 2) / measure(a.text, a.fontSize));
    // Rule 2: a word that cannot reach the floor is drawn smaller alone,
    // without pulling the others below it.
    if (v2(k)) {
      final m = mainLegendCap(k, skin, legends, measure);
      if (m != null) {
        fit = math.max(fit, familyLabelRule2.ofMain.min * m / legendCapHeight);
      }
    }
    fitted[k.keyboard] = math.min(fitted[k.keyboard] ?? fit, fit);
  }
  if (fitted.isNotEmpty) {
    for (final e in labels.entries.toList()) {
      final a = e.value;
      final k = byId[a.keyId]!;
      final even = fitted[k.keyboard];
      if (even == null || a.bracketed) continue;
      final m = v2(k) ? mainLegendCap(k, skin, legends, measure) : null;
      final floor = m != null
          ? familyLabelRule2.ofMain.min * m / legendCapHeight
          : familyShiftedCap.min * k.unitFace / legendCapHeight;
      labels[e.key] = AboveLabel(
        keyId: a.keyId,
        f: a.f,
        g: a.g,
        box: a.box,
        fontSize: math.min(a.fontSize, math.max(even, floor)),
      );
    }
  }
  return (labels: labels, headings: headings);
}

Rect _rect(SRect s) => Rect.fromLTWH(s.left, s.top, s.width, s.height);

/// The cap height of [k]'s main legend as drawn (after shrinking to fit
/// the face's width and the height the g line leaves), in pixels; null
/// for a key with none.
double? mainLegendCap(
  ResolvedKey k,
  Skin skin,
  Map<String, KeyLegend> legends,
  MeasureText measure,
) {
  final p = skin.keys[k.id]?.primary ?? legends[k.id]?.primary ?? '';
  if (p.trim().isEmpty) return null;
  final sizes = keyFontSizes(k, skin.styleOf(k.id));
  final size = p.characters.length > 3 ? sizes.long : sizes.primary;
  final w = measure(p, size);
  var fit = w <= 0 ? 1.0 : math.min(1.0, (k.face.width - 4) / w);
  // The height it gets: the face, less the g line on the face (as SkinView
  // draws them: the g line fitted to the width, 2 px under it).
  final st = skin.styleOf(k.id);
  final g = legends[k.id]?.g ?? '';
  var room = k.face.height;
  if (g.isNotEmpty && !st.gAbove) {
    final gw = measure(g, sizes.g);
    final gFit = gw <= 0 ? 1.0 : math.min(1.0, (k.face.width - 2) / gw);
    room -= sizes.g * gFit * legendLineHeight + 2;
  }
  if (size > 0) fit = math.min(fit, room / (size * legendLineHeight));
  return size * math.max(fit, 0) * legendCapHeight;
}
