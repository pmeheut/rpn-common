import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:calc_shell/calc_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skin/skin.dart';

/// Frozen copies of each era's skin (Voyager, 42S, 32SII, Woodstock with
/// Spice, 67), so a family theme is checked on every one.
const fixtures = [
  'voyager-default',
  'pioneer-default',
  'pioneer-32sii',
  'woodstock-default',
  'hp67-default',
];

Map<String, Object?> load(String name) =>
    jsonDecode(File('test/fixtures/$name.json').readAsStringSync())
        as Map<String, Object?>;

SkinDocument doc(String name) =>
    SkinDocument(name: name, baseId: name, base: load(name));

double _lum(int c) {
  double ch(int v) {
    final s = v / 255;
    return s <= 0.03928
        ? s / 12.92
        : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * ch((c >> 16) & 255) +
      0.7152 * ch((c >> 8) & 255) +
      0.0722 * ch(c & 255);
}

/// WCAG contrast ratio, 1 to 21.
double contrast(int a, int b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// Every label-on-background pair a skin draws, named for the report:
/// key legends on their faces, f labels on the case, g labels on the face
/// (or on the case when the skin puts them above the key), display text.
Map<String, (String, String)> pairs(Map<String, Object?> skin) {
  final colors = (skin['colors']! as Map).cast<String, Object?>();
  final out = <String, (String, String)>{};
  final styles = (skin['keyStyles'] as Map?)?.cast<String, Object?>() ?? {};
  for (final e in styles.entries) {
    final s = (e.value! as Map).cast<String, Object?>();
    final face = '${s['face']}';
    final above = s['gAbove'] == true;
    out['${e.key}: legend'] = ('${s['legend']}', face);
    // Keys drawn with a lighter top: the legend sits across both.
    if (s['faceTop'] case final top?) {
      out['${e.key}: legend on top'] = ('${s['legend']}', '$top');
    }
    // The f and g keys carry no shifted labels of their own.
    if (face == 'fKey' || face == 'gKey') continue;
    out['${e.key}: f label'] = ('${s['legendF']}', 'body');
    out['${e.key}: g label'] = ('${s['legendG']}', above ? 'body' : face);
  }
  for (final (ink, bg) in [
    ('lcdInk', 'lcd'),
    ('ledInk', 'led'),
    ('panelInk', 'panel'),
    ('hInk', 'hKey'),
    ('switchThumb', 'switchTrack'),
  ]) {
    if (colors.containsKey(ink)) out[ink] = (ink, bg);
  }
  // Slide switch labels, on the case.
  final switches = (skin['switches'] as Map?)?.cast<String, Object?>() ?? {};
  for (final e in switches.entries) {
    final ink = '${(e.value! as Map)['ink'] ?? 'legend'}';
    out['switch ${e.key}'] = (ink, 'body');
  }
  return out;
}

void main() {
  const set = ThemeSet(
    extras: [
      FamilyTheme('blue', 'Blue', 'Blue case', {'body': 0xFF1B2A44}),
    ],
    renamed: {'voyager': 'original', 'classic': 'original'},
  );

  test('the family themes come first, in order, then the extras', () {
    expect(
      [for (final t in set.all) t.id],
      ['original', 'light', 'night', 'amber', 'blue'],
    );
    expect(set.defaultTheme, FamilyThemes.original);
    expect(
      const ThemeSet(defaultId: 'nonsense').defaultTheme,
      FamilyThemes.original,
      reason: 'an unknown default falls back to the first theme',
    );
  });

  test('saved ids: old ones renamed, names and case accepted', () {
    expect(set.byId('voyager'), FamilyThemes.original);
    expect(set.byId('Classic'), FamilyThemes.original);
    expect(set.byId('NIGHT'), FamilyThemes.night);
    expect(set.byId('Amber'), FamilyThemes.amber);
    expect(set.byId('blue').name, 'Blue');
    expect(set.find('nonsense'), isNull);
    expect(set.byId('nonsense'), FamilyThemes.original);
  });

  test('a theme sets only the tokens a skin has; aliases map others', () {
    final base = {'body': '#111111', 'menuKey': '#222222'};
    expect(themedColors(base, FamilyThemes.light), {
      'body': '#D9D5CC',
      'menuKey': '#222222',
    });
    expect(
      themedColors(base, FamilyThemes.light, aliases: {'menuKey': 'key'}),
      {'body': '#D9D5CC', 'menuKey': '#E9E6DF'},
    );
  });

  test('applying a theme is one change; undo goes back', () {
    final d = doc('voyager-default');
    expect(themeOf(d, set), FamilyThemes.original);
    expect(exactThemeOf(d, set), FamilyThemes.original);
    applyTheme(d, FamilyThemes.night);
    expect(exactThemeOf(d, set), FamilyThemes.night);
    expect(d.changes, hasLength(1));
    expect(themeOf(d, set), FamilyThemes.night);
    expect(d.skin.colors['body'], 0xFF000000);
    // A colour changed by hand is a further change; the theme stays.
    d.set(const ['colors', 'body'], '#101010', 'Case');
    expect(themeOf(d, set), FamilyThemes.night);
    expect(themeColorValues(d, set)['body'], 0xFF000000);
    expect(customColors(d, set), {'body': 0xFF101010});
    expect(exactThemeOf(d, set), isNull, reason: 'custom');
    d.undo();
    d.undo();
    expect(themeOf(d, set), FamilyThemes.original);
    expect(d.skin.colors['body'], 0xFF34383D);
  });

  test('an old theme is migrated: renamed, or its colours updated', () {
    final d = doc('voyager-default');
    // Voyager's old "Classic" theme, as saved by an earlier version.
    d.set(
      const ['colors'],
      {
        ...(load('voyager-default')['colors']! as Map).cast<String, Object?>(),
        'body': '#26231F',
      },
      'Colours: Classic',
    );
    expect(migrateTheme(d, set), isTrue);
    expect(themeOf(d, set), FamilyThemes.original);
    expect(d.skin.colors['body'], 0xFF34383D);
    expect(d.changes.last.label, 'Theme: Original');
    expect(migrateTheme(d, set), isFalse, reason: 'up to date now');

    // Night saved with an older Night colour.
    final n = doc('voyager-default');
    final old = themedColors(
      (load('voyager-default')['colors']! as Map).cast(),
      FamilyThemes.night,
    );
    n.set(const ['colors'], {...old, 'legend': '#FFFFFF'}, 'Colours: Night');
    expect(migrateTheme(n, set), isTrue);
    expect(n.skin.colors['legend'], 0xFFD8D8D8);
  });

  group('migrating keeps colours changed by hand', () {
    Map<String, Object?> oldClassic() => {
      ...(load('voyager-default')['colors']! as Map).cast<String, Object?>(),
      'body': '#26231F',
    };

    test('theme, then a colour changed: the colour stays', () {
      final d = doc('voyager-default');
      d.set(const ['colors'], oldClassic(), 'Colours: Classic');
      d.set(const ['colors', 'legend'], '#123456', 'Key labels');
      expect(migrateTheme(d, set), isTrue);
      expect(d.skin.colors['legend'], 0xFF123456);
      expect(d.skin.colors['body'], 0xFF34383D, reason: 'Original now');
      expect(themeOf(d, set), FamilyThemes.original);
      expect(customColors(d, set), {'legend': 0xFF123456});
      expect(migrateTheme(d, set), isFalse);
    });

    test('a colour changed, then the theme: the theme wins, as before', () {
      final d = doc('voyager-default');
      d.set(const ['colors', 'legend'], '#123456', 'Key labels');
      d.set(const ['colors'], oldClassic(), 'Colours: Classic');
      expect(migrateTheme(d, set), isTrue);
      expect(d.skin.colors['legend'], 0xFFF4F4F2);
      expect(customColors(d, set), isEmpty);
    });

    test('a colour changed then switched off is not brought back', () {
      final d = doc('voyager-default');
      d.set(const ['colors'], oldClassic(), 'Colours: Classic');
      d.set(const ['colors', 'legend'], '#123456', 'Key labels');
      d.setEnabled(1, false);
      expect(migrateTheme(d, set), isTrue);
      expect(d.skin.colors['legend'], 0xFFF4F4F2);
    });
  });

  test('never chosen: the default when it changes nothing, else Original', () {
    final d = doc('voyager-default');
    const red = FamilyTheme('led', 'Red LED', '', {});
    const paper = FamilyTheme('paper', 'Paper', '', {'panel': 0xFFE4E1D8});
    expect(themeOf(d, const ThemeSet(extras: [red], defaultId: 'led')), red);
    expect(
      themeOf(d, const ThemeSet(extras: [paper], defaultId: 'paper')),
      FamilyThemes.original,
    );
    expect(
      exactThemeOf(d, const ThemeSet(extras: [paper], defaultId: 'paper')),
      FamilyThemes.original,
    );
  });

  // No family theme may make a label unreadable on any era's skin: each
  // pair keeps at least 3:1, or the original's contrast when that is lower,
  // and never under 2:1 whatever the original (a poor original is no excuse
  // for a theme to be poor too).
  for (final name in fixtures) {
    for (final t in FamilyThemes.all) {
      test('$name in ${t.name}: every label readable', () {
        final base = load(name);
        final colors = (base['colors']! as Map).cast<String, Object?>();
        final themed = themedColors(colors, t);
        int c(Map<String, Object?> m, String k) => parseHex('${m[k]}')!;
        final weak = <String>[];
        for (final e in pairs(base).entries) {
          final (ink, bg) = e.value;
          // A token the skin names but does not define is a skin error.
          expect(colors, contains(ink), reason: '${e.key} in $name');
          expect(colors, contains(bg), reason: '${e.key} in $name');
          final now = contrast(c(themed, ink), c(themed, bg));
          final was = contrast(c(colors, ink), c(colors, bg));
          if (now < math.max(2.0, math.min(3.0, was)) - 0.01) {
            weak.add(
              '${e.key}: ${now.toStringAsFixed(2)} (was '
              '${was.toStringAsFixed(2)})',
            );
          }
        }
        expect(weak, isEmpty);
      });
    }
  }
}
