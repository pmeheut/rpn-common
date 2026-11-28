import 'package:skin/skin.dart';

/// The family colour themes: Original, Light, Night and
/// Amber, the same in every app, then each app's extras. A theme replaces
/// some of a skin's colour tokens; choosing one is one undoable change of
/// the skin, and colours changed by hand afterwards are further changes.
class FamilyTheme {
  const FamilyTheme(this.id, this.name, this.summary, this.colors);

  /// Saved in settings and skin files: never change one.
  final String id;
  final String name, summary;

  /// Family token → colour (0xAARRGGBB). A token a skin does not have is
  /// not added to it.
  final Map<String, int> colors;

  @override
  String toString() => 'FamilyTheme($id)';
}

/// The family tokens, with what each paints, in the order a colour editor
/// shows them. Every skin of the family uses these names (or maps its own
/// onto them, see [themedColors]'s `aliases`).
const familyTokens = <String, String>{
  // Case and keys.
  'body': 'Case',
  'key': 'Keys',
  'keyTop': 'Keys, top edge',
  'digitKey': 'Digit keys',
  'digitKeyTop': 'Digit keys, top edge',
  'legend': 'Key labels',
  // Shifted labels and shift keys.
  'gold': 'f labels (gold)',
  'blue': 'g labels (blue)',
  'fKey': 'f key',
  'gKey': 'g key',
  'shiftInk': 'f and g key labels',
  'hKey': 'h key',
  'hInk': 'h key label',
  // Two-tone keyboards: dark top rows, light lower keys. The names come
  // from the first skins that had them (HP Classics' Spice series, 31E/32E),
  // kept because they are saved in users' skins.
  'spiceKey': 'Dark keys',
  'spiceKeyTop': 'Dark keys, top edge',
  'spiceLight': 'Light keys',
  'spiceLightTop': 'Light keys, top edge',
  'spiceInk': 'Light key labels',
  'spiceBlueInk': 'Light keys, g labels',
  // Displays: LCD (Voyager, the 42S dot matrix), LED, readable panel.
  'lcd': 'Display background',
  'lcdInk': 'Display text',
  'lcdDim': 'Display, faint text',
  'lcdF': 'Display, f indicator',
  'lcdG': 'Display, g indicator',
  'led': 'LED window',
  'ledInk': 'LED digits',
  'ledGhost': 'LED digits, unlit',
  'panel': 'Readable display background',
  'panelInk': 'Readable display text',
  'panelDim': 'Readable display, faint text',
  'switchTrack': 'Slide switch, slot',
  'switchThumb': 'Slide switch, slider',
};

/// The four themes every app has, in this order.
abstract final class FamilyThemes {
  /// The skin's own colours.
  static const original = FamilyTheme(
    'original',
    'Original',
    "The calculator's own colours",
    {},
  );

  // Off-white and warm grey rather than white, the gold and blue labels
  // darkened to stay readable on the case (5.1:1 and 5.3:1).
  static const light = FamilyTheme('light', 'Light', 'A light case and keys', {
    'body': 0xFFD9D5CC,
    'key': 0xFFE9E6DF,
    'keyTop': 0xFFF1EEE8,
    'digitKey': 0xFFEEEBE4,
    'digitKeyTop': 0xFFF5F3EE,
    'legend': 0xFF1E1E1E,
    'gold': 0xFF7A4B00,
    'blue': 0xFF1A5296,
    'fKey': 0xFFE8A53A,
    'gKey': 0xFF5A9BE0,
    // The dark top rows turn light grey, so the dark labels stay readable.
    'spiceKey': 0xFFC9C5BC,
    'spiceKeyTop': 0xFFD3CFC6,
    'spiceLight': 0xFFEEEBE4,
    'spiceLightTop': 0xFFF5F3EE,
    'spiceInk': 0xFF1E1E1E,
    'spiceBlueInk': 0xFF174A88, // 5.1:1 on spiceKey
    'lcd': 0xFFE8ECDD,
    'lcdInk': 0xFF141810,
    'lcdDim': 0xFF7A8070,
    'lcdF': 0xFF8A5600, // 5.1:1 on lcd
    'lcdG': 0xFF1F5FA8,
    'panel': 0xFFE8E5DD,
    'panelInk': 0xFF141414,
    'panelDim': 0xFF7A7A72,
    'switchTrack': 0xFF3A3A3A,
    'switchThumb': 0xFFF0F0F0,
  });

