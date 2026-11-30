/// Computer-keyboard shortcuts shared by the RPN apps (Voyager, Pioneer,
/// Classic): one table by *function*, so a function has the same key in every
/// app. Based on the mnemonic scheme of the WP 34S Qt emulator (same author),
/// chosen for the apps on 2026-11-25.
///
/// An app turns its keys' legends into a [ShortcutMap]; the Flutter side turns
/// a key event into a [Chord] (skin_renderer's `chordOf`).
library;

/// A key on the computer keyboard: a typed character (lower case for
/// letters) or a named key ('Enter', 'Backspace', 'Escape', 'Tab', 'Insert',
/// 'Page Up', 'Page Down', 'Arrow Up', 'Arrow Down', 'Arrow Left',
/// 'Arrow Right', 'F1'…), with modifiers. Shift on a letter or a symbol is
/// part of the character itself and not recorded.
class Chord {
  const Chord(
    this.key, {
    this.shift = false,
    this.ctrl = false,
    this.alt = false,
  });
  final String key;
  final bool shift, ctrl, alt;

  /// Whether [key] is a typed character (not a named key).
  bool get isCharacter => key.length == 1;

  @override
  bool operator ==(Object other) =>
      other is Chord &&
      other.key == key &&
      other.shift == shift &&
      other.ctrl == ctrl &&
      other.alt == alt;
  @override
  int get hashCode => Object.hash(key, shift, ctrl, alt);
  @override
  String toString() => label;

  /// The chord as a skin writes it: `[ctrl+][alt+][shift+]key` (`q`, `\\`,
  /// `alt+Enter`, `Page Down`).
  String get spec =>
      '${ctrl ? 'ctrl+' : ''}${alt ? 'alt+' : ''}${shift ? 'shift+' : ''}$key';

  /// A chord from its [spec]; null when [s] is empty. Modifier prefixes are
  /// read in any case; a single character is always the key itself (`+`).
  static Chord? parse(String s) {
    var rest = s;
    var ctrl = false, alt = false, shift = false;
    while (rest.length > 1) {
      final l = rest.toLowerCase();
      if (l.startsWith('ctrl+')) {
        ctrl = true;
      } else if (l.startsWith('alt+')) {
        alt = true;
      } else if (l.startsWith('shift+')) {
        shift = true;
      } else {
        break;
      }
      rest = rest.substring(rest.indexOf('+') + 1);
    }
    if (rest.isEmpty) return null;
    // Shift is part of a typed character (see the class comment).
    return Chord(rest, ctrl: ctrl, alt: alt, shift: shift && rest.length > 1);
  }

  /// How the chord is shown in a hint: `Q`, `⇧F` (a capital), `⏎`, `⇧⏎`,
  /// `PgDn`.
  String get label {
    final name = switch (key) {
      'Enter' => '⏎',
      'Backspace' => '⌫',
      'Escape' => 'Esc',
      'Tab' => 'Tab',
      'Insert' => 'Ins',
      'Page Up' => 'PgUp',
      'Page Down' => 'PgDn',
      'Arrow Up' => '↑',
      'Arrow Down' => '↓',
      'Arrow Left' => '←',
      'Arrow Right' => '→',
      _ when key.length == 1 && key != key.toLowerCase() => '⇧$key',
      _ => key.length == 1 ? key.toUpperCase() : key,
    };
    return '${ctrl ? '⌃' : ''}${alt ? '⌥' : ''}${shift ? '⇧' : ''}$name';
  }
}

