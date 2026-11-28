import 'dart:convert';
import 'dart:io';

import 'package:skin/skin.dart';
import 'package:test/test.dart';

// A frozen copy of Voyager's skin (2026-11-26), so Common's tests need no app.
Skin load() => Skin.fromJson(
  jsonDecode(File('test/fixtures/voyager-default.json').readAsStringSync())
      as Map<String, Object?>,
);

Skin parse(String json) =>
    Skin.fromJson(jsonDecode(json) as Map<String, Object?>);

const iphone17Pro = ScreenInfo(
  width: 402,
  height: 874,
  safeArea: SInsets(0, 62, 0, 34),
  name: 'iPhone 17 Pro',
);

void expectSane(ResolvedSkin r) {
  final a = r.area;
  for (final k in r.keys) {
    expect(
      k.cell.left >= a.left - 1e-6 && k.cell.right <= a.right + 1e-6,
      isTrue,
      reason: k.id,
    );
    expect(
      k.cell.top >= a.top - 1e-6 && k.cell.bottom <= a.bottom + 1e-6,
      isTrue,
      reason: k.id,
    );
    expect(k.face.height > 0, isTrue, reason: k.id);
  }
  for (var i = 0; i < r.keys.length; i++) {
    for (var j = i + 1; j < r.keys.length; j++) {
      final p = r.keys[i].cell, q = r.keys[j].cell;
      final overlap =
          p.left < q.right - 1e-6 &&
          q.left < p.right - 1e-6 &&
          p.top < q.bottom - 1e-6 &&
          q.top < p.bottom - 1e-6;
      expect(overlap, isFalse, reason: '${r.keys[i].id} / ${r.keys[j].id}');
    }
  }
}

