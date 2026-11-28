import 'package:calc_shell/calc_shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortcuts/shortcuts.dart';

KeyLegends k(String id, String p) => (id: id, primary: p, f: '', g: '', h: '');

void main() {
  testWidgets('add a key, take it from another function, reset', (t) async {
    final saved = <Map<String, List<String>>>[];
    ShortcutMap build(Map<String, List<String>> custom) =>
        ShortcutMap.fromLegends(
          [k('11', '√x'), k('15', '1/x')],
          custom: {
            for (final e in custom.entries)
              e.key: [for (final s in e.value) ?Chord.parse(s)],
          },
        );
    await t.pumpWidget(
      MaterialApp(
        home: ShortcutEditor(
          build: build,
          custom: const {},
          onChanged: saved.add,
        ),
      ),
    );
    expect(find.text('Reset to defaults'), findsOneWidget);
    // 1/x: add q, which √x has.
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('shortcut-1/x')),
        matching: find.byTooltip('Add a key'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Press a key'), findsOneWidget);
    // Tab is ignored and Escape cancels: nothing changes.
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Press a key'), findsNothing);
    expect(saved, isEmpty);
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('shortcut-1/x')),
        matching: find.byTooltip('Add a key'),
      ),
    );
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await t.pumpAndSettle();
    expect(find.text('Q is already √x'), findsOneWidget);
    await t.tap(find.text('Give it'));
    await t.pumpAndSettle();
    expect(saved.last, {
      '√x': <String>[],
      '1/x': ['\\', ':', 'q'],
    });
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('shortcut-√x')),
        matching: find.text('No key'),
      ),
      findsOneWidget,
    );
    // Remove ":" from 1/x with its chip's ×.
    await t.tap(find.byTooltip('Remove :'));
    await t.pumpAndSettle();
    expect(saved.last['1/x'], ['\\', 'q']);
    await t.tap(find.text('Reset to defaults'));
    await t.pumpAndSettle();
    expect(saved.last, isEmpty);
    expect(find.text('Q'), findsOneWidget); // √x's again
  });

  testWidgets('a chord of the menu bar is refused, with the reason', (t) async {
    final saved = <Map<String, List<String>>>[];
    await t.pumpWidget(
      MaterialApp(
        home: ShortcutEditor(
          build: (custom) => ShortcutMap.fromLegends([k('15', '1/x')]),
          custom: const {},
          onChanged: saved.add,
        ),
      ),
    );
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('shortcut-1/x')),
        matching: find.byTooltip('Add a key'),
      ),
    );
    await t.pumpAndSettle();
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(find.text("⌃Z is the menu bar's Undo and Redo"), findsOneWidget);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(saved, isEmpty);
  });
}
