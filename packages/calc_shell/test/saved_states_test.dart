import 'dart:io';

import 'package:calc_shell/calc_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('calc-shell-states'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('save, list, rename, delete; names cleaned', () {
    final s = SavedStates(Directory('${dir.path}/states'));
    expect(s.list(), isEmpty);
    s.save('Physics 101', {
      'calc': {'x': 1},
    });
    s.save('../evil/name', {'calc': {}});
    expect(s.list(), unorderedEquals(['Physics 101', 'evilname']));
    expect(s.read('Physics 101')!['calc'], {'x': 1});
    s.rename('Physics 101', 'Physics');
    s.delete('evilname');
    expect(s.list(), ['Physics']);
    expect(s.read('nothing'), isNull);
  });

  test("the app's own file format", () {
    final s = SavedStates(
      dir,
      wrap: (st) => {'format': 'test-backup', 'state': st},
      unwrap: (t) => t.contains('test-backup') ? {'from': 'file'} : null,
    );
    s.save('A', {'x': 1});
    expect(
      File('${dir.path}/A.json').readAsStringSync(),
      contains('test-backup'),
    );
    expect(s.read('A'), {'from': 'file'});
  });

  testWidgets('the screen saves the current state and switches to one', (
    t,
  ) async {
    final s = SavedStates(dir);
    Map<String, Object?>? loaded;
    await t.pumpWidget(
      MaterialApp(
        home: SavedStatesScreen(
          states: s,
          current: () => {'x': 42},
          onLoad: (st) => loaded = st,
          replaced: 'Replaced, really.',
        ),
      ),
    );
    await t.tap(find.text('Save the current state'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Job A');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.tap(find.text('Job A'));
    await t.pumpAndSettle();
    expect(find.text('Replaced, really.'), findsOneWidget);
    await t.tap(find.text('Switch'));
    await t.pumpAndSettle();
    expect(loaded, {'x': 42});
  });

  test('names: any language kept, path characters dropped', () {
    expect(SavedStates.clean('Électronique'), 'Électronique');
    expect(SavedStates.clean('Prêt immo 2026'), 'Prêt immo 2026');
    expect(SavedStates.clean('物理 101'), '物理 101');
    expect(SavedStates.clean('a/b\\c:d*?"<>|\n\t.e'), 'abcde');
    expect(SavedStates.clean('  ../..  '), '');
    for (final n in ['CON', 'nul', 'Aux', 'COM1', 'lpt9', 'PRN']) {
      expect(SavedStates.reserved(n), isTrue, reason: n);
    }
    for (final n in ['CONSOLE', 'COM', 'Nullable', 'Prêt']) {
      expect(SavedStates.reserved(n), isFalse, reason: n);
    }
    final s = SavedStates(dir)..save('Électronique', {'x': 1});
    expect(s.list(), ['Électronique']);
    expect(s.read('Électronique'), {'x': 1});
  });

  Future<SavedStates> screen(WidgetTester t, [SavedStates? states]) async {
    final s = states ?? SavedStates(dir);
    await t.pumpWidget(
      MaterialApp(
        home: SavedStatesScreen(
          states: s,
          current: () => {'x': 42},
          onLoad: (_) {},
        ),
      ),
    );
    return s;
  }

  Future<void> named(WidgetTester t, String name) async {
    await t.enterText(find.byType(TextField), name);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
  }

  Future<void> more(WidgetTester t, String name, String item) async {
    await t.tap(find.byTooltip('More for "$name"'));
    await t.pumpAndSettle();
    await t.tap(find.text(item));
    await t.pumpAndSettle();
  }

  testWidgets('a Windows device name is refused, with a message', (t) async {
    final s = await screen(t);
    await t.tap(find.text('Save the current state'));
    await t.pumpAndSettle();
    await named(t, 'con');
    expect(find.text('"con" cannot be used as a name'), findsOneWidget);
    expect(s.list(), isEmpty);
  });

  testWidgets('a failed save says so instead of throwing', (t) async {
    final s = await screen(t, SavedStates(File('${dir.path}/f').asFolder()));
    await t.tap(find.text('Save the current state'));
    await t.pumpAndSettle();
    await named(t, 'A');
    expect(find.textContaining('Not done'), findsOneWidget);
    expect(s.list(), isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('duplicating an unreadable state says so', (t) async {
    final s = SavedStates(dir);
    File('${dir.path}/Broken.json').writeAsStringSync('not json');
    await screen(t, s);
    await more(t, 'Broken', 'Duplicate');
    expect(find.text('"Broken" cannot be read'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(s.list(), ['Broken']);
  });

  testWidgets('renaming in other capitals is a plain rename', (t) async {
    final s = SavedStates(dir)..save('work', {'x': 1});
    await screen(t, s);
    await more(t, 'work', 'Rename');
    await named(t, 'Work');
    expect(find.textContaining('Replace'), findsNothing);
    expect(s.list(), ['Work']);
    expect(s.read('Work'), {'x': 1});
  });

  testWidgets('Reset everything asks first', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    for (final (button, answer) in [('Cancel', false), ('Reset', true)]) {
      final asked = confirmResetEverything(ctx);
      await t.pumpAndSettle();
      expect(find.textContaining('Saved states are kept'), findsOneWidget);
      await t.tap(find.text(button));
      await t.pumpAndSettle();
      expect(await asked, answer);
    }
  });
}

extension on File {
  /// A plain file where the states' folder should be: nothing can be
  /// saved in it.
  Directory asFolder() {
    writeAsStringSync('');
    return Directory(path);
  }
}