/// The shared table: function → chords, the first being the one shown in
/// hints. Function names are the canonical legends ([canonicalFunction]).
final Map<String, List<Chord>> shortcutTable = Map.unmodifiable(
  <String, List<Chord>>{
    // Entry and stack.
    'ENTER': [Chord('Enter')],
    'CHS': [Chord('p'), Chord('m'), Chord('n')],
    'EEX': [Chord('e')],
    'x⇄y': [Chord('<'), Chord('>')],
    'R↓': [Chord('Page Down')],
    'R↑': [Chord('Page Up')],
    '←': [Chord('Backspace'), Chord('Arrow Left')],
    'LSTx': [Chord('l')],
    'Σ+': [Chord('Insert')],
    for (final d in ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'])
      d: [Chord(d)],
    '.': [Chord('.'), Chord(',')],
    '+': [Chord('+')],
    '-': [Chord('-')],
    '×': [Chord('*')],
    '÷': [Chord('/')],
    // Shifts and memory.
    'shift': [Chord('Tab')],
    'f': [Chord('f')],
    'g': [Chord('g')],
    'h': [Chord('h')],
    'STO': [Chord('s')],
    'RCL': [Chord('r')],
    // Programs.
    'R/S': [
      Chord('Enter', shift: true),
      Chord('Enter', ctrl: true),
      Chord('Enter', alt: true),
    ],
    'SST': [Chord('Arrow Down')],
    'BST': [Chord('Arrow Up')],
    'GTO': [Chord('t')],
    'GSB': [Chord('x')],
    'P/R': [Chord('`')],
    'ON': [Chord('Escape')],
    '→': [Chord('Arrow Right')],
    // Label keys and complex.
    'A': [Chord('a')],
    'B': [Chord('b')],
    'C': [Chord('c')],
    'D': [Chord('d')],
    'E': [Chord('v'), Chord('E')],
    'F': [Chord('F')],
    'CPX': [Chord('i')],
    // Free letters, by legend.
    '√x': [Chord('q')],
    'SIN': [Chord('j')],
    'COS': [Chord('o')],
    'TAN': [Chord('u')],
    'yˣ': [Chord('y'), Chord('^')],
    'eˣ': [Chord('w')],
    '10ˣ': [Chord('z')],
    // ':' too, typed without AltGr or Option on every common layout.
    '1/x': [Chord('\\'), Chord(':')],
    '%': [Chord('%')],
    'DSP': [Chord('k')],
    // Time value of money (12C, Classic's financial models): capitals, as
    // every lower-case letter is taken. N, I, P, M and V were free in every
    // app (2026-11-30); a capital nothing claims falls back to its lower case.
    'n': [Chord('N')],
    'i': [Chord('I')],
    'PV': [Chord('P')],
    'PMT': [Chord('M')],
    'FV': [Chord('V')],
  },
);

/// Functions whose key is what is printed on it: no hint.
const _obvious = {
  '0',
  '1',
  '2',
  '3',
  '4',
  '5',
  '6',
  '7',
  '8',
  '9',
  '.',
  '+',
  '-',
  '×',
  '÷',
};

/// Keys reserved for soft-menu keys (42S); no function in [shortcutTable].
const menuKeys = ['F1', 'F2', 'F3', 'F4', 'F5', 'F6'];

/// Chords the apps' menu bar answers (calc_shell's familyMenuBar), as the
/// calculator keyboard reads them: ⌘ on a Mac and Ctrl elsewhere are both
/// `ctrl`, and with Ctrl a letter's Shift is not recorded (a chord cannot
/// tell Ctrl+Shift+Z from Ctrl+Z), so `ctrl+z` is Undo and Redo alike.
/// Everywhere: Undo, Redo (Ctrl+Y), Copy, Paste, Select All, Settings (⌘,),
/// so a skin keeps working on every computer. On the Mac also Quit, Hide,
/// Hide Others, Minimize; on Windows Exit (Alt+F4). No calculator function
/// may have them there: the shortcut editor and the AI's change_skin refuse
/// them.
const menuBarChords = {
  'ctrl+z': 'Undo and Redo',
  'ctrl+y': 'Redo',
  'ctrl+c': 'Copy',
  'ctrl+v': 'Paste',
  'ctrl+a': 'Select All',
  'ctrl+,': 'Settings',
};

/// [menuBarChords] that only the Mac's menu bar has.
const macMenuBarChords = {
  'ctrl+q': 'Quit',
  'ctrl+h': 'Hide',
  'ctrl+alt+h': 'Hide Others',
  'ctrl+m': 'Minimize',
};

/// [menuBarChords] that only Windows' menu bar has.
const windowsMenuBarChords = {'alt+F4': 'Exit'};

/// The menu-bar item [c] belongs to ("Undo and Redo") on the computer
/// [os] names (as dart:io's `Platform.operatingSystem`: 'macos',
/// 'windows', 'linux'…), or null when it is free for a calculator
/// function. With Ctrl a letter is read as the key, in lower case:
/// `ctrl+Z` is `ctrl+z`.
String? menuBarUse(Chord c, String os) {
  final k = c.ctrl && c.isCharacter
      ? Chord(c.key.toLowerCase(), ctrl: true, alt: c.alt)
      : c;
  return _common[k] ??
      switch (os) {
        'macos' => _mac[k],
        'windows' => _windows[k],
        _ => null,
      };
}

Map<Chord, String> _parsed(Map<String, String> m) => {
  for (final e in m.entries) Chord.parse(e.key)!: e.value,
};
final _common = _parsed(menuBarChords),
    _mac = _parsed(macMenuBarChords),
    _windows = _parsed(windowsMenuBarChords);

/// The table's name for a key legend, or null when the table has none.
/// Different models print the same function differently (`←`, `BSP`, `CLx`
/// on the back-arrow key; `x≷y`, `x<>y`; `·` for the point).
String? canonicalFunction(String legend) {
  final l = legend.trim();
  const alias = {
    'BSP': '←',
    'CLx': '←',
    '⌫': '←',
    'x≷y': 'x⇄y',
    'x<>y': 'x⇄y',
    'X<>Y': 'x⇄y',
    'xy': 'x⇄y',
    '·': '.',
    '−': '-',
    '*': '×',
    '/': '÷',
    'LST x': 'LSTx',
    'LAST x': 'LSTx',
    'LASTx': 'LSTx',
    'XEQ': 'GSB',
    'EXIT': 'ON',
    'ENTER↑': 'ENTER',
    'R/S ': 'R/S',
    '+/−': 'CHS',
    '+/-': 'CHS',
    'R↑ ': 'R↑',
    'Rv': 'R↓',
    'R^': 'R↑',
    'DSP ': 'DSP',
    'ROLL': 'R↓',
  };
  if (alias.containsKey(l)) return alias[l];
  if (shortcutTable.containsKey(l)) return l;
  // Some models print names in lower case (the HP-25's sin, cos, tan);
  // single letters stay case-sensitive (f is a shift, F a hex digit).
  if (l.length > 1) return _byUpper[l.toUpperCase()];
  return null;
}

final _byUpper = {
  for (final k in shortcutTable.keys)
    if (k.length > 1) k.toUpperCase(): k,
};

/// One key of an app's keyboard: its id and its printed legends.
typedef KeyLegends = ({
  String id,
  String primary,
  String f,
  String g,
  String h,
});

/// An app's shortcuts: which key presses each chord stands for, and which
/// chord to show on each key.
class ShortcutMap {
  ShortcutMap._(this._presses, this._hints, this.functions);

  /// Builds the map from the keyboard's legends. A function printed on a key
  /// face is one press; on a shifted legend it is [fKey] / [gKey] / [hKey]
  /// then the key. Face legends win over shifted ones. [overrides] maps a
  /// function to key presses for anything the legends do not say (the
  /// 11C's A–E are f + the top-row keys, and so on).
  ///
  /// [custom] is the user's own keys (a skin's `shortcuts`): function →
  /// chords, replacing that function's defaults; `[]` takes its keys away.
  /// Any legend on the keyboard may be given keys, not only the table's.
  /// A chord the user gave wins over a default one.
  factory ShortcutMap.fromLegends(
    Iterable<KeyLegends> keys, {
    String? fKey,
    String? gKey,
    String? hKey,
    Map<String, List<String>> overrides = const {},
    Map<String, List<Chord>> custom = const {},
  }) {
    final byFunction = <String, List<String>>{};
    final hintKey = <String, String>{}; // function → key id that shows it
    void put(
      String legend,
      List<String> presses,
      String keyId, {
      bool face = false,
    }) {
      final fn = canonicalFunction(legend) ?? legend.trim();
      if (fn.isEmpty || presses.contains('')) return;
      if (face || !byFunction.containsKey(fn)) {
        byFunction[fn] = presses;
        if (face) hintKey[fn] = keyId;
      }
    }

    final list = keys.toList();
    for (final k in list) {
      put(k.primary, [k.id], k.id, face: true);
    }
    for (final k in list) {
      if (fKey != null) put(k.f, [fKey, k.id], k.id);
      if (gKey != null) put(k.g, [gKey, k.id], k.id);
      if (hKey != null) put(k.h, [hKey, k.id], k.id);
    }
    byFunction.addAll(overrides);
    // The shift key answers to both its own letter and Tab.
    // The shift keys answer to their letters (f, g, h) whatever their
    // legend (an arrow, a blank key), and the first one to Tab too.
    if (fKey != null) {
      byFunction.putIfAbsent('shift', () => [fKey]);
      byFunction.putIfAbsent('f', () => [fKey]);
    }
    if (gKey != null) byFunction.putIfAbsent('g', () => [gKey]);
    if (hKey != null) byFunction.putIfAbsent('h', () => [hKey]);
    final mine = {
      for (final e in custom.entries)
        (canonicalFunction(e.key) ?? e.key.trim()): e.value,
    };
    List<Chord> chordsOf(String fn) =>
        mine[fn] ?? shortcutTable[fn] ?? const <Chord>[];
    final presses = <Chord, List<String>>{};
    // The user's chords first, so they win over the defaults.
    for (final first in [true, false]) {
      for (final e in byFunction.entries) {
        if (mine.containsKey(e.key) != first) continue;
        for (final c in chordsOf(e.key)) {
          presses.putIfAbsent(c, () => e.value);
        }
      }
    }
    bool own(String fn, Chord c) =>
        presses[c]?.join(' ') == byFunction[fn]?.join(' ');
    final hints = <String, Chord>{
      for (final e in hintKey.entries)
        if (!_obvious.contains(e.key) || mine.containsKey(e.key))
          e.value: ?chordsOf(e.key).where((c) => own(e.key, c)).firstOrNull,
    };
    return ShortcutMap._(presses, hints, {
      for (final e in byFunction.entries)
        e.key: (
          presses: e.value,
          chords: [
            for (final c in chordsOf(e.key))
              if (own(e.key, c)) c,
          ],
          defaults: shortcutTable[e.key] ?? const <Chord>[],
          changed: mine.containsKey(e.key),
        ),
    });
  }

  final Map<Chord, List<String>> _presses;
  final Map<String, Chord> _hints;

  /// Every function on the keyboard, for a screen that edits the keys: the
  /// key presses it stands for, its chords now (those another function took
  /// left out), the family's defaults, and whether the user changed it.
  final Map<
    String,
    ({
      List<String> presses,
      List<Chord> chords,
      List<Chord> defaults,
      bool changed,
    })
  >
  functions;

  /// The key presses [c] stands for, or null. While [textEntry] is on
  /// (ALPHA entry, a letter prompt), every typed character is left to the
  /// app: only named keys (Enter, Backspace, Escape, arrows, F keys…) match.
  List<String>? pressesFor(Chord c, {bool textEntry = false}) {
    if (textEntry && c.isCharacter && !c.ctrl && !c.alt) return null;
    return _presses[c] ??
        (c.isCharacter && c.key != c.key.toLowerCase()
            ? _presses[Chord(c.key.toLowerCase(), ctrl: c.ctrl, alt: c.alt)]
            : null);
  }

  /// What to type on the computer for [presses] (key ids), as shown in the
  /// documentation: its own chord (`L` for g ENTER = LAST x) or, failing
  /// that, the chords of each press in turn (`F Q`). Null when a press has
  /// none.
  String? typing(List<String> presses) {
    final own = _byPresses[presses.join(' ')];
    if (own != null) return own.label;
    if (presses.length < 2) return null;
    final parts = [for (final p in presses) _byPresses[p]?.label];
    return parts.contains(null) ? null : parts.join(' ');
  }

  late final Map<String, Chord> _byPresses = () {
    final m = <String, Chord>{};
    for (final e in _presses.entries) {
      m.putIfAbsent(e.value.join(' '), () => e.key);
    }
    return m;
  }();

  /// The chord shown on key [keyId] (its face function's first chord).
  Chord? hintFor(String keyId) => _hints[keyId];

  /// Every key's hint label, by key id.
  Map<String, String> get hintLabels => {
    for (final e in _hints.entries) e.key: e.value.label,
  };
}
