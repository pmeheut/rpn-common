// Characters typed with Option (Mac) or AltGr (Windows: Ctrl+Alt) are
// characters: "\\" is ⌥⇧/ on a French Mac and AltGr-8 on a French PC.
// With Cmd, or Ctrl alone, the key's label is used instead.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shortcuts/shortcuts.dart';
import 'package:skin_renderer/skin_renderer.dart';

void main() {
  testWidgets('Option and AltGr characters, Cmd and Ctrl chords', (t) async {
    final got = <Chord>[];
    await t.pumpWidget(
      Focus(
        autofocus: true,
        onKeyEvent: (_, e) {
          if (e is KeyDownEvent) {
            if (chordOf(e) case final c?) got.add(c);
          }
          return KeyEventResult.handled;
        },
        child: const SizedBox(),
      ),
    );
    Future<void> press(
      List<LogicalKeyboardKey> mods,
      LogicalKeyboardKey key,
      String? ch,
    ) async {
      for (final m in mods) {
        await t.sendKeyDownEvent(m);
      }
      await t.sendKeyDownEvent(key, character: ch);
      await t.sendKeyUpEvent(key);
      for (final m in mods.reversed) {
        await t.sendKeyUpEvent(m);
      }
    }

    const alt = LogicalKeyboardKey.altLeft,
        ctrl = LogicalKeyboardKey.controlLeft;
    const shift = LogicalKeyboardKey.shiftLeft,
        meta = LogicalKeyboardKey.metaLeft;
    // French Mac: ⌥⇧/ types "\".
    await press([alt, shift], LogicalKeyboardKey.slash, '\\');
    // French PC: AltGr-8 (Ctrl+Alt) types "\".
    await press([ctrl, alt], LogicalKeyboardKey.digit8, '\\');
    // Plain "/", and ":" (⇧. on a German layout, plain on AZERTY).
    await press([], LogicalKeyboardKey.slash, '/');
    await press([shift], LogicalKeyboardKey.period, ':');
    // Cmd-S and Ctrl-S stay chords on the key, whatever character comes.
    await press([meta], LogicalKeyboardKey.keyS, 's');
    await press([ctrl], LogicalKeyboardKey.keyS, 's');
    // Alt-Enter (R/S) stays a named key.
    await press([alt], LogicalKeyboardKey.enter, null);
    expect(got, [
      const Chord('\\'),
      const Chord('\\'),
      const Chord('/'),
      const Chord(':'),
      const Chord('s', ctrl: true),
      const Chord('s', ctrl: true),
      const Chord('Enter', alt: true),
    ]);
  });
}
