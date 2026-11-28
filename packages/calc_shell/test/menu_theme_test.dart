import 'dart:convert';
import 'dart:io';

import 'package:calc_shell/calc_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skin/skin.dart';

/// The frozen skins of each era (see themes_test.dart).
const fixtures = [
  'voyager-default',
  'pioneer-default',
  'pioneer-32sii',
  'woodstock-default',
  'hp67-default',
];

Map<String, int> colorsOf(String name, FamilyTheme t) {
  final base = jsonDecode(
    File('test/fixtures/$name.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final colors = (base['colors']! as Map).cast<String, Object?>();
  return {
    for (final e in themedColors(colors, t).entries)
      e.key: ?parseHex('${e.value}'),
  };
}

void main() {
  // MENU and its pages must read on every era's skin in every family theme.
  for (final name in fixtures) {
    for (final t in FamilyThemes.all) {
      test('$name in ${t.name}: MENU readable', () {
        expect(menuThemeProblems(colorsOf(name, t)), isEmpty);
      });
    }
  }

  test('the calculator colours are kept when they read', () {
    final c = menuThemeFrom(colorsOf('voyager-default', FamilyThemes.original))
        .colorScheme;
    expect(c.surface, const Color(0xFF34383D));
    expect(c.surfaceContainerHighest, const Color(0xFF555B62));
    expect(c.onSurface, const Color(0xFFF4F4F2));
    expect(c.primary, const Color(0xFFE8A93A));
    expect(c.secondary, const Color(0xFF7DB7F0));
  });

  test('it follows the theme: Light gives a light MENU', () {
    final light = menuThemeFrom(
      colorsOf('voyager-default', FamilyThemes.light),
    );
    final original = menuThemeFrom(
      colorsOf('voyager-default', FamilyThemes.original),
    );
    expect(light.colorScheme.brightness, Brightness.light);
    expect(original.colorScheme.brightness, Brightness.dark);
  });

  group('a skin lacking a token still gets a readable MENU', () {
    for (final missing in [
      ['blue'],
      ['gold', 'blue'],
      ['gold', 'blue', 'fKey', 'gKey'],
      ['key'],
      ['legend'],
      ['body', 'key', 'legend', 'gold', 'blue'],
    ]) {
      for (final t in FamilyThemes.all) {
        test('without ${missing.join(', ')}, ${t.name}', () {
          final c = colorsOf('woodstock-default', t)
            ..removeWhere((k, _) => missing.contains(k));
          expect(menuThemeProblems(c), isEmpty);
        });
      }
    }
    test('no blue: the g key colour', () {
      final c = colorsOf('hp67-default', FamilyThemes.original)..remove('blue');
      final noG = {...c}..remove('gKey');
      final withG = menuThemeFrom(c).colorScheme.secondary;
      expect(withG, isNot(menuThemeFrom(noG).colorScheme.secondary));
      expect(withG.b, greaterThan(withG.r));
    });
  });

  test('colours too faint are made readable', () {
    // Labels and gold nearly the colour of the case.
    final c = {
      'body': 0xFF808080,
      'key': 0xFF888888,
      'legend': 0xFF909090,
      'gold': 0xFF8A8A80,
      'blue': 0xFF80808A,
    };
    expect(menuThemeProblems(c), isEmpty);
  });

  test('the key changes only with the colours read', () {
    final base = jsonDecode(
      File('test/fixtures/voyager-default.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final d = SkinDocument(name: 'v', baseId: 'v', base: base);
    final before = menuThemeKey(d.skin);
    d.set(const ['colors', 'lcd'], '#000000', 'Display');
    expect(menuThemeKey(d.skin), before);
    d.set(const ['colors', 'gold'], '#FF0000', 'Gold');
    expect(menuThemeKey(d.skin), isNot(before));
  });
}
