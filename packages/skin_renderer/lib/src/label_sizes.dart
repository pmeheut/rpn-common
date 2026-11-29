import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:skin/skin.dart';

import '../skin_renderer.dart' show KeyLegend;
import 'label_layout.dart';
import 'symbol_font.dart';

/// Cap height of the legend font (Roboto: 1456 / 2048 em).
const legendCapHeight = 1456 / 2048;

/// Roboto's line height (ascent + descent) as a fraction of the font size:
/// a legend's Text is this tall before any FittedBox shrinks it.
const legendLineHeight = 2400 / 2048;

/// The font sizes [SkinView] gives a key's legends, in logical pixels: the
/// one formula the renderer draws with (before any shrinking to fit a
/// legend too wide for its key).
///
/// [f]: the labels in the strip above the key (f, and g when `gAbove`).
/// [g]: the g label on the key front. [primary]: the main legend, [long]
/// for one of 4 or more characters.
({double f, double g, double primary, double long}) keyFontSizes(
  ResolvedKey k,
  KeyStyle st,
) => (
  f: math.min(k.label.height * st.fSize, k.unitFace * st.fMax),
  g: k.unitFace * st.gSize,
  primary: k.unitFace * st.primarySize,
  long: k.unitFace * st.primarySizeLong,
);

/// The family proportion of shifted labels to keys (from
/// Classic RPN's measures, the reference): a label in the strip
/// above the key has a cap height of 0.30 to 0.36 of the key face, and at
/// least 0.85 of the main legend's. A g label on the key front shares the
/// face with the main legend, so it is smaller: at least 0.20 of the face
/// (Classic's are 0.213). Under a bracket heading (CLEAR over Σ PRGM REG
/// PREFIX), the strip holds two lines, so the heading and the keys' labels
/// under it each have the same 0.20 floor, measured as drawn.
const familyShiftedCap = (min: 0.30, max: 0.36, ofLegend: 0.85, front: 0.20);

/// The family label rule v2,
/// for keyboards with `labelRule: 2`. M is the cap height of the key's main
/// legend as drawn. Labels above a key: 0.85 to 1.0 of M. Blue/g labels on
/// the face: 0.85 to 1.0 of the keyboard's gold/f labels and at most 0.8
/// of the main legend on the same face. Neighbouring
/// labels at least [gap] caps apart; a label at most [past] caps wider
/// than its key face. The face fractions stay as a sanity range ([face]).
/// A bracket (its heading and the shortened labels under it, each in half
/// the strip) keeps rule 1's bracket floor, 0.20 of the face, on a rule-2
/// keyboard too: half a strip cannot hold 0.85 of the main legend.
const familyLabelRule2 = (
  ofMain: (min: 0.85, max: 1.0),
  gOfF: (min: 0.85, max: 1.0),
  // Blue on the face at most this much of the face's own main legend
  // (as big as it, it makes the main legend harder to read, as on the 32SII).
  gOfMain: 0.8,
  // The main legend's cap as drawn, at least this much of the face height
  // (from the family's values: Voyager 0.27, 25C 0.28, the
  // 42S 0.27 and its ENTER 0.19), so a face cannot buy room for its g line
  // by shrinking the main legend unnoticed. Long: more than 3 characters.
  mainOfFace: (short: 0.25, long: 0.18),
  gap: 0.5,
  past: 0.5,
  face: (min: 0.15, max: 0.45),
);

/// The screens [labelProportionProblems] checks by default: a Mac window
/// and a phone.
const familyLabelScreens = [
  ScreenInfo(
    width: 420,
    height: 780,
    platform: 'macos',
    formFactor: FormFactor.desktop,
    name: 'Mac 420x780',
  ),
  ScreenInfo(width: 390, height: 844, name: 'phone 390x844'),
];

