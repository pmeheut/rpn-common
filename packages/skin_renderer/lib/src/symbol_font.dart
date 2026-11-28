import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:skin/skin.dart';

import '../skin_renderer.dart' show KeyLegend;

/// The bundled fallback font for the legends' symbols: a subset of DejaVu Sans
/// (Latin, Greek, combining marks, super/subscripts, arrows, maths, shapes).
/// SkinView puts it under everything it draws; apps add it to their own text
/// styles where they show legends elsewhere.
const legendFontFallback = ['packages/skin_renderer/RpnSymbols'];

/// The font files, as package assets.
const legendSymbolFontAssets = [
  'packages/skin_renderer/fonts/DejaVuSans-symbols.ttf',
  'packages/skin_renderer/fonts/DejaVuSans-Bold-symbols.ttf',
];

/// DejaVu's licence, for an app's About › licences.
const legendSymbolFontLicenseAsset =
    'packages/skin_renderer/fonts/LICENSE-DejaVu.txt';

/// Adds DejaVu's licence to the app's licence page (MENU › About ›
/// Open-source licences), once; SkinView calls it, so every app that draws
/// a keyboard credits the font it ships.
void registerLegendFontLicense() => _registered;
final bool _registered = () {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'DejaVu Sans (key legend symbols)',
    ], await rootBundle.loadString(legendSymbolFontLicenseAsset));
  });
  return true;
}();

/// Loads the fallback font in tests (widget tests load no font by
/// themselves), under the name [legendFontFallback] uses.
Future<void> loadLegendSymbolFont() async {
  final l = FontLoader(legendFontFallback.single);
  for (final a in legendSymbolFontAssets) {
    l.addFont(rootBundle.load(a));
  }
  await l.load();
}

/// The characters a font maps (its cmap table, formats 4 and 12).
Set<int> fontCodepoints(ByteData f) {
  final out = <int>{};
  final tables = f.getUint16(4);
  var cmap = -1;
  for (var i = 0; i < tables; i++) {
    final r = 12 + 16 * i;
    if (String.fromCharCodes([for (var j = 0; j < 4; j++) f.getUint8(r + j)]) ==
        'cmap') {
      cmap = f.getUint32(r + 8);
    }
  }
  if (cmap < 0) return out;
  for (var i = 0; i < f.getUint16(cmap + 2); i++) {
    final sub = cmap + f.getUint32(cmap + 4 + 8 * i + 4);
    switch (f.getUint16(sub)) {
      case 4:
        final n = f.getUint16(sub + 6) ~/ 2;
        final ends = sub + 14, starts = ends + 2 * n + 2;
        final deltas = starts + 2 * n, offsets = deltas + 2 * n;
        for (var s = 0; s < n; s++) {
          final end = f.getUint16(ends + 2 * s);
          final start = f.getUint16(starts + 2 * s);
          final delta = f.getInt16(deltas + 2 * s);
          final ro = f.getUint16(offsets + 2 * s);
          for (var c = start; c <= end && c != 0xFFFF; c++) {
            final g = ro == 0
                ? (c + delta) & 0xFFFF
                : f.getUint16(offsets + 2 * s + ro + 2 * (c - start));
            if (g != 0) out.add(c);
          }
        }
      case 12:
        for (var g = 0; g < f.getUint32(sub + 12); g++) {
          final r = sub + 16 + 12 * g;
          for (var c = f.getUint32(r); c <= f.getUint32(r + 4); c++) {
            out.add(c);
          }
        }
    }
  }
  return out;
}

/// Every character above ASCII in [legends] (and in [skin]'s replacement
/// legends and bracket headings) that [covered] lacks, one line each: the
/// family's check that the bundled font draws every legend.
List<String> legendGlyphProblems(
  Map<String, KeyLegend> legends,
  Set<int> covered, {
  Skin? skin,
}) {
  final texts = <String, String>{
    for (final e in legends.entries) ...{
      'key ${e.key}': e.value.primary,
      'key ${e.key} f': e.value.f,
      'key ${e.key} g': e.value.g,
    },
    if (skin != null) ...{
      for (final e in skin.keys.entries)
        'skin key ${e.key}': e.value.primary ?? '',
      for (final k in skin.keyboards.entries)
        for (final b in k.value.brackets)
          'bracket ${k.key} ${b.first}-${b.last}': b.text,
    },
  };
  return [
    for (final e in texts.entries)
      for (final r in e.value.runes.toSet())
        if (r > 0x7E && !covered.contains(r))
          '${e.key}: U+${r.toRadixString(16).toUpperCase().padLeft(4, '0')} '
              '"${String.fromCharCode(r)}" has no glyph',
  ];
}
