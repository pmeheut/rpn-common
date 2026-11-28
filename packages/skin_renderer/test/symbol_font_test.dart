import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skin/skin.dart';
import 'package:skin_renderer/skin_renderer.dart';

ByteData font(String f) =>
    ByteData.sublistView(File('fonts/$f').readAsBytesSync());

void main() {
  test('both weights cover the same symbols, the ones Roboto lacks', () {
    final regular = fontCodepoints(font('DejaVuSans-symbols.ttf'));
    final bold = fontCodepoints(font('DejaVuSans-Bold-symbols.ttf'));
    for (final c in 'ˣ←↑→↓≷▲▼ȳ̄Σσπθ√∫≠≤≥°×÷²³µ'.runes) {
      expect(regular, contains(c), reason: String.fromCharCode(c));
      expect(bold, contains(c), reason: String.fromCharCode(c));
    }
    expect(regular, isNot(contains(0x4E00))); // a subset, not the whole font
  });

  test('legendGlyphProblems names each missing character', () {
    const legends = {'1': KeyLegend('R↓', 'yˣ'), '2': KeyLegend('ABC')};
    expect(legendGlyphProblems(legends, {'↓'.runes.single}), [
      'key 1 f: U+02E3 "ˣ" has no glyph',
    ]);
    final all = fontCodepoints(font('DejaVuSans-Bold-symbols.ttf'));
    expect(legendGlyphProblems(legends, all), isEmpty);
  });

  testWidgets('the font loads as a package asset', (t) async {
    await t.runAsync(loadLegendSymbolFont);
  });

  testWidgets('drawing a keyboard credits DejaVu on the licence page', (
    t,
  ) async {
    final skin = Skin.fromJson({
      'formatVersion': 1,
      'id': 'probe',
      'colors': {'legend': '#FFFFFF'},
      'keyboards': {
        'k': {
          'grid': ['a'],
        },
      },
      'variants': [
        {
          'id': 'v',
          'layout': {'type': 'keyboard', 'keyboard': 'k'},
        },
      ],
    });
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SkinView(
          skin: skin,
          legends: const {'a': KeyLegend('R↓')},
          regionBuilder: (_, _, _) => const SizedBox(),
          onKey: (_, _) {},
          screen: const ScreenInfo(width: 400, height: 600),
        ),
      ),
    );
    final entries = await t.runAsync(() => LicenseRegistry.licenses.toList());
    expect(
      entries!.where(
        (e) => e.packages.contains('DejaVu Sans (key legend symbols)'),
      ),
      hasLength(1),
    );
  });
}
