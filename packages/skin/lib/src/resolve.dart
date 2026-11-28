import 'dart:math' as math;

import 'geometry.dart';
import 'screen.dart';
import 'skin_model.dart';

/// A key placed on the screen.
class ResolvedKey {
  const ResolvedKey({
    required this.id,
    required this.keyboard,
    required this.cell,
    required this.label,
    required this.face,
    required this.unitFace,
    required this.unitCell,
  });

  final String id;

  /// The keyboard (by name) this key belongs to.
  final String keyboard;

  /// The whole area of the key, f-label strip included: the touch target.
  final SRect cell;

  /// The f-label strip above the face.
  final SRect label;

  /// The key face.
  final SRect face;

  /// Face height of a one-row key of this keyboard: legend sizes are based
  /// on it, so a double-height ENTER does not get larger text.
  final double unitFace;

  /// Width of one grid column.
  final double unitCell;
}

/// A skin resolved for one screen: concrete rectangles in window coordinates.
class ResolvedSkin {
  ResolvedSkin(
    this.skin,
    this.screen,
    this.variant,
    this.area,
    this.regions,
    this.keys, [
    this.switches = const [],
  ]);

  final Skin skin;
  final ScreenInfo screen;
  final Variant variant;

  /// The usable area: window minus safe area minus the variant's padding.
  final SRect area;

  /// Named regions ("display", …).
  final Map<String, SRect> regions;
  final List<ResolvedKey> keys;

  /// The places of the layout's `switch` nodes, in layout order; which
  /// switch each shows depends on the model ([Skin.switchFor]).
  final List<(SwitchNode, SRect)> switches;

  /// The key under a point, or null.
  ResolvedKey? keyAt(double x, double y) {
    for (final k in keys) {
      final c = k.cell;
      if (x >= c.left && x < c.right && y >= c.top && y < c.bottom) return k;
    }
    return null;
  }
}

/// Lays [skin] out on [screen].
ResolvedSkin resolveSkin(Skin skin, ScreenInfo screen) {
  final v = skin.variantFor(screen);
  var area = SRect(
    0,
    0,
    screen.width,
    screen.height,
  ).deflate(screen.safeArea + v.padding);
  final ratio = v.maxWidthRatio;
  if (ratio != null && area.width > area.height * ratio) {
    final w = area.height * ratio;
    area = SRect(area.left + (area.width - w) / 2, area.top, w, area.height);
  }
  final regions = <String, SRect>{};
  final keys = <ResolvedKey>[];
  final sw = <(SwitchNode, SRect)>[];
  _place(v.root, area, regions, keys, sw, screen.hinge);
  return ResolvedSkin(skin, screen, v, area, regions, keys, sw);
}

void _place(
  LayoutNode n,
  SRect r,
  Map<String, SRect> regions,
  List<ResolvedKey> keys,
  List<(SwitchNode, SRect)> sw,
  SRect? hinge,
) {
  switch (n) {
    case RegionNode(:final id):
      regions[id] = r;
    case SpacerNode():
      break;
    case SwitchNode():
      sw.add((n, r));
    case KeyboardNode():
      _placeKeyboard(n, r, keys);
    case BoxNode():
      if (n.splitAtHinge && n.children.length == 2 && hinge != null) {
        if (_splitAtHinge(n, r, regions, keys, sw, hinge)) return;
      }
      _placeBox(n, r, regions, keys, sw, hinge);
  }
}