/// Where [skin]'s shifted labels leave the family proportions, on each of
/// [screens] (every layout the skin picks there): "screen, key, label:
/// ratio"; empty when all keep them.
///
/// Every key with a label strip is checked, except the f and g keys
/// themselves; [hasShifted] narrows it to some keys. Given the model's
/// [legends], only the labels it has are checked: a style whose keys carry
/// no g label needs no g size. Sizes are the renderer's own ([keyFontSizes]), before a label
/// too wide for its key is shrunk to fit.
List<String> labelProportionProblems(
  Skin skin, {
  List<ScreenInfo> screens = familyLabelScreens,
  bool Function(String keyId)? hasShifted,
  Map<String, KeyLegend>? legends,
}) {
  final out = <String>[];
  const r = familyShiftedCap;
  for (final screen in screens) {
    final resolved = resolveSkin(skin, screen);
    for (final k in resolved.keys) {
      if (k.unitFace <= 0 || k.label.height < 1) continue;
      if (hasShifted != null && !hasShifted(k.id)) continue;
      final st = skin.styleOf(k.id);
      if (_isShiftKey(skin, st)) continue;
      final s = keyFontSizes(k, st);
      final where =
          '${screen.name.isEmpty ? screen.width : screen.name}, '
          '${k.keyboard} ${k.id}';
      // With the model's legends, a label it does not have is not checked
      // (the 42S has no g on the key fronts).
      final l = legends?[k.id];
      final hasAbove =
          legends == null ||
          (l != null && (l.f.isNotEmpty || (st.gAbove && l.g.isNotEmpty)));
      final hasFront =
          legends == null || (l != null && !st.gAbove && l.g.isNotEmpty);
      if (skin.keyboards[k.keyboard]?.labelRule == 2) {
        out.addAll(
          _rule2Nominal(
            skin,
            resolved,
            k,
            st,
            where,
            legends,
            hasAbove: hasAbove,
            hasFront: hasFront,
          ),
        );
        continue;
      }
      final fCap = s.f * legendCapHeight / k.unitFace;
      if (hasAbove && (fCap < r.min - 0.005 || fCap > r.max + 0.005)) {
        out.add('$where, label above: ${fCap.toStringAsFixed(3)} of the face');
      }
      if (hasAbove && s.f < r.ofLegend * s.primary - 0.01) {
        out.add(
          '$where, label above: ${(s.f / s.primary).toStringAsFixed(2)} '
          'of the legend',
        );
      }
      final gCap = s.g * legendCapHeight / k.unitFace;
      if (hasFront && !st.gAbove && gCap < r.front - 0.005) {
        out.add('$where, g on the key: ${gCap.toStringAsFixed(3)} of the face');
      }
    }
  }
  return out;
}

/// Rule 2, nominal sizes (before any shrinking): the label above against
/// the main legend, the face sanity range, and the g on the face against
/// the keyboard's gold labels.
List<String> _rule2Nominal(
  Skin skin,
  ResolvedSkin resolved,
  ResolvedKey k,
  KeyStyle st,
  String where,
  Map<String, KeyLegend>? legends, {
  required bool hasAbove,
  required bool hasFront,
}) {
  const v = familyLabelRule2;
  final out = <String>[];
  final s = keyFontSizes(k, st);
  final p = skin.keys[k.id]?.primary ?? legends?[k.id]?.primary;
  final m = p != null && p.runes.length > 3 ? s.long : s.primary;
  if (hasAbove) {
    final ratio = s.f / m;
    if (ratio < v.ofMain.min - 0.005) {
      out.add(
        '$where, label above: ${ratio.toStringAsFixed(2)} of the main legend',
      );
    } else if (ratio > v.ofMain.max + 0.005 &&
        p != null &&
        p.runes.length <= 3) {
      // (Over a long main legend the layout holds the label back; the
      // drawn check covers it.)
      out.add(
        '$where, label above: ${ratio.toStringAsFixed(2)} of the main '
        'legend, larger than it',
      );
    }
    final face = s.f * legendCapHeight / k.unitFace;
    if (face < v.face.min - 0.005 || face > v.face.max + 0.005) {
      out.add('$where, label above: ${face.toStringAsFixed(3)} of the face');
    }
  }
  if (hasFront && !st.gAbove) {
    // The gold of this keyboard: the median nominal f size of its keys.
    final golds = [
      for (final x in resolved.keys)
        if (x.keyboard == k.keyboard &&
            x.label.height >= 1 &&
            !_isShiftKey(skin, skin.styleOf(x.id)) &&
            (legends == null || (legends[x.id]?.f.isNotEmpty ?? false)))
          keyFontSizes(x, skin.styleOf(x.id)).f,
    ]..sort();
    final gm = s.g / m;
    if (gm > v.gOfMain + 0.005) {
      out.add(
        '$where, g on the key: ${gm.toStringAsFixed(2)} of the main legend',
      );
    }
    if (golds.isNotEmpty) {
      final ratio = s.g / golds[golds.length ~/ 2];
      if (ratio < v.gOfF.min - 0.005 || ratio > v.gOfF.max + 0.005) {
        out.add(
          '$where, g on the key: ${ratio.toStringAsFixed(2)} of the gold',
        );
      }
    }
  }
  return out;
}

bool _isShiftKey(Skin skin, KeyStyle st) {
  final face = st.colorTokens['face'];
  return face == 'fKey' || face == 'gKey';
}

