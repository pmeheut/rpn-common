import 'package:calc_shell/calc_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final log = <String>[];
  final setting = ValueNotifier(false);

  List<MenuEntry> entries() => [
    MenuEntry.about(() => log.add('about')),
    MenuEntry.page(
      id: 'display',
      slot: MenuSlot.display,
      icon: Icons.smartphone,
      title: 'Display',
      summary: () => setting.value ? 'Readable' : 'Original',
      pageBuilder: (context, nav) => [
        SwitchListTile(
          title: const Text('Readable'),
          value: setting.value,
          onChanged: (v) => setting.value = v,
        ),
        menuJoin,
        const ListTile(title: Text('joined')),
        menuLink(
          nav,
          icon: Icons.palette,
          title: 'Over the calculator',
          onTap: () => log.add('drawn'),
        ),
      ],
    ),
    MenuEntry.help(() => log.add('help')),
    MenuEntry.page(
      id: 'calculator',
      slot: MenuSlot.calculator,
      icon: Icons.calculate,
      title: 'Calculator',
      pageBuilder: (context, nav) => const [Text('models')],
    ),
    MenuEntry.action(
      id: 'tools',
      slot: MenuSlot.programs,
      icon: Icons.list,
      title: 'Program tools',
      onTap: () => log.add('tools'),
    ),
  ];

  Future<void> open(WidgetTester t, {String? page}) async {
    log.clear();
    setting.value = false;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showMenuSheet(
              context,
              entries: entries(),
              listenable: setting,
              page: page,
            ),
            child: const Text('MENU'),
          ),
        ),
      ),
    );
    await t.tap(find.text('MENU'));
    await t.pumpAndSettle();
  }

  test('entries come in the family order, then as given', () {
    expect(
      [for (final e in menuOrder(entries())) e.id],
      ['calculator', 'display', 'tools', 'help', 'about'],
    );
  });

  testWidgets('titles, a page, back, and the summary follows the setting', (
    t,
  ) async {
    await open(t);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('Original'), findsOneWidget);
    await t.tap(find.text('Display'));
    await t.pumpAndSettle();
    expect(find.text('joined'), findsOneWidget);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    expect(find.text('Readable'), findsOneWidget, reason: 'the summary');
  });

  testWidgets('the system back goes back a page, then closes', (t) async {
    await open(t, page: 'display');
    expect(find.text('joined'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Menu'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Menu'), findsNothing);
  });

  testWidgets('actions: closed first, or MENU left under them', (t) async {
    await open(t);
    await t.tap(find.text('Program tools'));
    await t.pumpAndSettle();
    expect(log, ['tools']);
    expect(find.text('Menu'), findsNothing, reason: 'closed first');

    await open(t);
    await t.tap(find.text('Help'));
    await t.pumpAndSettle();
    expect(log, ['help']);
    expect(find.text('Menu'), findsOneWidget, reason: 'left open');

    await t.tap(find.text('Display'));
    await t.pumpAndSettle();
    await t.tap(find.text('Over the calculator'));
    await t.pumpAndSettle();
    expect(log, ['help', 'drawn']);
    expect(find.text('Menu'), findsNothing);
  });

  testWidgets('close() after the sheet is gone does nothing; under a '
      'pushed page it closes the sheet, not the page', (t) async {
    late MenuNav saved;
    late BuildContext screen;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            screen = context;
            return TextButton(
              onPressed: () => showMenuSheet(
                context,
                entries: [
                  MenuEntry.page(
                    id: 'p',
                    slot: MenuSlot.display,
                    icon: Icons.abc,
                    title: 'P',
                    pageBuilder: (context, nav) {
                      saved = nav;
                      return const [Text('page')];
                    },
                  ),
                ],
                page: 'p',
              ),
              child: const Text('MENU'),
            );
          },
        ),
      ),
    );
    await t.tap(find.text('MENU'));
    await t.pumpAndSettle();
    Navigator.of(screen)
        .push(MaterialPageRoute<void>(builder: (_) => const Text('over')));
    await t.pumpAndSettle();
    saved.close();
    await t.pumpAndSettle();
    expect(find.text('over'), findsOneWidget, reason: 'the pushed page stays');
    Navigator.of(screen).pop();
    await t.pumpAndSettle();
    expect(find.text('page'), findsNothing, reason: 'the sheet is gone');
    saved.close(); // no throw
    await t.pumpAndSettle();
    expect(find.text('MENU'), findsOneWidget);
  });

  testWidgets('the × closes MENU from a page', (t) async {
    await open(t, page: 'calculator');
    expect(find.text('models'), findsOneWidget);
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    expect(find.text('models'), findsNothing);
  });

  testWidgets('joined items share one panel', (t) async {
    await open(t, page: 'display');
    final panels = find.descendant(
      of: find.byType(MenuSheet),
      matching: find.byType(Divider),
    );
    expect(panels, findsOneWidget);
  });

  testWidgets('a disabled action is greyed and does nothing', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showMenuSheet(
              context,
              entries: [
                MenuEntry.action(
                  id: 'undo',
                  slot: MenuSlot.tools,
                  icon: Icons.undo,
                  title: 'Undo',
                  enabled: () => false,
                  onTap: () => log.add('undo'),
                ),
              ],
            ),
            child: const Text('MENU'),
          ),
        ),
      ),
    );
    log.clear();
    await t.tap(find.text('MENU'));
    await t.pumpAndSettle();
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(log, isEmpty);
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('closing MENU gives the focus back to the calculator', (t) async {
    final keys = FocusNode();
    addTearDown(keys.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Focus(
          focusNode: keys,
          autofocus: true,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showMenuSheet(context, entries: [MenuEntry.about(() {})]),
              child: const Text('MENU'),
            ),
          ),
        ),
      ),
    );
    await t.pump();
    expect(keys.hasFocus, isTrue);
    await t.tap(find.text('MENU'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    expect(keys.hasFocus, isTrue);
  });

  testWidgets('MenuButton and Upright', (t) async {
    var pressed = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 800,
            height: 400,
            child: Upright(
              enabled: true,
              child: displayWithMenu(
                display: const SizedBox.expand(),
                onMenu: () => pressed++,
                face: Colors.grey,
                ink: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const Key('menu')));
    expect(pressed, 1);
    // 400 high: the calculator keeps 0.6 × 400 = 240 of the 800 wide.
    expect(t.getSize(find.byType(Column).first).width, 240);
  });
}