/// [b]'s first child before the hinge, the second after it; each is sized
/// in its half as if alone in a box (a keyboard at its natural size, at
/// the end of its half). False when the hinge does not cross the box.
bool _splitAtHinge(
  BoxNode b,
  SRect r,
  Map<String, SRect> regions,
  List<ResolvedKey> keys,
  List<(SwitchNode, SRect)> sw,
  SRect hinge,
) {
  final double start, end, lo, hi;
  if (b.horizontal) {
    (start, end, lo, hi) = (hinge.left, hinge.right, r.left, r.right);
  } else {
    (start, end, lo, hi) = (hinge.top, hinge.bottom, r.top, r.bottom);
  }
  if (start <= lo || end >= hi) return false;
  // A seamless fold has no width: keep the box's gap around it.
  final half = b.gap / 2;
  final a = math.max(lo, (end - start < b.gap ? start - half : start));
  final c = math.min(hi, (end - start < b.gap ? end + half : end));
  final first = b.horizontal
      ? SRect(lo, r.top, a - lo, r.height)
      : SRect(r.left, lo, r.width, a - lo);
  final second = b.horizontal
      ? SRect(c, r.top, hi - c, r.height)
      : SRect(r.left, c, r.width, hi - c);
  for (final (item, rect) in [
    (b.children[0], first),
    (b.children[1], second),
  ]) {
    final alone = BoxNode(
      horizontal: false,
      gap: 0,
      children: [LayoutItem(item.node, flex: item.flex)],
    );
    _placeBox(alone, rect, regions, keys, sw, null);
  }
  return true;
}

// ------------------------------------------------------------------ keyboard

double _labelFor(KeyboardDef d, double cell) =>
    math.max(d.labelMin, cell * d.labelStrip);

/// The label strip in a row [rowH] high with cells [cell] wide: from the
/// width, at least [KeyboardDef.labelFace] of the face, at most 0.4 of the
/// row.
double _stripIn(KeyboardDef d, double cell, double rowH) {
  final ofFace = rowH * d.labelFace / (1 + d.labelFace);
  return math.min(math.max(_labelFor(d, cell), ofFace), rowH * 0.4);
}

/// Height the keyboard wants at [width]: keys at their preferred aspect.
double keyboardNaturalHeight(KeyboardDef d, double width) {
  final cell = width / d.columns;
  final face = math.max(d.minFace, cell / d.keyAspect);
  // As placed: the strip is at most 0.4 of the row, 2/3 of the face.
  final label = math.min(
    math.max(_labelFor(d, cell), face * d.labelFace),
    face * 2 / 3,
  );
  return d.rows * (label + face);
}

/// Width the keyboard wants at [height].
double keyboardNaturalWidth(KeyboardDef d, double height) {
  final rowH = height / d.rows;
  var cell = rowH / (d.labelStrip + 1 / d.keyAspect);
  if (cell * d.labelStrip < d.labelMin) {
    cell = (rowH - d.labelMin) * d.keyAspect;
  }
  // The strip held at labelFace of the face leaves this face instead.
  final f = d.labelFace;
  if (f > 0 && cell * d.labelStrip < f * cell / d.keyAspect) {
    final viaFace = rowH / (1 + f) * d.keyAspect;
    if (_labelFor(d, viaFace) <= rowH * f / (1 + f)) cell = viaFace;
  }
  return math.max(0, cell * d.columns);
}

/// Smallest height the keyboard accepts.
double keyboardMinHeight(KeyboardDef d) => d.rows * (d.labelMin + d.minFace);

/// [width] limited by the keyboard's widest column.
double _cappedWidth(KeyboardNode n, double width) {
  final m = n.maxKeyWidth;
  return m == null ? width : math.min(width, m * n.def.columns);
}

void _placeKeyboard(KeyboardNode n, SRect r, List<ResolvedKey> keys) {
  final d = n.def;
  if (n.maxKeyWidth != null) {
    // A hand-sized keyboard, centred across and at the end (bottom) of r.
    final w = _cappedWidth(n, r.width);
    final h = math.min(r.height, keyboardNaturalHeight(d, w));
    r = SRect(r.left + (r.width - w) / 2, r.bottom - h, w, h);
  }
  final cell = r.width / d.columns;
  final rowH = r.height / d.rows;
  final label = _stripIn(d, cell, rowH);
  final face = rowH - label;
  final gap = cell * d.gap;
  for (final e in d.cells.entries) {
    final s = e.value;
    final x = r.left + s.col * cell, y = r.top + s.row * rowH;
    final w = s.cols * cell, h = s.rows * rowH;
    keys.add(
      ResolvedKey(
        id: e.key,
        keyboard: n.ref,
        cell: SRect(x, y, w, h),
        label: SRect(x, y, w, label),
        face: SRect(
          x + gap / 2,
          y + label,
          math.max(0, w - gap),
          math.max(0, h - label - gap),
        ),
        unitFace: math.max(0, face - gap),
        unitCell: cell,
      ),
    );
  }
}

