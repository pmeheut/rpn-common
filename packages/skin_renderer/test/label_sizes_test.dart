import 'dart:math' as math;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skin/skin.dart';
import 'package:skin_renderer/skin_renderer.dart';

Skin skinWith({
  required double labelStrip,
  Map<String, Object?> style = const {},
  bool gAbove = false,
  List<Object?> brackets = const [],
  Map<String, Object?> keys = const {},
  List<String> grid = const ['1234', '5678'],
  bool evenLabels = false,
  int labelRule = 1,
}) => Skin.fromJson({
  'formatVersion': 1,
  'id': 't',
  'colors': {'key': '#555555', 'legend': '#FFFFFF'},
  'keyStyles': {
    'default': {'face': 'key', 'legend': 'legend', 'gAbove': gAbove, ...style},
  },
  'keyboards': {
    'k': {
      'grid': grid,
      'keyAspect': 1.15,
      'labelStrip': labelStrip,
      'brackets': brackets,
      'evenLabels': evenLabels,
      'labelRule': labelRule,
    },
  },
  'keys': keys,
  'variants': [
    {
      'id': 'v',
      'layout': {'type': 'keyboard', 'keyboard': 'k'},
    },
  ],
});

// The drawn check measures in Roboto, which ships with the Flutter SDK.
Future<void> loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final f = File('$root/bin/cache/artifacts/material_fonts/Roboto-Medium.ttf');
  if (!f.existsSync()) return;
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadRoboto);

  test('labels in the family proportions pass', () {
    final s = skinWith(
      labelStrip: 0.47,
      style: {'fSize': 0.82, 'fMax': 0.45, 'gSize': 0.3},
    );
    expect(labelProportionProblems(s), isEmpty);
  });

  test('small labels above the key are reported', () {
    final s = skinWith(labelStrip: 0.2);
    final p = labelProportionProblems(s);
    expect(p, isNotEmpty);
    expect(p.first, contains('label above'));
  });

  test('a g label on the key front has its own floor', () {
    final s = skinWith(
      labelStrip: 0.47,
      style: {'fSize': 0.82, 'fMax': 0.45, 'gSize': 0.22},
    );
    expect(labelProportionProblems(s), everyElement(contains('g on the key')));
    expect(labelProportionProblems(s), isNotEmpty);
    // Drawn above the key, it is held to the label-above rule instead.
    final above = skinWith(
      labelStrip: 0.47,
      gAbove: true,
      style: {'fSize': 0.82, 'fMax': 0.45, 'gSize': 0.22},
    );
    expect(labelProportionProblems(above), isEmpty);
  });

  test('labels too large for the key are reported', () {
    final s = skinWith(
      labelStrip: 0.8,
      style: {'fSize': 0.9, 'fMax': 0.6, 'gSize': 0.3},
    );
    expect(labelProportionProblems(s), isNotEmpty);
  });

  test('the sizes are the ones the renderer draws with', () {
    final s = skinWith(labelStrip: 0.47, style: {'fSize': 0.82, 'fMax': 0.45});
    final k = resolveSkin(s, familyLabelScreens.first).keys.first;
    final st = s.styleOf(k.id);
    final z = keyFontSizes(k, st);
    expect(z.primary, k.unitFace * st.primarySize);
    expect(z.f, lessThanOrEqualTo(k.unitFace * 0.45));
  });

  test('with the legends, labels a model lacks are not checked', () {
    final s = skinWith(
      labelStrip: 0.47,
      style: {'fSize': 0.82, 'fMax': 0.45, 'gSize': 0.22},
    );
    final legends = {
      for (final k in resolveSkin(s, familyLabelScreens.first).keys)
        k.id: const KeyLegend('SIN', 'ASIN'),
    };
    expect(labelProportionProblems(s), isNotEmpty);
    expect(labelProportionProblems(s, legends: legends), isEmpty);
  });

  test('without the font loaded, the drawn check says so', () {
    final s = skinWith(labelStrip: 0.47, style: const {});
    expect(
      () => drawnLabelProblems(s, const {}, fontFamily: 'NoSuchFont'),
      throwsStateError,
    );
  });

  test('a key with no label above is not checked above', () {
    // A strip so big the size above is out of range: only keys with an f
    // label say so.
    final s = skinWith(labelStrip: 0.9, style: {'fSize': 0.82, 'fMax': 0.9});
    final keys = resolveSkin(s, familyLabelScreens.first).keys;
    expect(labelProportionProblems(s), isNotEmpty);
    expect(
      labelProportionProblems(
        s,
        legends: {for (final k in keys) k.id: const KeyLegend('1', '')},
      ),
      isEmpty,
    );
  });

  test('a label shrunk to fit is checked as drawn', () {
    final s = skinWith(
      labelStrip: 0.47,
      style: {'fSize': 0.82, 'fMax': 0.45, 'gSize': 0.3},
    );
    final keys = resolveSkin(s, familyLabelScreens.first).keys;
    expect(
      drawnLabelProblems(s, {
        for (final k in keys) k.id: const KeyLegend('1', 'A'),
      }),
      isEmpty,
    );
    final long = drawnLabelProblems(s, {
      for (final k in keys)
        k.id: const KeyLegend('1', 'A VERY LONG LABEL INDEED'),
    });
    expect(long, isNotEmpty);
    expect(long.first, contains('drawn'));
  });

  group('brackets and spans', () {
    const style = {'fSize': 0.82, 'fMax': 0.45, 'gSize': 0.3};
    // A screen as tall as two rows of keys: real proportions.
    const screen = ScreenInfo(width: 420, height: 110);
    double width(String t, double size) => t.length * size * 0.6;
    Map<String, KeyLegend> legends(Map<String, String> f) => {
      for (final id in '1234567890abcdefghij'.split(''))
        id: KeyLegend(id, f[id] ?? ''),
    };
    final clear = legends({
      '2': 'CLEAR Σ',
      '3': 'CLEAR PRGM',
      '4': 'CLEAR REG',
    });
    // A Voyager-like row of ten keys.
    const g4 = ['1 2 3 4 5 6 7 8 9 0', 'a b c d e f g h i j'];
    const b24 = {
      'keys': ['2', '4'],
      'text': 'CLEAR',
    };

    test('a bracket draws its word once, over the run', () {
      final s = skinWith(
        grid: g4,
        labelStrip: 0.47,
        style: style,
        brackets: [b24],
      );
      final r = resolveSkin(s, screen);
      final out = layoutAboveLabels(r, s, clear, width);
      final h = out.headings.single;
      expect(h.text, 'CLEAR');
      expect(h.keys, ['2', '3', '4']);
      expect(
        [for (final id in h.keys) out.labels[id]!.f],
        ['Σ', 'PRGM', 'REG'],
      );
      expect(out.labels['3']!.bracketed, isTrue);
      final k2 = r.keys.firstWhere((k) => k.id == '2');
      final k4 = r.keys.firstWhere((k) => k.id == '4');
      expect(h.band.left, k2.cell.left);
      expect(h.band.right, closeTo(k4.cell.left + k4.cell.width, 1e-9));
      // The heading in the upper half, the parts under it.
      expect(out.labels['3']!.box.top, closeTo(h.band.bottom, 1e-9));
    });

    test('a model without the word on every key gets no bracket', () {
      final s = skinWith(
        grid: g4,
        labelStrip: 0.47,
        style: style,
        brackets: [b24],
      );
      final r = resolveSkin(s, screen);
      final out = layoutAboveLabels(
        r,
        s,
        legends({'2': 'CLEAR Σ', '3': 'R↑', '4': 'CLEAR REG'}),
        width,
      );
      expect(out.headings, isEmpty);
      expect(out.labels['2']!.f, 'CLEAR Σ');
      expect(out.labels['2']!.bracketed, isFalse);
    });

    test('where brackets overlap, the first that applies wins', () {
      final s = skinWith(
        grid: g4,
        labelStrip: 0.47,
        style: style,
        brackets: [
          {
            'keys': ['1', '4'],
            'text': 'CLEAR',
          },
          b24,
          {
            'keys': ['3', '4'],
            'text': 'CLEAR',
          },
        ],
      );
      final out = layoutAboveLabels(resolveSkin(s, screen), s, clear, width);
      // 1 has no CLEAR: the first does not apply; the second does, and the
      // third would draw over it.
      expect(out.headings.single.keys, ['2', '3', '4']);
    });

    test('a bracketed run keeps the 0.20 floor, as drawn', () {
      final s = skinWith(
        grid: g4,
        labelStrip: 0.47,
        style: style,
        brackets: [b24],
      );
      expect(drawnLabelProblems(s, clear, screens: [screen]), isEmpty);
      final unbracketed = skinWith(grid: g4, labelStrip: 0.47, style: style);
      expect(
        drawnLabelProblems(unbracketed, clear, screens: [screen]),
        isNotEmpty,
      );
    });

    test('a label span takes the free part of its neighbours', () {
      final f = legends({'2': 'MATRIXES', '3': 'AB'});
      final plain = skinWith(grid: g4, labelStrip: 0.47, style: style);
      final r = resolveSkin(plain, screen);
      final own = layoutAboveLabels(r, plain, f, width).labels['2']!.box;
      final s = skinWith(
        grid: g4,
        labelStrip: 0.47,
        style: style,
        keys: {
          '2': {'labelSpan': 2.0},
        },
      );
      final grown = layoutAboveLabels(
        resolveSkin(s, screen),
        s,
        f,
        width,
      ).labels['2']!.box;
      expect(grown.center.dx, closeTo(own.center.dx, 1e-9));
      expect(grown.width, greaterThan(own.width));
      expect(grown.width, lessThanOrEqualTo(2 * own.width + 1e-9));
      // It stops before the neighbours' labels: 1 is empty, 3 holds "AB".
      final k3 = layoutAboveLabels(
        resolveSkin(s, screen),
        s,
        f,
        width,
      ).labels['3']!;
      final ab = width('AB', k3.fontSize);
      expect(grown.right, lessThanOrEqualTo(k3.box.center.dx - ab / 2 + 1e-9));
      // With full neighbours, it keeps its own width.
      final full = legends({'1': 'XXXXXXXX', '2': 'MATRIXES', '3': 'XXXXXXXX'});
      final kept = layoutAboveLabels(
        resolveSkin(s, screen),
        s,
        full,
        width,
      ).labels['2']!.box;
      expect(kept.width, closeTo(own.width, 1e-9));
    });

    test('a label span stops at a bracket heading', () {
      final s = skinWith(
        grid: g4,
        labelStrip: 0.47,
        style: style,
        brackets: [
          {
            'keys': ['2', '3'],
            'text': 'CLEAR',
          },
        ],
        keys: {
          '4': {'labelSpan': 3.0},
        },
      );
      final out = layoutAboveLabels(
        resolveSkin(s, screen),
        s,
        legends({'2': 'CLEAR Σ', '3': 'CLEAR REG', '4': 'WINDOWSS'}),
        width,
      );
      expect(
        out.labels['4']!.box.left,
        greaterThanOrEqualTo(out.headings.single.band.right - 1e-9),
      );
    });

    test('even labels: one size, down to the floor, brackets apart', () {
      final f = legends({
        '1': 'AB',
        '2': 'CLEAR Σ',
        '3': 'CLEAR PRGM',
        '4': 'CLEAR REG',
        '6': 'CD',
        '7': 'WIDEWORDSS',
      });
      Map<String, AboveLabel> out(bool even) {
        final s = skinWith(
          grid: g4,
          labelStrip: 0.47,
          style: style,
          brackets: [b24],
          evenLabels: even,
        );
        return layoutAboveLabels(resolveSkin(s, screen), s, f, width).labels;
      }

      final off = out(false), on = out(true);
      final k = resolveSkin(
        skinWith(grid: g4, labelStrip: 0.47, style: style),
        screen,
      ).keys.first;
      final floor = familyShiftedCap.min * k.unitFace / legendCapHeight;
      double fit(AboveLabel a) =>
          a.fontSize *
          math.min(1.0, (a.box.width - 2) / width(a.text, a.fontSize));
      // The long word fits only below the floor: the others stop at the
      // floor, the word itself keeps its own size and shrinks to fit.
      expect(fit(off['7']!), lessThan(floor));
      for (final id in ['1', '6']) {
        expect(
          on[id]!.fontSize,
          closeTo(math.min(off[id]!.fontSize, floor), 1e-9),
        );
      }
      expect(on['1']!.fontSize, closeTo(on['6']!.fontSize, 1e-9));
      // Bracketed labels are left as they were.
      for (final id in ['2', '3', '4']) {
        expect(on[id]!.fontSize, off[id]!.fontSize);
      }
    });

    test('a label span near the screen edge grows inwards', () {
      final s = skinWith(
        grid: g4,
        labelStrip: 0.47,
        style: style,
        keys: {
          '1': {'labelSpan': 2.0},
        },
      );
      final r = resolveSkin(s, screen);
      final k1 = r.keys.firstWhere((k) => k.id == '1');
      final box = layoutAboveLabels(
        r,
        s,
        legends({'1': 'MATRIXES'}),
        width,
      ).labels['1']!.box;
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.left, lessThan(k1.cell.left + 1e-9));
      expect(box.width, greaterThan(k1.cell.width));
    });

    test('rule 2: room from the key and the neighbours, not the span', () {
      final f = legends({'2': 'COMPLEXITY', '3': 'AB', '4': 'LONGWORDS'});
      final s = skinWith(
        grid: g4,
        labelStrip: 0.47,
        style: style,
        labelRule: 2,
        keys: {
          '2': {'labelSpan': 3.0},
        },
      );
      final r = resolveSkin(s, screen);
      final out = layoutAboveLabels(r, s, f, width).labels;
      final byId = {for (final k in r.keys) k.id: k};
      const c = legendCapHeight;
      final ink = <String, Rect>{};
      for (final id in ['2', '3', '4']) {
        final a = out[id]!, k = byId[id]!;
        final w = width(a.text, a.fontSize);
        // Centred on the key, never more than half a cap wider than it,
        // and the box never shrinks it.
        expect(a.box.center.dx, closeTo(k.face.left + k.face.width / 2, 1e-9));
        expect(
          w - k.face.width,
          lessThanOrEqualTo(0.5 * c * a.fontSize + 1e-6),
        );
        expect(w, lessThanOrEqualTo(a.box.width - 2 + 1e-6));
        ink[id] = Rect.fromCenter(
          center: a.box.center,
          width: w,
          height: a.box.height,
        );
      }
      // Half a cap between neighbours.
      for (final (x, y) in [('2', '3'), ('3', '4')]) {
        final gap = ink[y]!.left - ink[x]!.right;
        final cap = c * math.min(out[x]!.fontSize, out[y]!.fontSize);
        expect(gap, greaterThanOrEqualTo(0.5 * cap - 1e-6));
      }
      // The long word is drawn smaller than the short one.
      expect(out['2']!.fontSize, lessThan(out['3']!.fontSize));
    });

    test('rule 2: the checks name sizes against the main legend', () {
      Skin s(double fSize) => skinWith(
        grid: g4,
        labelStrip: 0.47,
        style: {...style, 'fSize': fSize, 'fMax': 0.9},
        labelRule: 2,
      );
      final f = legends({'1': 'AB'});
      List<String> nominal(Skin x) => labelProportionProblems(
        x,
        screens: [screen],
        legends: f,
      ).where((p) => p.contains('classic 1,') || p.contains('k 1,')).toList();
      // Too large: above the main legend, named apart.
      expect(nominal(s(0.95)).join(), contains('larger than it'));
      // Too small: below 0.85 of the main legend.
      expect(nominal(s(0.2)).join(), contains('of the main legend'));
      expect(nominal(s(0.2)).join(), isNot(contains('larger')));
    });

    test('rule 2: blue on the face at most 0.8 of its main legend', () {
      List<String> blue(double gSize) => labelProportionProblems(
        skinWith(
          grid: g4,
          labelStrip: 0.47,
          style: {...style, 'gSize': gSize, 'primarySize': 0.4},
          labelRule: 2,
        ),
        screens: [screen],
        legends: {
          for (final id in '1234567890abcdefghij'.split(''))
            id: KeyLegend('AB', 'F', 'G'),
        },
      ).where((p) => p.contains('g on the key') && p.contains('main')).toList();
      expect(blue(0.4), isNotEmpty); // as big as the main legend
      expect(blue(0.3), isEmpty); // 0.75 of it
    });

    test('rule 2: the main legend keeps its share of the face', () {
      List<String> main(double primary) => drawnLabelProblems(
        skinWith(
          grid: g4,
          labelStrip: 0.47,
          style: {...style, 'primarySize': primary, 'gSize': 0.2},
          labelRule: 2,
        ),
        {
          for (final id in '1234567890abcdefghij'.split(''))
            id: KeyLegend('AB', 'F', 'G'),
        },
        screens: [screen],
      ).where((p) => p.contains('main legend:')).toList();
      expect(main(0.3), isNotEmpty); // 0.21 of the face
      expect(main(0.4), isEmpty); // 0.28
    });
  });
}
