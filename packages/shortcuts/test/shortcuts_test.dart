import 'package:shortcuts/shortcuts.dart';
import 'package:test/test.dart';

KeyLegends k(String id, String p, [String f = '', String g = '']) =>
    (id: id, primary: p, f: f, g: g, h: '');

void main() {
  final m = ShortcutMap.fromLegends(
    [
      k('11', '√x', 'A', 'x²'),
      k('16', 'CHS'),
      k('21', 'SST', 'LBL', 'BST'),
      k('35', '←', '', 'CLx'),
      k('36', 'ENTER', 'RAN#', 'LSTx'),
      k('42', 'f'),
      k('43', 'g'),
      k('48', '·'),
    ],
    fKey: '42',
    gKey: '43',
  );

  test('face functions are one press, shifted ones two', () {
    expect(m.pressesFor(const Chord('q')), ['11']);
    expect(m.pressesFor(const Chord('a')), ['42', '11']);
    expect(m.pressesFor(const Chord('l')), ['43', '36']);
    expect(m.pressesFor(const Chord('Arrow Up')), ['43', '21']);
    expect(m.pressesFor(const Chord('Arrow Down')), ['21']);
  });

  test('aliases and the face legend win', () {
    // CLx is the g function of ←, but ← (Backspace) stays one press.
    expect(m.pressesFor(const Chord('Backspace')), ['35']);
    expect(m.pressesFor(const Chord(',')), ['48']);
    expect(m.pressesFor(const Chord('n')), ['16']);
    expect(m.pressesFor(const Chord('Tab')), ['42']);
  });

  test('upper case letters fall back to lower case', () {
    expect(m.pressesFor(const Chord('Q')), ['11']);
    expect(m.pressesFor(const Chord('Z')), isNull);
  });

  test('text entry leaves typed characters to the app', () {
    expect(m.pressesFor(const Chord('q'), textEntry: true), isNull);
    expect(m.pressesFor(const Chord('5'), textEntry: true), isNull);
    expect(m.pressesFor(const Chord('Enter'), textEntry: true), ['36']);
  });

  test('hints show the face function', () {
    expect(m.hintFor('11')!.label, 'Q');
    expect(m.hintFor('36')!.label, '⏎');
    expect(m.hintFor('42')!.label, 'F');
    expect(m.hintFor('48'), isNull); // the point: obvious
    expect(const Chord('F').label, '⇧F');
  });

  test('no function uses the menu keys, and no chord is used twice', () {
    final seen = <Chord, String>{};
    for (final e in shortcutTable.entries) {
      for (final c in e.value) {
        expect(menuKeys, isNot(contains(c.key)));
        expect(seen[c], isNull, reason: '$c in ${seen[c]} and ${e.key}');
        seen[c] = e.key;
      }
    }
  });

  test('names match in any case, single letters do not', () {
    expect(canonicalFunction('sin'), 'SIN');
    expect(canonicalFunction('Enter'), 'ENTER');
    expect(canonicalFunction('f'), 'f');
    expect(canonicalFunction('F'), 'F');
  });

  test('shift keys answer to f, g, h whatever their legend', () {
    final p = ShortcutMap.fromLegends(
      [k('S1', '⇧'), k('S2', ''), k('X', 'XEQ')],
      fKey: 'S1',
      gKey: 'S2',
    );
    expect(p.pressesFor(const Chord('f')), ['S1']);
    expect(p.pressesFor(const Chord('Tab')), ['S1']);
    expect(p.pressesFor(const Chord('g')), ['S2']);
    expect(p.pressesFor(const Chord('x')), ['X']);
  });

  test('typing: the function\'s own chord, else press by press', () {
    expect(m.typing(['43', '36']), 'L'); // LAST x
    expect(m.typing(['42', '11']), 'A');
    expect(m.typing(['43', '11']), 'G Q'); // x², no chord of its own
    expect(m.typing(['36']), '⏎');
  });

  test('1/x answers to \\ and to :, which every layout types plainly', () {
    final r = ShortcutMap.fromLegends([k('15', '1/x')]);
    expect(r.pressesFor(const Chord('\\')), ['15']);
    expect(r.pressesFor(const Chord(':')), ['15']);
    expect(r.hintFor('15'), const Chord('\\'));
  });

  test('chords as a skin writes them', () {
    for (final c in const [
      Chord('q'),
      Chord('\\'),
      Chord('+'),
      Chord('Enter', alt: true),
      Chord('Page Down'),
      Chord('Enter', ctrl: true, shift: true),
    ]) {
      expect(Chord.parse(c.spec), c, reason: c.spec);
    }
    expect(Chord.parse('ALT+Enter'), const Chord('Enter', alt: true));
    expect(Chord.parse('shift+q'), const Chord('q'));
    expect(Chord.parse(''), isNull);
  });

  test('the user\'s keys replace the defaults and win over them', () {
    final u = ShortcutMap.fromLegends(
      [k('11', '√x', 'A', 'x²'), k('15', '1/x'), k('42', 'f'), k('43', 'g')],
      fKey: '42',
      gKey: '43',
      custom: {
        // q now gives 1/x (it was √x); x² (no default key) gets alt+q.
        '1/x': [const Chord('q')],
        'x²': [const Chord('q', alt: true)],
        // √x keeps nothing else: its only default was taken.
      },
    );
    expect(u.pressesFor(const Chord('q')), ['15']);
    expect(u.pressesFor(const Chord('\\')), isNull);
    expect(u.pressesFor(const Chord('q', alt: true)), ['43', '11']);
    expect(u.hintFor('15'), const Chord('q'));
    expect(u.hintFor('11'), isNull);
    final f = u.functions;
    expect(f['1/x']!.changed, isTrue);
    expect(f['1/x']!.defaults, [const Chord('\\'), const Chord(':')]);
    expect(f['√x']!.chords, isEmpty);
    expect(f['√x']!.changed, isFalse);
    expect(f['x²']!.presses, ['43', '11']);
    // [] takes a function's keys away.
    final none = ShortcutMap.fromLegends([k('15', '1/x')], custom: {'1/x': []});
    expect(none.pressesFor(const Chord('\\')), isNull);
  });

  test('the menu bar\'s chords are no key of the shared table', () {
    for (final s in [
      ...menuBarChords.keys,
      ...macMenuBarChords.keys,
      ...windowsMenuBarChords.keys,
    ]) {
      expect(Chord.parse(s), isNotNull, reason: s);
    }
    for (final os in ['macos', 'windows', 'linux']) {
      for (final e in shortcutTable.entries) {
        for (final c in e.value) {
          expect(menuBarUse(c, os), isNull, reason: '${e.key}: ${c.spec}');
        }
      }
    }
    const z = Chord('z', ctrl: true), q = Chord('q', ctrl: true);
    expect(menuBarUse(z, 'linux'), 'Undo and Redo');
    expect(
      menuBarUse(const Chord('Z', ctrl: true), 'windows'),
      'Undo and Redo',
    );
    expect(menuBarUse(const Chord('z'), 'macos'), isNull);
    expect(menuBarUse(q, 'macos'), 'Quit');
    expect(menuBarUse(q, 'windows'), isNull);
    const altF4 = Chord('F4', alt: true);
    expect(menuBarUse(altF4, 'windows'), 'Exit');
    expect(menuBarUse(altF4, 'macos'), isNull);
  });

  test('the financial keys are capitals: N, I, P, M, V', () {
    final fin = ShortcutMap.fromLegends(
      [
        k('11', 'n', 'AMORT', '12×'),
        k('12', 'i', 'INT', '12÷'),
        k('13', 'PV'),
        k('14', 'PMT'),
        k('15', 'FV'),
        k('16', 'CHS'),
        k('42', 'f'),
        k('43', 'g'),
      ],
      fKey: '42',
      gKey: '43',
    );
    expect(fin.pressesFor(const Chord('N')), ['11']);
    expect(fin.pressesFor(const Chord('I')), ['12']);
    expect(fin.pressesFor(const Chord('P')), ['13']);
    expect(fin.pressesFor(const Chord('M')), ['14']);
    expect(fin.pressesFor(const Chord('V')), ['15']);
    // Lower case n stays CHS; the hints show the capitals.
    expect(fin.pressesFor(const Chord('n')), ['16']);
    expect(fin.hintFor('11')?.label, '⇧N');
    expect(fin.hintFor('14')?.label, '⇧M');
    // Without the financial keys a capital still falls back (N is CHS).
    expect(m.pressesFor(const Chord('N')), ['16']);
  });
}
