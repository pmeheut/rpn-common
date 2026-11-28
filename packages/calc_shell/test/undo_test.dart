import 'package:calc_shell/calc_shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A calculator reduced to one number, its state that number as text.
class _Calc {
  var x = 0;
  var running = false;
  late final history = CalcUndo(
    snapshot: () => '$x',
    restore: (s) => x = int.parse(s),
    busy: () => running,
    depth: 3,
  );
}

void main() {
  test('undo, redo, a new change forgets the redo', () {
    final c = _Calc();
    expect((c.history.canUndo, c.history.undo()), (false, false));
    c.history.record(() => c.x = 1);
    c.history.record(() => c.x = 2);
    expect(c.history.undo(), isTrue);
    expect(c.x, 1);
    expect(c.history.redo(), isTrue);
    expect(c.x, 2);
    c.history.undo();
    c.history.record(() => c.x = 5);
    expect(c.history.canRedo, isFalse);
    c.history.undo();
    expect(c.x, 1);
  });

  test('no change kept: the same state, a running program', () {
    final c = _Calc();
    c.history.record(() {}); // a shift key
    expect(c.history.canUndo, isFalse);
    expect(
      () => c.history.record(() => throw StateError('no')),
      throwsA(isA<StateError>()),
    );
    expect(c.history.canUndo, isFalse);
  });

  test('the key that starts a program is kept; nothing while it runs', () {
    final c = _Calc()..x = 3;
    c.history.record(() {
      c.x = 4; // the program's first step
      c.running = true; // R/S
    });
    expect(c.history.canUndo, isTrue);
    c.history.record(() => c.x = 9); // while it runs
    c.running = false; // it stops
    expect(c.history.undo(), isTrue);
    expect(c.x, 3); // before the run
    expect(c.history.canUndo, isFalse);
  });

  test('at most depth states; clear', () {
    final c = _Calc();
    for (var i = 1; i <= 5; i++) {
      c.history.record(() => c.x = i);
    }
    var n = 0;
    while (c.history.undo()) {
      n++;
    }
    expect((n, c.x), (3, 2));
    c.history.clear();
    expect((c.history.canUndo, c.history.canRedo), (false, false));
  });

  test('listeners hear each change', () {
    final c = _Calc();
    var heard = 0;
    c.history.addListener(() => heard++);
    c.history
      ..record(() => c.x = 1)
      ..record(() {})
      ..undo()
      ..redo();
    expect(heard, 3);
  });

  testWidgets('⌘Z / Ctrl-Z, with Shift, and Ctrl-Y', (t) async {
    final done = <String>[];
    await t.pumpWidget(
      Focus(
        autofocus: true,
        onKeyEvent: (_, e) =>
            CalcUndo.handleKey(
              e,
              onUndo: () => done.add('undo'),
              onRedo: () => done.add('redo'),
            )
            ? KeyEventResult.handled
            : KeyEventResult.ignored,
        child: const SizedBox(),
      ),
    );
    Future<void> chord(
      List<LogicalKeyboardKey> mods,
      LogicalKeyboardKey k,
    ) async {
      for (final m in mods) {
        await t.sendKeyDownEvent(m);
      }
      await t.sendKeyEvent(k);
      for (final m in mods.reversed) {
        await t.sendKeyUpEvent(m);
      }
    }

    const meta = LogicalKeyboardKey.metaLeft,
        ctrl = LogicalKeyboardKey.controlLeft,
        shift = LogicalKeyboardKey.shiftLeft;
    await chord([meta], LogicalKeyboardKey.keyZ);
    await chord([ctrl], LogicalKeyboardKey.keyZ);
    await chord([meta, shift], LogicalKeyboardKey.keyZ);
    await chord([ctrl], LogicalKeyboardKey.keyY);
    await chord([], LogicalKeyboardKey.keyZ); // a plain z is the app's
    expect(done, ['undo', 'undo', 'redo', 'redo']);
  });

  testWidgets(
    'MENU: Undo greyed with nothing to undo, Redo only when there is',
    (t) async {
      final c = _Calc();
      List<MenuEntry> lines() =>
          c.history.menuEntries(onUndo: () {}, onRedo: () {}, shortcuts: true);
      final [undo] = lines(); // no Redo line yet
      expect(undo.enabled!(), isFalse);
      expect(undo.summary!(), 'Nothing to undo');
      c.history.record(() => c.x = 1);
      expect(undo.enabled!(), isTrue);
      expect(undo.summary!(), contains('Z)'));
      c.history.undo();
      final [_, redo] = lines();
      expect((redo.title, redo.enabled!()), ('Redo', true));
    },
  );
}