  static const night = FamilyTheme(
    'night',
    'Night',
    'Black case, dimmer displays for the dark',
    {
      'body': 0xFF000000,
      'key': 0xFF191A1C,
      'keyTop': 0xFF222326,
      'digitKey': 0xFF26272A,
      'digitKeyTop': 0xFF2E2F33,
      'legend': 0xFFD8D8D8,
      'gold': 0xFFFFB300,
      'blue': 0xFF4FC3F7,
      'fKey': 0xFFFFA000,
      'gKey': 0xFF29A3F0,
      'spiceKey': 0xFF191A1C,
      'spiceKeyTop': 0xFF222326,
      'spiceLight': 0xFF2E2F33,
      'spiceLightTop': 0xFF36373B,
      'spiceInk': 0xFFD8D8D8,
      'spiceBlueInk': 0xFF7FB2EA,
      'lcd': 0xFF0C100C,
      'lcdInk': 0xFF8CF58C,
      'lcdDim': 0xFF4C7A4C,
      'lcdF': 0xFFFFB300,
      'lcdG': 0xFF4FC3F7,
      // LEDs stay red, dimmed (HP Classics, 2026-11-26).
      'led': 0xFF0A0202,
      'ledInk': 0xFFB02414,
      'ledGhost': 0xFF140404,
      'panel': 0xFF000000,
      'panelInk': 0xFFD0301E,
      'panelDim': 0xFF7A2418,
      // A dim slider: no bright spot in the dark.
      'switchTrack': 0xFF0A0A0A,
      'switchThumb': 0xFF5A5A5A,
    },
  );

  static const amber = FamilyTheme(
    'amber',
    'Amber',
    'A dark case, the display in amber',
    {
      'body': 0xFF1E1B18,
      'key': 0xFF34302B,
      'keyTop': 0xFF403B35,
      'digitKey': 0xFF403B35,
      'digitKeyTop': 0xFF4A443D,
      'spiceKey': 0xFF34302B,
      'spiceKeyTop': 0xFF403B35,
      'lcd': 0xFF1A1206,
      'lcdInk': 0xFFFFB238,
      'lcdDim': 0xFF8A6424,
      'lcdF': 0xFFFFD27A,
      'lcdG': 0xFF8FC4FF,
      // LED digits stay red: a look decision not taken (HP Classics).
      'panel': 0xFF1A1206,
      'panelInk': 0xFFFFB238,
      'panelDim': 0xFF8A6424,
      'switchTrack': 0xFF0E0C0A,
      'switchThumb': 0xFF8A8074,
    },
  );

  static const all = [original, light, night, amber];
}

/// One app's themes: the four family ones, then [extras]; [defaultId] when
/// nothing was chosen; [renamed] maps ids (and names) saved by earlier
/// versions onto today's, e.g. `{'voyager': 'original'}`.
class ThemeSet {
  const ThemeSet({
    this.extras = const [],
    this.defaultId = 'original',
    this.renamed = const {},
  });

  final List<FamilyTheme> extras;
  final String defaultId;
  final Map<String, String> renamed;

  List<FamilyTheme> get all => [...FamilyThemes.all, ...extras];

  FamilyTheme get defaultTheme => byId(defaultId);

  /// The theme saved as [id] (an id or a name, any case, old ones renamed),
  /// or null when unknown.
  FamilyTheme? find(Object? id) {
    var key = '${id ?? ''}'.trim().toLowerCase();
    key = renamed[key] ?? key;
    for (final t in all) {
      if (t.id == key || t.name.toLowerCase() == key) return t;
    }
    return null;
  }

  /// The theme saved as [id], or the default.
  FamilyTheme byId(Object? id) =>
      find(id) ??
      all.firstWhere((t) => t.id == defaultId, orElse: () => all.first);
}

/// `#RRGGBB` for a colour.
String hexOf(int c) =>
    '#${(c & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// The colour for `#RRGGBB` or `RRGGBB`, or null.
int? parseHex(String s) {
  final h = s.trim().replaceFirst('#', '');
  if (h.length != 6) return null;
  final n = int.tryParse(h, radix: 16);
  return n == null ? null : 0xFF000000 | n;
}

/// A skin's colours ([base], as in its file) with [theme]'s on top. Only
/// the tokens the skin has are set; [aliases] maps a skin's own token
/// names onto family ones (`{'menuKey': 'key'}`).
Map<String, Object?> themedColors(
  Map<String, Object?> base,
  FamilyTheme theme, {
  Map<String, String> aliases = const {},
}) => {
  for (final e in base.entries)
    e.key: switch (theme.colors[aliases[e.key] ?? e.key]) {
      final int c => hexOf(c),
      null => e.value,
    },
};

