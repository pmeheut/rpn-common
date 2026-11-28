import 'package:calc_shell/calc_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

const _models = [
  (id: 'a', name: 'HP-10C'),
  (id: 'b', name: 'HP-11C'),
  (id: 'c', name: 'HP-12C'),
  (id: 'd', name: 'HP-15C'),
  (id: 'e', name: 'HP-16C'),
  (id: 'f', name: 'HP-25'),
  (id: 'g', name: 'HP-67'),
];

void main() {
  nameButtonTests();
  testWidgets('the popup lists the models, current checked', (t) async {
    String? picked;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => GestureDetector(
              onTapUp: (d) async => picked = await showModelPicker(
                c,
                at: d.globalPosition,
                models: _models,
                current: 'b',
              ),
              child: const Text('HP-11C'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('HP-11C'));
    await t.pumpAndSettle();
    final b = t.widget<CheckedPopupMenuItem<String>>(
      find.byKey(const Key('pick-model-b')),
    );
    expect(b.checked, isTrue);
    await t.tap(find.byKey(const Key('pick-model-g')));
    await t.pumpAndSettle();
    expect(picked, 'g');
  });

  testWidgets('the chips wrap and show every name in full', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final picked = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ModelChips(
            models: _models,
            current: 'a',
            onSelected: picked.add,
          ),
        ),
      ),
    );
    for (final m in _models) {
      expect(find.text(m.name), findsOneWidget);
    }
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const Key('model-d')));
    await t.tap(find.byKey(const Key('model-a')));
    expect(picked, ['d']);
  });
}

void nameButtonTests() {
  const models = [(id: 'a', name: 'HP-11C'), (id: 'b', name: 'HP-15C')];
  // Above the button, a calculator's own key handler, as in the apps: it
  // must never see the keys the button takes.
  final calculatorKeys = <LogicalKeyboardKey>[];
  Widget host(ValueChanged<String> pick) => MaterialApp(
    home: Scaffold(
      body: Focus(
        debugLabel: 'calculator',
        onKeyEvent: (_, e) {
          if (e is KeyDownEvent) calculatorKeys.add(e.logicalKey);
          return KeyEventResult.handled;
        },
        child: Center(
          child: ModelNameButton(
            name: 'HP-11C',
            models: models,
            current: 'a',
            onSelected: pick,
          ),
        ),
      ),
    ),
  );

  testWidgets('ModelNameButton: a tap opens the picker', (t) async {
    String? got;
    await t.pumpWidget(host((id) => got = id));
    await t.tap(find.byKey(const Key('model-name')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pick-model-b')));
    await t.pumpAndSettle();
    expect(got, 'b');
  });

  testWidgets('ModelNameButton: Enter or Space open it from the keyboard', (
    t,
  ) async {
    for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
      String? got;
      await t.pumpWidget(host((id) => got = id));
      // Focused as by Tab (the calculator's handler would take a real Tab).
      Focus.of(t.element(find.byKey(const Key('model-name')))).requestFocus();
      await t.pump();
      calculatorKeys.clear();
      await t.sendKeyEvent(key);
      expect(calculatorKeys, isEmpty, reason: '$key reached the calculator');
      await t.pumpAndSettle();
      expect(find.byKey(const Key('pick-model-b')), findsOneWidget);
      await t.tap(find.byKey(const Key('pick-model-b')));
      await t.pumpAndSettle();
      expect(got, 'b');
      // The keys are the calculator's again.
      await t.sendKeyEvent(LogicalKeyboardKey.digit7);
      expect(calculatorKeys, [LogicalKeyboardKey.digit7]);
    }
  });

  testWidgets('ModelNameButton: a button for a screen reader', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(host((_) {}));
    expect(
      t.getSemantics(find.byType(ModelNameButton)),
      matchesSemantics(
        label: 'HP-11C, change calculator',
        isButton: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    h.dispose();
  });

  testWidgets('ModelNameButton: no arrow with a single model', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: ModelNameButton(
          name: 'HP-11C',
          models: const [(id: 'a', name: 'HP-11C')],
          current: 'a',
          onSelected: (_) {},
        ),
      ),
    );
    expect(find.byIcon(Icons.arrow_drop_down), findsNothing);
  });

  testWidgets('ModelNameButton: just the name without models', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: ModelNameButton(
          name: 'HP-11C',
          models: [],
          current: 'a',
          onSelected: null,
        ),
      ),
    );
    expect(find.byIcon(Icons.arrow_drop_down), findsNothing);
  });
}
