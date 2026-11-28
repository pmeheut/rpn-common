import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:skin/skin.dart';

/// The family tokens the MENU theme reads, and the ones it falls back on.
const _menuTokens = ['body', 'key', 'legend', 'gold', 'blue', 'fKey', 'gKey'];

/// The app's own screens (MENU and its pages, dialogs) in the colours of the
/// calculator shown (family rule): the case colour as
/// background, the key colour for raised parts, the gold of the f labels as
/// the accent, the blue of the g labels as the second one, the key labels'
/// colour for text. It follows the theme and the model: Light gives a light
/// MENU, Amber an amber one.
///
/// Only family tokens are read. A skin without one still gets a MENU: no
/// gold or blue, the f or g key colour, else a plain amber or blue; no key
/// colour, the case lightened or darkened; no label colour, black or white.
/// Colours too close to their background are moved, the least needed,
/// towards black or white until they read: 4.5:1 for text, 3:1 for icons, accents and borders
/// ([menuThemeProblems] checks it).
ThemeData menuThemeFor(Skin s) => menuThemeFrom(s.colors);

/// [menuThemeFor] from a token → colour (0xAARRGGBB) map.
ThemeData menuThemeFrom(Map<String, int> colors) {
  final m = _menuColors(colors);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: m.gold,
        brightness: m.dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: m.gold,
        onPrimary: m.onGold,
        secondary: m.blue,
        onSecondary: m.onBlue,
        primaryContainer: m.key,
        onPrimaryContainer: m.text,
        // The chosen segment of a segmented button, a selected list line.
        secondaryContainer: m.chosen,
        onSecondaryContainer: m.text,
        surface: m.body,
        onSurface: m.text,
        onSurfaceVariant: m.textDim,
        surfaceContainerLowest: m.lowest,
        surfaceContainerLow: m.body,
        surfaceContainer: _mix(m.body, m.key, 0.35),
        surfaceContainerHigh: m.raised,
        surfaceContainerHighest: m.key,
        outline: m.outline,
        outlineVariant: _mix(m.text, m.body, 0.8),
      );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: m.body,
    // The icons of the MENU lines in the gold of the f labels.
    listTileTheme: ListTileThemeData(iconColor: m.gold),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: m.body,
      modalBackgroundColor: m.body,
    ),
  );
}

/// What [menuThemeFor] reads, to rebuild the theme only when it changes.
String menuThemeKey(Skin s) =>
    [for (final t in _menuTokens) s.colors[t] ?? '-'].join(',');

/// The pairs of [menuThemeFrom]'s theme that read below 4.5:1 (text) or
/// 3:1 (icons, accents, borders), as "what: ratio"; empty when all read.
/// For an app's tests: its skins under each of its themes.
List<String> menuThemeProblems(Map<String, int> colors) {
  final c = menuThemeFrom(colors).colorScheme;
  final out = <String>[];
  void need(String what, Color ink, Color bg, double min) {
    final r = contrastRatio(ink, bg);
    if (r < min - 0.005) out.add('$what: ${r.toStringAsFixed(2)}');
  }

  for (final (name, bg) in [
    ('case', c.surface),
    ('panel', c.surfaceContainerHighest),
    ('dialog', c.surfaceContainerHigh),
    ('lowest', c.surfaceContainerLowest),
  ]) {
    need('text on $name', c.onSurface, bg, 4.5);
    need('faint text on $name', c.onSurfaceVariant, bg, 4.5);
    need('accent on $name', c.primary, bg, 3);
    need('second accent on $name', c.secondary, bg, 3);
    // Borders, and the thumb of a switch that is off.
    need('border on $name', c.outline, bg, 3);
  }
  need('faint text on chosen', c.onSurfaceVariant, c.secondaryContainer, 4.5);
  need('border on chosen', c.outline, c.secondaryContainer, 3);
  need('text on accent', c.onPrimary, c.primary, 4.5);
  need('text on second accent', c.onSecondary, c.secondary, 4.5);
  need('text on chosen', c.onSecondaryContainer, c.secondaryContainer, 4.5);
  return out;
}

/// WCAG contrast ratio of two colours, 1 to 21.
double contrastRatio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

typedef _MenuColors = ({
  bool dark,
  Color body,
  Color key,
  Color raised,
  Color lowest,
  Color text,
  Color textDim,
  Color gold,
  Color onGold,
  Color blue,
  Color onBlue,
  Color chosen,
  Color outline,
});

_MenuColors _menuColors(Map<String, int> colors) {
  Color? tok(String t) => colors[t] == null ? null : Color(colors[t]!);
  final body = tok('body') ?? const Color(0xFF34383D);
  final dark = body.computeLuminance() < 0.4;
  final key = tok('key') ?? _mix(body, dark ? Colors.white : Colors.black, .15);
  final raised = _mix(body, key, 0.6);
  // The lowest surface goes away from the ink: darker under white text,
  // lighter under black, so it never takes contrast from the text.
  final whiteInk =
      contrastRatio(Colors.white, body) >= contrastRatio(Colors.black, body);
  final lowest = _mix(body, whiteInk ? Colors.black : Colors.white, 0.15);
  final grounds = [body, key, raised, lowest];
  final text = _readable(
    tok('legend') ?? (dark ? Colors.white : Colors.black),
    grounds,
    4.5,
  );
  final gold = _readable(
    tok('gold') ?? tok('fKey') ?? const Color(0xFFE6A23C),
    grounds,
    3,
  );
  final blue = _readable(
    tok('blue') ?? tok('gKey') ?? const Color(0xFF5EA8E8),
    grounds,
    3,
  );
  // The chosen segment: the key tinted with gold, as long as text reads.
  var chosen = key;
  for (var i = 7; i >= 0; i--) {
    chosen = _mix(key, gold, i * 0.05);
    if (contrastRatio(text, chosen) >= 4.5) break;
  }
  // Faint text and borders also sit on the chosen segment.
  final all = [...grounds, chosen];
  return (
    dark: dark,
    body: body,
    key: key,
    raised: raised,
    lowest: lowest,
    text: text,
    textDim: _readable(_mix(text, body, 0.28), all, 4.5),
    gold: gold,
    onGold: _onColor(gold),
    blue: blue,
    onBlue: _onColor(blue),
    chosen: chosen,
    outline: _readable(_mix(text, body, 0.55), all, 3),
  );
}

/// [c], moved the least towards white or black that makes it read [min]:1
/// on every one of [grounds]; when neither gets there, white or black,
/// whichever reads best on the worst ground.
Color _readable(Color c, List<Color> grounds, double min) {
  double worst(Color x) =>
      grounds.map((g) => contrastRatio(x, g)).reduce(math.min);
  for (var i = 0; i <= 20; i++) {
    for (final to in [Colors.white, Colors.black]) {
      final x = _mix(c, to, i / 20);
      if (worst(x) >= min) return x;
    }
  }
  return worst(Colors.white) >= worst(Colors.black)
      ? Colors.white
      : Colors.black;
}

/// Black or white, whichever reads better on [c].
Color _onColor(Color c) =>
    contrastRatio(Colors.white, c) >= contrastRatio(Colors.black, c)
    ? Colors.white
    : Colors.black;
