import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skin/skin.dart';
import 'package:skin_renderer/skin_renderer.dart';

void main() {
  final skin = Skin(
    id: 't',
    name: 't',
    models: const [],
    colors: const {},
    keyStyles: const {},
    keys: const {},
    keyboards: const {},
    variants: const [],
  );
  const two = SwitchDef(
    id: 'prgm-run',
    positions: ['PRGM', 'RUN'],
    state: 'programMode',
  );
  const three = SwitchDef(
    id: 'mode',
    positions: ['PRGM', 'TIMER', 'RUN'],
    state: 'mode',
  );

  Future<List<int>> pump(
    WidgetTester t,
    SwitchDef d,
    int at, {
    bool accept = true,
  }) async {
    final asked = <int>[];
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 300,
            height: 40,
            child: SkinSwitch(
              def: d,
              skin: skin,
              position: at,
              onChanged: (p) {
                asked.add(p);
                return accept;
              },
            ),
          ),
        ),
      ),
    );
    return asked;
  }

  testWidgets('a label goes to its position; the track to the next', (t) async {
    var asked = await pump(t, three, 0);
    await t.tap(find.text('RUN'));
    expect(asked, [2]);
    asked = await pump(t, three, 2);
    await t.tap(find.text('RUN'));
    expect(asked, isEmpty, reason: 'already there');
    asked = await pump(t, two, 0);
    await t.tap(find.text('RUN'));
    expect(asked, [1]);
  });

  testWidgets('a refused move leaves the slider (no state of its own)', (
    t,
  ) async {
    final asked = await pump(t, two, 0, accept: false);
    await t.tap(find.text('RUN'));
    await t.pump();
    expect(asked, [1]);
    final s = t.widget<SkinSwitch>(find.byType(SkinSwitch));
    expect(s.position, 0);
  });

  testWidgets('semantics: the label, the value, increase and decrease', (
    t,
  ) async {
    final h = t.ensureSemantics();
    await pump(t, three, 1);
    expect(
      t.getSemantics(find.byType(SkinSwitch)),
      matchesSemantics(
        label: 'PRGM–TIMER–RUN switch',
        value: 'TIMER',
        hasIncreaseAction: true,
        hasDecreaseAction: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    h.dispose();
  });

  testWidgets('a slow drag moves by its distance', (t) async {
    final asked = await pump(t, two, 0);
    final g = await t.startGesture(
      t.getCenter(
        find.byWidgetPredicate(
          (w) => w is GestureDetector && w.onHorizontalDragEnd != null,
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(5, 0));
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pump(const Duration(milliseconds: 500)); // stopped before release
    await g.up();
    expect(asked, [1]);
  });

  testWidgets('the keyboard: arrows one stop, Space the next', (t) async {
    final asked = await pump(t, three, 1);
    Focus.of(t.element(find.byType(LayoutBuilder))).requestFocus();
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    expect(asked, [0, 2, 2]);
  });

  testWidgets('stays small in a big place', (t) async {
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SkinSwitch(
          def: two,
          skin: skin,
          position: 0,
          onChanged: (_) => true,
        ),
      ),
    );
    final h = t.getSize(find.byType(FittedBox)).height;
    expect(h, SkinSwitch.height * 1.5);
  });
}
