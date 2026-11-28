import 'package:calc_shell/calc_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const items = [
  HelpItem(name: 'sin', text: 'Sine of X.', key: 23, section: 'Trigonometry'),
  HelpItem(
    name: 'SIN⁻¹',
    text: 'Arc sine of X.',
    key: 23,
    shift: 'f',
    keying: 'f sin',
    section: 'Trigonometry',
  ),
  HelpItem(
    name: 'FIX',
    text: 'Fixed decimals.',
    key: 7,
    shift: 'g',
    keying: 'g 7',
    section: 'Display',
  ),
];

Widget app(Widget home) => MaterialApp(
  theme: menuThemeFrom(const {
    'body': 0xFF34383D,
    'key': 0xFF555B62,
    'legend': 0xFFF4F4F2,
    'gold': 0xFFE8A93A,
    'blue': 0xFF7DB7F0,
  }),
  home: home,
);

void main() {
  testWidgets('lists the items under their sections, and searches', (t) async {
    await t.pumpWidget(app(const HelpScreen(title: 'Help', items: items)));
    expect(find.text('Trigonometry'), findsOneWidget);
    expect(find.text('Display'), findsOneWidget);
    expect(find.text('f sin'), findsOneWidget);
    await t.enterText(find.byKey(const Key('help-search')), 'arc');
    await t.pump();
    expect(find.text('SIN⁻¹'), findsOneWidget);
    expect(find.text('FIX'), findsNothing);
    await t.enterText(find.byKey(const Key('help-search')), 'zzz');
    await t.pump();
    expect(find.text('Nothing found'), findsOneWidget);
  });

  test('search folds case and accents', () {
    expect(helpFold('Résumé ŒUVRE'), 'resume oeuvre');
    expect(
      helpFold('Łódź Šibenik Doğan Erdős ılık'),
      'lodz sibenik dogan erdos ilik',
    );
  });

  testWidgets('each line reads as one label', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(app(const HelpScreen(title: 'Help', items: items)));
    expect(
      find.bySemanticsLabel(RegExp(r'FIX\s+g 7\s+Fixed decimals\.')),
      findsOneWidget,
    );
    h.dispose();
  });

  testWidgets('f in the gold, g in the blue of the theme', (t) async {
    await t.pumpWidget(app(const HelpScreen(title: 'Help', items: items)));
    final scheme = Theme.of(t.element(find.text('FIX'))).colorScheme;
    Color? colorOf(String s) => t.widget<Text>(find.text(s)).style?.color;
    expect(colorOf('SIN⁻¹'), scheme.primary);
    expect(colorOf('FIX'), scheme.secondary);
  });

  testWidgets('Tap a key closes the page and calls back', (t) async {
    var asked = false;
    await t.pumpWidget(
      app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showHelpScreen(
              context,
              title: 'Help',
              items: items,
              onAskKey: () => asked = true,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('help-tap-a-key')));
    await t.pumpAndSettle();
    expect(asked, isTrue);
    expect(find.byType(HelpScreen), findsNothing);
  });
}