/// Where a shifted label of [skin], with the model's [legends], is drawn
/// below the family floor once shrunk to fit its key (a long label such as
/// CLEAR PREFIX): "screen, key, label: ratio". [labelProportionProblems]
/// checks the sizes before shrinking; this checks what is drawn.
///
/// Text is measured in [fontFamily], so run it with that font loaded (as
/// golden tests do); with the test font the widths are wrong. It measures
/// with no text scaling: SkinView measures with the app's own, so under a
/// larger system text size the label spans drawn may differ a little from
/// the ones checked here (a known gap).
List<String> drawnLabelProblems(
  Skin skin,
  Map<String, KeyLegend> legends, {
  List<ScreenInfo> screens = familyLabelScreens,
  String fontFamily = 'Roboto',
}) {
  final out = <String>[];
  const r0 = familyShiftedCap;
  double widthOf(String text, double size) {
    final p = TextPainter(
      text: TextSpan(
        // The bar over x̄ (hat over x̂) is drawn apart; the letter alone is
        // as wide.
        text: text.replaceAll('\u0304', '').replaceAll('\u0302', ''),
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w600,
          fontFamily: fontFamily,
          fontFamilyFallback: legendFontFallback,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = p.width;
    p.dispose();
    return w;
  }

  // Without the font, Flutter's test font (every glyph a square) gives
  // widths far off, and so false problems.
  final probe = widthOf('il', 100), wide = widthOf('MW', 100);
  if ((probe - wide).abs() < 1) {
    throw StateError(
      'drawnLabelProblems: the font "$fontFamily" is not loaded; load it '
      'first (as golden tests do), or the measures are wrong.',
    );
  }
  for (final screen in screens) {
    final r = resolveSkin(skin, screen);
    final faceOf = {for (final k in r.keys) k.id: k.unitFace};
    final where = screen.name.isEmpty ? '${screen.width}' : screen.name;
    final drawn = layoutAboveLabels(r, skin, legends, widthOf);
    // What each label covers once fitted, to find collisions; for rule 2
    // also its cap, for the gaps.
    final ink = <(String, Rect)>[];
    final v2ink = <(String, Rect, double, String)>[];
    final golds = <String, List<double>>{};
    bool v2(ResolvedKey k) => skin.keyboards[k.keyboard]?.labelRule == 2;
    for (final a in drawn.labels.values) {
      final unit = faceOf[a.keyId] ?? 0;
      if (unit <= 0) continue;
      final w = widthOf(a.text, a.fontSize);
      final fit = w <= 0 ? 1.0 : math.min(1.0, (a.box.width - 2) / w);
      final cap = a.fontSize * fit * legendCapHeight / unit;
      final floor = a.bracketed ? r0.front : r0.min;
      final k = r.keys.firstWhere((k) => k.id == a.keyId);
      final iw0 = math.min(w, a.box.width - 2);
      if (v2(k)) {
        final px = a.fontSize * fit * legendCapHeight;
        v2ink.add((
          '${k.id} "${a.text}"',
          Rect.fromCenter(
            center: a.box.center,
            width: iw0,
            height: a.box.height,
          ),
          px,
          k.keyboard,
        ));
        if (!a.bracketed) {
          (golds[k.keyboard] ??= []).add(px);
          final at = '$where, ${k.keyboard} ${k.id}, "${a.text}" above';
          final m = mainLegendCap(k, skin, legends, widthOf);
          if (m != null && m > 0) {
            final ratio = px / m;
            if (ratio < familyLabelRule2.ofMain.min - 0.005) {
              out.add(
                '$at: ${ratio.toStringAsFixed(3)} of the main legend drawn',
              );
            } else if (ratio > familyLabelRule2.ofMain.max + 0.005) {
              out.add(
                '$at: ${ratio.toStringAsFixed(3)} of the main legend drawn, '
                'larger than it',
              );
            }
          }
          final past = iw0 - k.face.width;
          if (past > familyLabelRule2.past * px + 0.5) {
            out.add(
              '$at: ${(past / px).toStringAsFixed(2)} cap wider than its key',
            );
          }
          ink.add(('${k.id} "${a.text}"', v2ink.last.$2));
          continue;
        }
      }
      if (cap < floor - 0.005) {
        out.add(
          '$where, ${k.keyboard} ${k.id}, "${a.text}" above: '
          '${cap.toStringAsFixed(3)} drawn',
        );
      }
      final iw = math.min(w, a.box.width - 2);
      ink.add((
        '${k.id} "${a.text}"',
        Rect.fromCenter(center: a.box.center, width: iw, height: a.box.height),
      ));
    }
    for (final h in drawn.headings) {
      final unit = faceOf[h.keys.first] ?? 0;
      if (unit <= 0) continue;
      final pad = h.band.height * 0.25;
      final room = h.band.width - 4 * pad;
      final w = widthOf(h.text, h.fontSize);
      // As the painter: no room, no heading.
      final fit = room <= 1 ? 0.0 : (w <= 0 ? 1.0 : math.min(1.0, room / w));
      final cap = h.fontSize * fit * legendCapHeight / unit;
      if (cap < r0.front - 0.005) {
        out.add(
          '$where, bracket "${h.text}" over ${h.keys.join(' ')}: '
          '${cap.toStringAsFixed(3)} drawn',
        );
      }
      // The heading, its line and its ticks.
      ink.add(('bracket "${h.text}"', h.band.deflate(0.5)));
      final hk = r.keys.firstWhere((k) => k.id == h.keys.first);
      if (v2(hk)) {
        v2ink.add((
          'bracket "${h.text}"',
          h.band.deflate(0.5),
          h.fontSize * fit * legendCapHeight,
          hk.keyboard,
        ));
      }
    }
    for (var i = 0; i < ink.length; i++) {
      for (var j = i + 1; j < ink.length; j++) {
        final o = ink[i].$2.intersect(ink[j].$2);
        if (o.width > 0.5 && o.height > 0.5) {
          out.add('$where, ${ink[i].$1} and ${ink[j].$1} overlap');
        }
      }
    }
    // Rule 2: half a cap (the smaller one) between neighbours in a row.
    for (var i = 0; i < v2ink.length; i++) {
      for (var j = i + 1; j < v2ink.length; j++) {
        final (na, ra, ca, ka) = v2ink[i];
        final (nb, rb, cb, kb) = v2ink[j];
        if (ka != kb) continue;
        final dy = math.min(ra.bottom, rb.bottom) - math.max(ra.top, rb.top);
        if (dy <= 0.5) continue;
        final gap = math.max(rb.left - ra.right, ra.left - rb.right);
        if (gap < 0) continue; // an overlap, reported below
        final need = familyLabelRule2.gap * math.min(ca, cb);
        if (gap < need - 0.5) {
          out.add(
            '$where, $na and $nb: '
            '${(gap / math.min(ca, cb)).toStringAsFixed(2)} cap apart',
          );
        }
      }
    }
    // Rule 2: the main legend holds its share of the face.
    for (final k in r.keys) {
      if (!v2(k)) continue;
      final m = mainLegendCap(k, skin, legends, widthOf);
      // Against one key's face: a two-row ENTER is no taller a word.
      if (m == null || k.unitFace <= 0) continue;
      final p = skin.keys[k.id]?.primary ?? legends[k.id]?.primary ?? '';
      final long = p.characters.length > 3;
      final floor = long
          ? familyLabelRule2.mainOfFace.long
          : familyLabelRule2.mainOfFace.short;
      final ratio = m / k.unitFace;
      if (ratio < floor - 0.005) {
        out.add(
          '$where, ${k.keyboard} ${k.id}, "$p" main legend: '
          '${ratio.toStringAsFixed(3)} of the face height drawn',
        );
      }
    }
    // The g label on the key front.
    for (final k in r.keys) {
      final l = legends[k.id];
      if (l == null || k.unitFace <= 0) continue;
      final st = skin.styleOf(k.id);
      if (st.gAbove || l.g.isEmpty) continue;
      final s = keyFontSizes(k, st);
      final fit = math.min(1.0, (k.face.width - 2) / widthOf(l.g, s.g));
      final cap = s.g * fit * legendCapHeight / k.unitFace;
      if (v2(k)) {
        final main = mainLegendCap(k, skin, legends, widthOf);
        if (main != null && main > 0) {
          final gm = cap * k.unitFace / main;
          if (gm > familyLabelRule2.gOfMain + 0.005) {
            out.add(
              '$where, ${k.keyboard} ${k.id}, "${l.g}" on the key: '
              '${gm.toStringAsFixed(3)} of the main legend drawn',
            );
          }
        }
        final g = [...?golds[k.keyboard]]..sort();
        if (g.isEmpty) continue;
        final ratio = cap * k.unitFace / g[g.length ~/ 2];
        if (ratio < familyLabelRule2.gOfF.min - 0.005 ||
            ratio > familyLabelRule2.gOfF.max + 0.005) {
          out.add(
            '$where, ${k.keyboard} ${k.id}, "${l.g}" on the key: '
            '${ratio.toStringAsFixed(3)} of the gold drawn',
          );
        }
        continue;
      }
      if (cap < r0.front - 0.005) {
        out.add(
          '$where, ${k.keyboard} ${k.id}, "${l.g}" on the key: '
          '${cap.toStringAsFixed(3)} drawn',
        );
      }
    }
  }
  return out;
}