// ----------------------------------------------------------------- box

void _placeBox(
  BoxNode b,
  SRect r,
  Map<String, SRect> regions,
  List<ResolvedKey> keys,
  List<(SwitchNode, SRect)> sw,
  SRect? hinge,
) {
  final main = b.horizontal ? r.width : r.height;
  final cross = b.horizontal ? r.height : r.width;
  final gaps = b.gap * math.max(0, b.children.length - 1);
  final extent = math.max(0.0, main - gaps);

  double clampItem(LayoutItem it, double v) {
    final lo = (it.minFraction ?? 0) * extent;
    final hi = (it.maxFraction ?? double.infinity) * extent;
    return v.clamp(lo, math.max(lo, hi));
  }

  // Sized children: fixed size, or a keyboard's natural size.
  final sizes = List<double?>.filled(b.children.length, null);
  final minSizes = List<double>.filled(b.children.length, 0);
  for (var i = 0; i < b.children.length; i++) {
    final it = b.children[i];
    final n = it.node;
    if (it.size != null) {
      sizes[i] = clampItem(it, it.size!);
      minSizes[i] = sizes[i]!;
    } else if (n is KeyboardNode) {
      final natural = b.horizontal
          ? _cappedWidth(n, keyboardNaturalWidth(n.def, cross))
          : keyboardNaturalHeight(n.def, _cappedWidth(n, cross));
      sizes[i] = clampItem(it, natural);
      minSizes[i] = b.horizontal
          ? 0
          : math.min(sizes[i]!, keyboardMinHeight(n.def));
    }
  }

  // Flexible children need at least their minFraction: shrink keyboards
  // (down to their minimum) when they do not leave enough room.
  double flexMin = 0, totalFlex = 0;
  for (var i = 0; i < b.children.length; i++) {
    if (sizes[i] == null) {
      flexMin += (b.children[i].minFraction ?? 0) * extent;
      totalFlex += b.children[i].flex;
    }
  }
  final fixedSum = sizes.fold<double>(0, (a, s) => a + (s ?? 0));
  if (fixedSum + flexMin > extent) {
    final shrinkable = [
      for (var i = 0; i < sizes.length; i++)
        if (sizes[i] != null && b.children[i].size == null) i,
    ];
    final over = fixedSum + flexMin - extent;
    final room = shrinkable.fold<double>(
      0,
      (a, i) => a + sizes[i]! - minSizes[i],
    );
    if (room > 0) {
      final k = math.min(1.0, over / room);
      for (final i in shrinkable) {
        sizes[i] = sizes[i]! - (sizes[i]! - minSizes[i]) * k;
      }
    }
  }

  final used = sizes.fold<double>(0, (a, s) => a + (s ?? 0));
  final rest = math.max(0.0, extent - used);
  for (var i = 0; i < b.children.length; i++) {
    if (sizes[i] == null) {
      final share = totalFlex > 0 ? rest * b.children[i].flex / totalFlex : 0.0;
      sizes[i] = clampItem(b.children[i], share);
    }
  }

  // Unused space (all children capped) goes before the first child, so
  // keyboards stay at the bottom / right.
  final total = sizes.fold<double>(0, (a, s) => a + s!) + gaps;
  var pos = (b.horizontal ? r.left : r.top) + math.max(0, main - total);
  for (var i = 0; i < b.children.length; i++) {
    final s = sizes[i]!;
    final child = b.horizontal
        ? SRect(pos, r.top, s, r.height)
        : SRect(r.left, pos, r.width, s);
    _place(b.children[i].node, child, regions, keys, sw, hinge);
    pos += s + b.gap;
  }
}