Map<String, Object?> _base(SkinDocument d) =>
    (d.base['colors'] as Map?)?.cast<String, Object?>() ?? {};

/// The label of a theme change. App history: earlier versions of Pioneer
/// and Voyager wrote 'Colours: Night', which is still read.
const _label = 'Theme: ';
const _oldLabel = 'Colours: ';

/// Sets [theme]'s colours on [doc], as one change.
void applyTheme(
  SkinDocument doc,
  FamilyTheme theme, {
  Map<String, String> aliases = const {},
  String author = 'user',
}) => doc.set(
  const ['colors'],
  themedColors(_base(doc), theme, aliases: aliases),
  '$_label${theme.name}',
  author: author,
);

/// The theme last chosen in [doc] (its last switched-on change of all the
/// colours at once). With none (never chosen, or the history merged away),
/// the skin shows its own colours: [set]'s default when that theme changes
/// no colour, else Original.
FamilyTheme themeOf(SkinDocument doc, ThemeSet set) =>
    _lastTheme(doc, set)?.$1 ?? _untouched(set);

FamilyTheme _untouched(ThemeSet set) =>
    set.defaultTheme.colors.isEmpty ? set.defaultTheme : FamilyThemes.original;

(FamilyTheme, SkinChange)? _lastTheme(SkinDocument doc, ThemeSet set) {
  for (final c in doc.changes.reversed) {
    if (!c.enabled || c.pathText != 'colors') continue;
    final name = c.label.startsWith(_label)
        ? c.label.substring(_label.length)
        : c.label.startsWith(_oldLabel)
        ? c.label.substring(_oldLabel.length)
        : null;
    if (name == null) return null;
    final t = set.find(name);
    return t == null ? null : (t, c);
  }
  return null;
}

/// Brings a theme chosen with an earlier version up to date: a renamed
/// theme (Voyager's old Classic → Original) or changed family colours. True
/// when [doc] was changed (one new change, so it can be undone).
bool migrateTheme(
  SkinDocument doc,
  ThemeSet set, {
  Map<String, String> aliases = const {},
}) {
  final found = _lastTheme(doc, set);
  if (found == null) return false;
  final (theme, change) = found;
  final want = themedColors(_base(doc), theme, aliases: aliases);
  final now = change.value;
  final renamed = change.label != '$_label${theme.name}';
  final same =
      now is Map &&
      now.length == want.length &&
      want.entries.every(
        (e) => '${now[e.key]}'.toUpperCase() == '${e.value}'.toUpperCase(),
      );
  if (same && !renamed) return false;
  // Colours the user changed one by one after choosing the theme: the new
  // whole-colours change goes after them, so they are set again after it,
  // with their values and labels.
  final at = doc.changes.lastIndexOf(change);
  final tweaks = <String, SkinChange>{
    for (final c in doc.changes.skip(at + 1))
      if (c.enabled && c.path.length == 2 && c.path.first == 'colors')
        '${c.path[1]}': c,
  };
  applyTheme(doc, theme, aliases: aliases, author: change.author);
  for (final t in tweaks.values) {
    doc.set(t.path, t.value, t.label, author: t.author);
  }
  return true;
}

/// The colours of [doc]'s theme, token by token (to tell which colours were
/// changed by hand afterwards).
Map<String, int> themeColorValues(
  SkinDocument doc,
  ThemeSet set, {
  Map<String, String> aliases = const {},
}) => {
  for (final e in themedColors(
    _base(doc),
    themeOf(doc, set),
    aliases: aliases,
  ).entries)
    if (parseHex('${e.value}') case final int c) e.key: c,
};

/// The colours of [doc] changed by hand since its theme was chosen: token →
/// colour now. Empty when the skin shows exactly its theme.
Map<String, int> customColors(
  SkinDocument doc,
  ThemeSet set, {
  Map<String, String> aliases = const {},
}) {
  final ref = themeColorValues(doc, set, aliases: aliases);
  return {
    for (final e in doc.skin.colors.entries)
      if (ref[e.key] != null && ref[e.key] != e.value) e.key: e.value,
  };
}

/// The theme [doc] shows exactly, or null when its colours were changed by
/// hand (or set as a whole by something other than a theme): 'custom'.
FamilyTheme? exactThemeOf(
  SkinDocument doc,
  ThemeSet set, {
  Map<String, String> aliases = const {},
}) {
  if (customColors(doc, set, aliases: aliases).isNotEmpty) return null;
  final last = doc.changes.reversed
      .where((c) => c.enabled && c.pathText == 'colors')
      .firstOrNull;
  if (last != null && _lastTheme(doc, set) == null) return null;
  return themeOf(doc, set);
}