void main() {
  test('default skin parses', () {
    final s = load();
    expect(s.keyboards['portrait']!.cells['36']!.cols, 2);
    expect(s.keyboards['classic']!.cells['36']!.rows, 2);
    expect(s.keyboards['classic']!.cells.length, 39);
    expect(s.styleOf('42').face, 0xFFE09A2A);
    expect(s.styleOf('11').faceTop, 0xFF646A72);
  });

  test('withColors recolours the tokens and the key styles using them', () {
    final s = load().withColors({'key': 0xFF000000, 'fKey': 0xFF00FF00});
    expect(s.color('key'), 0xFF000000);
    expect(s.styleOf('11').face, 0xFF000000);
    expect(s.styleOf('11').faceTop, 0xFF646A72); // keyTop unchanged
    expect(s.styleOf('42').face, 0xFF00FF00);
    expect(s.styleOf('42').legend, 0xFF000000);
    expect(load().withColors({}).styleOf('11').face, 0xFF555B62);
  });

  test('portrait phone: 5-column keyboard at the bottom, display above', () {
    final r = resolveSkin(load(), iphone17Pro);
    expect(r.variant.id, 'phone-upright');
    expect(r.keys.length, 39);
    expectSane(r);
    final d = r.regions['display']!;
    expect(d.top, closeTo(62 + 8, 1e-6));
    expect(d.height, greaterThanOrEqualTo(0.22 * (r.area.height - 10) - 1e-6));
    final enter = r.keys.firstWhere((k) => k.id == '36');
    expect(enter.cell.width, closeTo(2 * enter.unitCell, 1e-6));
    expect(
      r.keys.map((k) => k.cell.bottom).reduce((a, b) => a > b ? a : b),
      closeTo(r.area.bottom, 1e-6),
    );
  });

  test('phone sideways: classic 4 x 10 keyboard, at most 1.9 x as wide', () {
    final r = resolveSkin(load(), iphone17Pro.rotated());
    expect(r.variant.id, 'phone-sideways');
    expectSane(r);
    final d = r.regions['display']!;
    expect(d.height, greaterThanOrEqualTo(0.28 * (r.area.height - 10) - 1e-6));
    expect(r.area.width, closeTo(r.area.height * 1.9, 1e-6));
    expect(r.area.left, greaterThan(62 + 10)); // room on both sides
  });

  test('a foldable opened: nothing straddles the hinge', () {
    for (final (w, h, hinge, id) in [
      (1000.0, 720.0, const SRect(480, 0, 40, 720), 'duo-open-sideways'),
      (720.0, 1000.0, const SRect(0, 480, 720, 40), 'duo-open-upright'),
      (840.0, 800.0, const SRect(420, 0, 0, 800), 'duo-open-sideways'),
    ]) {
      final r = resolveSkin(
        load(),
        ScreenInfo(
          width: w,
          height: h,
          posture: Posture.unfolded,
          hinge: hinge,
        ),
      );
      expect(r.variant.id, id);
      expectSane(r);
      bool crosses(SRect a) => hinge.height >= hinge.width
          ? a.left < hinge.right && a.right > hinge.left
          : a.top < hinge.bottom && a.bottom > hinge.top;
      for (final k in r.keys) {
        expect(crosses(k.cell), isFalse, reason: 'key ${k.id} on $id');
      }
      expect(crosses(r.regions['display']!), isFalse);
    }
  });

  test('large screens keep hand-sized keys', () {
    final r = resolveSkin(
      load(),
      const ScreenInfo(
        width: 1400,
        height: 900,
        formFactor: FormFactor.desktop,
      ),
    );
    expect(r.variant.id, 'large-screen');
    expect(r.keys.first.unitCell, lessThanOrEqualTo(110 + 1e-6));
    expectSane(r);
  });

  test('every common screen gives a sane layout', () {
    final screens = [
      for (final (w, h) in [
        (320.0, 568.0),
        (375.0, 667.0),
        (440.0, 956.0),
        (360.0, 800.0),
        (412.0, 915.0),
        (820.0, 1180.0),
        (1024.0, 1366.0),
        (800.0, 600.0),
        (1440.0, 900.0),
        (300.0, 300.0),
      ]) ...[ScreenInfo(width: w, height: h), ScreenInfo(width: h, height: w)],
    ];
    for (final s in screens) {
      expectSane(resolveSkin(load(), s));
    }
  });

  test('labelRule: 1 unless the keyboard says 2', () {
    final j = jsonDecode(
      File('test/fixtures/voyager-default.json').readAsStringSync(),
    ) as Map<String, Object?>;
    expect(
      Skin.fromJson(j).keyboards.values.every((k) => k.labelRule == 1),
      isTrue,
    );
    for (final k in (j['keyboards']! as Map).values) {
      (k as Map)['labelRule'] = 2;
    }
    expect(
      Skin.fromJson(j).keyboards.values.every((k) => k.labelRule == 2),
      isTrue,
    );
    for (final k in (j['keyboards']! as Map).values) {
      (k as Map)['labelRule'] = 3;
    }
    expect(() => Skin.fromJson(j), throwsA(isA<SkinFormatException>()));
  });

  test('evenLabels: off unless the keyboard asks', () {
    final j = jsonDecode(
      File('test/fixtures/voyager-default.json').readAsStringSync(),
    ) as Map<String, Object?>;
    expect(
      Skin.fromJson(j).keyboards.values.every((k) => !k.evenLabels),
      isTrue,
    );
    for (final k in (j['keyboards']! as Map).values) {
      (k as Map)['evenLabels'] = true;
    }
    expect(
      Skin.fromJson(j).keyboards.values.every((k) => k.evenLabels),
      isTrue,
    );
    for (final k in (j['keyboards']! as Map).values) {
      (k as Map)['evenLabels'] = 'yes';
    }
    expect(() => Skin.fromJson(j), throwsA(isA<SkinFormatException>()));
  });

  test('labelFace: the strip keeps up with tall keys', () {
    Map<String, Object?> json(double labelFace) {
      final j = jsonDecode(
        File('test/fixtures/voyager-default.json').readAsStringSync(),
      ) as Map<String, Object?>;
      for (final k in (j['keyboards']! as Map).values) {
        (k as Map)['labelFace'] = labelFace;
      }
      return j;
    }

    const tablet = ScreenInfo(width: 1024, height: 1366);
    const phone = ScreenInfo(width: 390, height: 844);
    double ratio(Skin s, ScreenInfo screen) {
      final k = resolveSkin(s, screen).keys.first;
      return k.label.height / k.unitFace;
    }

    final off = Skin.fromJson(json(0)), on = Skin.fromJson(json(0.6));
    expect(ratio(on, tablet), greaterThanOrEqualTo(0.6 - 1e-6));
    expect(ratio(on, tablet), greaterThan(ratio(off, tablet)));
    // Where the strip from the width is already enough, nothing moves.
    expect(
      ratio(Skin.fromJson(json(0.1)), phone),
      closeTo(ratio(off, phone), 1e-9),
    );
    for (final screen in [
      tablet,
      phone,
      const ScreenInfo(width: 1366, height: 1024),
    ]) {
      expectSane(resolveSkin(on, screen));
    }
  });

  test('brackets and label spans are read and checked', () {
    Map<String, Object?> json() => jsonDecode(
      File('test/fixtures/voyager-default.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final j = json();
    ((j['keyboards']! as Map)['classic'] as Map)['brackets'] = [
      {
        'keys': ['32', '35'],
        'text': 'CLEAR',
      },
    ];
    (j['keys']! as Map)['11'] = {'labelSpan': 1.8};
    final s = Skin.fromJson(j);
    final b = s.keyboards['classic']!.brackets.single;
    expect((b.first, b.last, b.text), ('32', '35', 'CLEAR'));
    expect(s.keys['11']!.labelSpan, 1.8);
    expect(s.keyboards['classic']!.brackets, isNotEmpty);

    for (final (why, bracket) in [
      (
        'one key id',
        {
          'keys': ['32'],
          'text': 'CLEAR',
        },
      ),
      (
        'no such key',
        {
          'keys': ['32', '99'],
          'text': 'CLEAR',
        },
      ),
      (
        'two rows',
        {
          'keys': ['22', '35'],
          'text': 'CLEAR',
        },
      ),
      (
        'backwards',
        {
          'keys': ['35', '32'],
          'text': 'CLEAR',
        },
      ),
      (
        'no word',
        {
          'keys': ['32', '35'],
          'text': '  ',
        },
      ),
    ]) {
      final bad = json();
      ((bad['keyboards']! as Map)['classic'] as Map)['brackets'] = [bracket];
      expect(
        () => Skin.fromJson(bad),
        throwsA(isA<SkinFormatException>()),
        reason: why,
      );
    }
    for (final span in [0.5, 5, 1e999]) {
      final bad = json();
      (bad['keys']! as Map)['11'] = {'labelSpan': span};
      expect(
        () => Skin.fromJson(bad),
        throwsA(isA<SkinFormatException>()),
        reason: 'labelSpan $span',
      );
    }
  });

  test('keyboard sizes must be finite and in range', () {
    for (final (field, bad) in [
      ('labelFace', -2),
      ('labelFace', 1),
      ('labelFace', 1e999),
      ('labelStrip', -0.1),
      ('labelMin', -1),
      ('keyAspect', 0),
      ('gap', 1),
      ('minFace', -5),
    ]) {
      final j = jsonDecode(
        File('test/fixtures/voyager-default.json').readAsStringSync(),
      ) as Map<String, Object?>;
      ((j['keyboards']! as Map)['classic'] as Map)[field] = bad;
      expect(
        () => Skin.fromJson(j),
        throwsA(
          isA<SkinFormatException>().having(
            (e) => e.toString(),
            'message',
            contains(field),
          ),
        ),
        reason: '$field = $bad',
      );
    }
  });

  test('labelFace: natural height matches the layout at the top of range', () {
    final d = KeyboardDef(
      rows: 4,
      columns: 10,
      cells: const {},
      keyAspect: 1.15,
      labelStrip: 0.2,
      labelMin: 10,
      labelFace: 2 / 3,
      gap: 0,
      minFace: 10,
    );
    final h = keyboardNaturalHeight(d, 1000);
    expect(keyboardNaturalWidth(d, h), closeTo(1000, 1e-6));
  });

  test('labelFace: a keyboard laid out by height wants the width it uses', () {
    final d = KeyboardDef(
      rows: 4,
      columns: 10,
      cells: const {},
      keyAspect: 1.15,
      labelStrip: 0.2,
      labelMin: 10,
      labelFace: 0.6,
      gap: 0,
      minFace: 10,
    );
    final w = keyboardNaturalWidth(d, 400);
    expect(keyboardNaturalHeight(d, w), closeTo(400, 1e-6));
  });

  test('a key that is not a rectangle is refused with its location', () {
    expect(
      () => parse(
        '''{"formatVersion":1,"id":"x","keyboards":{"k":{"grid":["1 1","1 2"]}},
        "variants":[{"id":"v","layout":{"type":"keyboard","keyboard":"k"}}]}''',
      ),
      throwsA(
        isA<SkinFormatException>().having(
          (e) => e.toString(),
          'text',
          contains(r'$.keyboards.k.grid'),
        ),
      ),
    );
  });

  test('unknown keyboard and bad colour are reported', () {
    expect(
      () => parse(
        '''{"formatVersion":1,"id":"x","keyboards":{},
        "variants":[{"id":"v","layout":{"type":"keyboard","keyboard":"nope"}}]}''',
      ),
      throwsA(isA<SkinFormatException>()),
    );
    expect(
      () => parse(
        '''{"formatVersion":1,"id":"x","colors":{"a":"red"},"keyboards":{},
        "variants":[{"id":"v","layout":{"type":"display"}}]}''',
      ),
      throwsA(
        isA<SkinFormatException>().having((e) => e.path, 'path', r'$.colors.a'),
      ),
    );
  });

  test('variant rules: first match wins, last is the fallback', () {
    final s = parse(
      '''{"formatVersion":1,"id":"x","keyboards":{},"variants":[
      {"id":"duo","when":{"postures":["unfolded"]},"layout":{"type":"display"}},
      {"id":"tall","when":{"minAspect":1.5,"maxWidth":500},"layout":{"type":"display"}},
      {"id":"other","when":{"platforms":["windows"]},"layout":{"type":"display"}}]}''',
    );
    expect(s.variantFor(const ScreenInfo(width: 400, height: 800)).id, 'tall');
    expect(
      s.variantFor(const ScreenInfo(width: 600, height: 1000)).id,
      'other',
    );
    expect(
      s
          .variantFor(
            const ScreenInfo(
              width: 400,
              height: 800,
              posture: Posture.unfolded,
            ),
          )
          .id,
      'duo',
    );
  });
}
