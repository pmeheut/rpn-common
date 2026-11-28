import 'package:calc_shell/calc_shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rpn_menu_bar/rpn_menu_bar.dart';
import 'package:shortcuts/shortcuts.dart' show Chord, menuBarUse;

void main() {
  final log = <String>[];
  var model = 'A';
  List<MenuEntry> entries() => [
    MenuEntry.about(() => log.add('about')),
    MenuEntry.help(() => log.add('help')),
    MenuEntry.feedback(() => log.add('feedback')),
    MenuEntry.action(
      id: 'tools',
      slot: MenuSlot.programs,
      icon: Icons.code,
      title: 'Program tools',
      onTap: () => log.add('tools'),
    ),
    MenuEntry.action(
      id: 'assistant',
      slot: MenuSlot.assistant,
      icon: Icons.chat,
      title: 'Assistant',
      onTap: () => log.add('assistant'),
    ),
    MenuEntry.page(
      id: 'calculator',
      slot: MenuSlot.calculator,
      icon: Icons.calculate,
      title: 'Calculator',
      choices: () => [
        for (final m in ['A', 'B'])
          MenuChoice(m, checked: m == model, onSelect: () => model = m),
      ],
      pageBuilder: (_, _) => const [],
    ),
  ];
  var x = 0;
  final undo = CalcUndo(snapshot: () => '$x', restore: (s) => x = int.parse(s));

  List<BarMenu> bar(TargetPlatform p) => familyMenuBar(
    platform: p,
    appName: 'App',
    entries: entries(),
    undo: undo,
    settings: () => log.add('settings'),
    saveAndLoad: () => log.add('save'),
    copyX: () => log.add('copy'),
    paste: () => log.add('paste'),
  );
  List<String> titles(BarMenu m) => [
    for (final i in m.items)
      i.title ?? (i.kind == BarItemKind.divider ? '—' : '${i.system}'),
  ];
  BarItem item(List<BarMenu> b, String menu, String title) => b
      .firstWhere((m) => m.title == menu)
      .items
      .firstWhere((i) => i.title == title);

  setUp(log.clear);

  test('the Mac: the app menu, Edit, View, Calculator, Window, Help', () {
    final b = bar(TargetPlatform.macOS);
    expect(
      [for (final m in b) m.title],
      ['App', 'Edit', 'View', 'Calculator', 'Window', 'Help'],
    );
    expect(titles(b[0]), [
      'About App',
      '—',
      'Settings…',
      '—',
      '${SystemItem.hide}',
      '${SystemItem.hideOthers}',
      '${SystemItem.showAll}',
      '—',
      '${SystemItem.quit}',
    ]);
    expect(titles(b[1]), ['Undo', 'Redo', '—', 'Copy X', 'Paste']);
    // Assistant first, in MENU's order.
    expect(titles(b[3]), ['Assistant…', 'Program tools…']);
    expect(titles(b[5]), ['App Help', 'Send feedback…']);
  });

  test('Windows: File, Edit, View, Tools, Help, with Alt letters', () {
    final b = bar(TargetPlatform.windows);
    expect(
      [for (final m in b) '${m.title}/${m.mnemonic}'],
      ['File/F', 'Edit/E', 'View/V', 'Tools/T', 'Help/H'],
    );
    expect(titles(b[0]), ['Save and load…', '—', '${SystemItem.exit}']);
    expect(titles(b[1]), [
      'Undo',
      'Redo',
      '—',
      'Copy X',
      'Paste',
      '—',
      'Settings…',
    ]);
    expect(item(b, 'Edit', 'Redo').shortcutText, 'Ctrl+Y');
    expect(titles(b[4]), ['Help', 'Send feedback…', '—', 'About App']);
    item(b, 'File', 'Save and load…').onSelect!();
    expect(log, ['save']);
  });

  test('Linux and the phones have no bar', () {
    for (final p in [
      TargetPlatform.linux,
      TargetPlatform.iOS,
      TargetPlatform.android,
    ]) {
      expect(bar(p), isEmpty, reason: '$p');
    }
  });

  test('View: a page\'s choices, ticked, and choosing one', () {
    final b = bar(TargetPlatform.macOS);
    final calc = b[2].items.single;
    expect(calc.title, 'Calculator');
    expect(
      [for (final c in calc.items) '${c.title}${c.checked}'],
      ['Atrue', 'Bfalse'],
    );
    calc.items[1].onSelect!();
    expect(model, 'B');
    model = 'A';
  });

  test('Undo greys out with nothing to undo, and undoes the calculator', () {
    undo.clear();
    expect(item(bar(TargetPlatform.macOS), 'Edit', 'Undo').enabled, isFalse);
    undo.record(() => x = 5);
    final u = item(bar(TargetPlatform.macOS), 'Edit', 'Undo');
    expect(u.enabled, isTrue);
    u.onSelect!();
    expect(x, 0);
  });

  test('every shortcut of the bar is one no calculator key may take', () {
    for (final p in [TargetPlatform.macOS, TargetPlatform.windows]) {
      for (final m in bar(p)) {
        for (final i in m.items) {
          final s = i.shortcut;
          if (s == null) continue;
          final c = Chord(s.key.keyLabel.toLowerCase(), ctrl: true);
          expect(
            menuBarUse(c, p == TargetPlatform.macOS ? 'macos' : 'windows'),
            isNotNull,
            reason: '${i.title} on $p',
          );
        }
      }
    }
  });

  testWidgets('with a text field focused, Edit acts on the text', (t) async {
    final ctl = TextEditingController(text: 'hello');
    final focus = FocusNode();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextField(controller: ctl, focusNode: focus),
        ),
      ),
    );
    // Nothing focused: the calculator's Copy X and Paste.
    var b = bar(TargetPlatform.macOS);
    expect(titles(b[1]), ['Undo', 'Redo', '—', 'Copy X', 'Paste']);
    item(b, 'Edit', 'Copy X').onSelect!();
    expect(log, ['copy']);
    log.clear();

    focus.requestFocus();
    await t.pump();
    b = bar(TargetPlatform.macOS);
    expect(titles(b[1]), ['Undo', 'Redo', '—', 'Copy', 'Paste', 'Select All']);
    // Select All, then Copy: the text, not X, goes to the clipboard.
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        if (call.method == 'Clipboard.getData') return {'text': ' world'};
        return null;
      },
    );
    item(b, 'Edit', 'Select All').onSelect!();
    await t.pump();
    expect(ctl.selection, const TextSelection(baseOffset: 0, extentOffset: 5));
    item(b, 'Edit', 'Copy').onSelect!();
    await t.pump();
    expect(copied, 'hello');
    // Paste over the selection, then Undo the typing (the field's history
    // records a change after a pause).
    await t.pump(const Duration(seconds: 1));
    item(b, 'Edit', 'Paste').onSelect!();
    await t.pumpAndSettle();
    expect(ctl.text, ' world');
    x = 7;
    undo.clear();
    undo.record(() => x = 8);
    item(b, 'Edit', 'Undo').onSelect!();
    await t.pumpAndSettle(const Duration(milliseconds: 600));
    expect(ctl.text, 'hello', reason: 'the text field undone');
    expect(x, 8, reason: 'the calculator left alone');
    expect(log, isEmpty);
  });

  test('the app can name Copy X and the Calculator menu', () {
    final b = familyMenuBar(
      platform: TargetPlatform.macOS,
      appName: 'App',
      entries: entries(),
      copyX: () {},
      copyXLabel: 'Copy number',
      toolsTitle: 'Tools',
    );
    expect([for (final m in b) m.title], contains('Tools'));
    expect(titles(b.firstWhere((m) => m.title == 'Edit')), ['Copy number']);
  });

  testWidgets('with the Mac bar shown, the keys are left to the menu', (
    t,
  ) async {
    var undone = 0;
    bool press() => CalcUndo.handleKey(
      const KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.keyZ,
        logicalKey: LogicalKeyboardKey.keyZ,
        timeStamp: Duration.zero,
      ),
      onUndo: () => undone++,
      onRedo: () {},
    );
    await t.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    expect(press(), isTrue, reason: 'no bar: the app undoes');
    await t.pumpWidget(
      FamilyMenuBar(
        platform: TargetPlatform.macOS,
        backend: const _OwnsKeys(),
        menus: (_) => const [],
        child: const SizedBox(),
      ),
    );
    expect(CalcUndo.menuBarOwnsKeys, isTrue);
    expect(press(), isFalse, reason: 'the menu bar undoes');
    await t.pumpWidget(const SizedBox());
    expect(CalcUndo.menuBarOwnsKeys, isFalse);
    expect(press(), isTrue);
    await t.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    expect(undone, 2);
  });

  test('the Mac gets its bar, the others and the web none', () {
    expect(menuBarBackendFor(TargetPlatform.macOS), isA<MacMenuBar>());
    expect(menuBarBackendFor(TargetPlatform.windows), isA<WindowsMenuBar>());
    expect(menuBarBackendFor(TargetPlatform.linux), isA<NoMenuBar>());
  });

  testWidgets('a screen replaced by another, each with its bar', (t) async {
    final sent = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.menu,
      (call) async => sent.add(call.method),
    );
    Widget screen(String name) => FamilyMenuBar(
      key: ValueKey(name),
      platform: TargetPlatform.macOS,
      backend: const MacMenuBar(),
      // The family layout, which looks for a focused text field.
      menus: (p) => familyMenuBar(
        platform: p,
        appName: name,
        entries: entries(),
        copyX: () {},
      ),
      // The old screen keeps the focus while the new bar is built.
      child: Focus(autofocus: true, child: _Counter(name)),
    );
    await t.pumpWidget(
      Directionality(textDirection: TextDirection.ltr, child: screen('A')),
    );
    await t.pump(); // the autofocus
    expect(FocusManager.instance.primaryFocus?.context, isNotNull);
    await t.tap(find.text('A 0'));
    await t.pump();
    expect(find.text('A 1'), findsOneWidget);
    // The other screen: no second-bar assertion, and nothing of A's state.
    await t.pumpWidget(
      Directionality(textDirection: TextDirection.ltr, child: screen('B')),
    );
    expect(t.takeException(), isNull);
    expect(find.text('B 0'), findsOneWidget);
    expect(focusedTextField(), isNull);
    expect(CalcUndo.menuBarOwnsKeys, isTrue);
    expect(sent, contains('Menu.setMenus'));
    await t.pumpWidget(const SizedBox());
    expect(CalcUndo.menuBarOwnsKeys, isFalse);
  });

  // Sending the menus to the Mac closes the menu the user has open: an app
  // rebuilds far more often than its menus change.
  testWidgets('Mac: an unchanged rebuild sends no menus again', (t) async {
    final mac = _CountingMenus();
    final before = t.binding.platformMenuDelegate;
    t.binding.platformMenuDelegate = mac;
    addTearDown(() => t.binding.platformMenuDelegate = before);
    final backend = MacMenuBar(barKey: GlobalKey());
    Widget bar(int tick) => Directionality(
      textDirection: TextDirection.ltr,
      child: FamilyMenuBar(
        platform: TargetPlatform.macOS,
        backend: backend,
        menus: (_) => [
          BarMenu('Tools', [BarItem.action('Go', () {})]),
        ],
        child: Text('tick $tick'),
      ),
    );
    final key = GlobalKey();
    Widget keyed(int tick) => KeyedSubtree(key: key, child: bar(tick));
    await t.pumpWidget(keyed(0));
    await t.pumpWidget(keyed(1)); // Flutter's own second send, once
    final start = mac.sent;
    for (var i = 2; i < 12; i++) {
      await t.pumpWidget(keyed(i));
    }
    expect(mac.sent, start);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Mac: a new closure of the same shape is the one run', (t) async {
    final mac = _CountingMenus();
    final before = t.binding.platformMenuDelegate;
    t.binding.platformMenuDelegate = mac;
    addTearDown(() => t.binding.platformMenuDelegate = before);
    final ran = <String>[];
    const backend = MacMenuBar();
    Widget bar(String name) => Directionality(
      textDirection: TextDirection.ltr,
      child: FamilyMenuBar(
        platform: TargetPlatform.macOS,
        backend: backend,
        menus: (_) => [
          BarMenu('Tools', [
            BarItem.action('Go', () => ran.add(name)),
            BarItem.choice(
              'Pick',
              checked: true,
              onSelect: () => ran.add('pick $name'),
            ),
          ]),
        ],
        child: const SizedBox(),
      ),
    );
    await t.pumpWidget(bar('first'));
    await t.pumpWidget(bar('second'));
    final start = mac.sent;
    await t.pumpWidget(bar('third'));
    expect(mac.sent, start, reason: 'same shape: nothing sent');
    PlatformMenuItem item(String label) => _all(
      mac.last,
    ).firstWhere((i) => i is! PlatformMenu && i.label.trim().endsWith(label));
    item('Go').onSelected!();
    item('Pick').onSelected!();
    expect(ran, ['third', 'pick third']);
    await t.pumpWidget(const SizedBox());
  });

  test('Windows: Alt letters, Exit, real checks, the shown shortcuts', () {
    final b = familyMenuBar(
      platform: TargetPlatform.windows,
      appName: 'A&B',
      entries: entries(),
      undo: undo,
      settings: () {},
      saveAndLoad: () {},
      copyX: () {},
      altTaken: {'v'},
    );
    final n = WindowsMenuBar.native(b);
    expect(
      [for (final m in n) m.title],
      [
        '&File',
        '&Edit',
        'View', // Alt+V is a calculator key
        '&Tools',
        '&Help',
      ],
    );
    expect(n[0].items.last, isA<NativeClose>());
    final edit = {
      for (final i in n[1].items.whereType<NativeAction>()) i.title: i.shortcut,
    };
    expect(edit, {
      '&Undo': 'Ctrl+Z',
      '&Redo': 'Ctrl+Y',
      '&Copy X': 'Ctrl+C',
      '&Settings…': 'Ctrl+,',
    });
    expect(
      [
        for (final i in n[0].items)
          ?switch (i) {
            NativeAction(:final title) || NativeClose(:final title) => title,
            _ => null,
          },
      ],
      ['&Save and load…', 'E&xit'],
    );
    final help = [
      for (final i in n[4].items.whereType<NativeAction>()) i.title,
    ];
    expect(help, ['&Help', '&Send feedback…', '&About A&&B']);
    final model = (n[2].items.single as NativeSubmenu).items;
    expect(
      [for (final c in model.cast<NativeChoice>()) c.checked],
      [true, false],
    );
  });

  testWidgets('Windows: no Alt letter twice in a menu', (t) async {
    void check(List<NativeItem> items, String where) {
      final letters = [
        for (final i in items)
          ?switch (i) {
            NativeAction(:final title) ||
            NativeSubmenu(:final title) ||
            NativeClose(:final title) => WindowsMenuBar.letterOf(title),
            _ => null,
          },
      ];
      expect(letters.toSet(), hasLength(letters.length), reason: where);
      for (final i in items.whereType<NativeSubmenu>()) {
        check(i.items, '$where > ${i.title}');
      }
    }

    // As the calculator has it, then with a text field focused.
    final ctl = TextEditingController(text: 'x');
    final focus = FocusNode();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextField(controller: ctl, focusNode: focus),
        ),
      ),
    );
    for (final focused in [false, true]) {
      if (focused) focus.requestFocus();
      await t.pump();
      final n = WindowsMenuBar.native(bar(TargetPlatform.windows));
      final tops = [for (final m in n) WindowsMenuBar.letterOf(m.title)];
      expect(tops.toSet(), hasLength(tops.length));
      for (final m in n) {
        check(m.items, '${m.title} (text field: $focused)');
      }
    }
  });

  testWidgets('Windows: the shortcuts are bound in Flutter', (t) async {
    NativeMenuBar.reset();
    final sent = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('rpn_menu_bar'),
      (call) async => sent.add(call.arguments),
    );
    undo.clear();
    x = 1;
    undo.record(() => x = 2);
    await t.pumpWidget(
      FamilyMenuBar(
        platform: TargetPlatform.windows,
        menus: bar,
        listenable: undo,
        child: const Focus(autofocus: true, child: SizedBox()),
      ),
    );
    await t.pump();
    expect(sent, isNotEmpty);
    log.clear();
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyC);
    await t.sendKeyEvent(LogicalKeyboardKey.keyZ);
    expect(x, 1);
    await t.pump(); // Redo is enabled now
    await t.sendKeyEvent(LogicalKeyboardKey.keyY);
    expect(x, 2);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(log, ['copy']);
    await t.pumpWidget(const SizedBox());
    expect((sent.last as Map)['menus'], isEmpty, reason: 'the bar removed');
  });

  testWidgets('Windows: a screen replaced by another keeps the bar', (t) async {
    NativeMenuBar.reset();
    final sent = <Map>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('rpn_menu_bar'),
      (call) async => sent.add(call.arguments as Map),
    );
    Widget screen(String name) => FamilyMenuBar(
      key: ValueKey(name),
      platform: TargetPlatform.windows,
      menus: (p) => familyMenuBar(
        platform: p,
        appName: name,
        entries: entries(),
        copyX: () {},
      ),
      child: Focus(autofocus: true, child: _Counter(name)),
    );
    String? about(Map s) {
      final help = (s['menus'] as List).last as Map;
      return ((help['items'] as List).last as Map)['title'] as String?;
    }

    await t.pumpWidget(
      Directionality(textDirection: TextDirection.ltr, child: screen('A')),
    );
    await t.pump();
    await t.pumpWidget(
      Directionality(textDirection: TextDirection.ltr, child: screen('B')),
    );
    await t.pump();
    expect(t.takeException(), isNull);
    expect([for (final s in sent) about(s)], ['&About A', '&About B']);
    await t.pumpWidget(const SizedBox());
    expect(sent.last['menus'], isEmpty, reason: 'the last one removes it');
  });
}

/// A bar that answers its own keys, without the platform channel.
class _OwnsKeys implements MenuBarBackend {
  const _OwnsKeys();
  @override
  Widget wrap(List<BarMenu> menus, Widget child) => child;
  @override
  bool get ownsShortcuts => true;
}

/// A screen's own state: a count shown after its name, tapped to count.
class _Counter extends StatefulWidget {
  const _Counter(this.name);
  final String name;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var n = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => n++),
    child: Text('${widget.name} $n'),
  );
}

class _CountingMenus extends PlatformMenuDelegate {
  int sent = 0;
  List<PlatformMenuItem> last = const [];
  @override
  void setMenus(List<PlatformMenuItem> topLevelMenus) {
    sent++;
    last = topLevelMenus;
  }

  @override
  void clearMenus() {}
  @override
  bool debugLockDelegate(BuildContext context) => true;
  @override
  bool debugUnlockDelegate(BuildContext context) => true;
}

Iterable<PlatformMenuItem> _all(List<PlatformMenuItem> l) sync* {
  for (final i in l) {
    yield i;
    if (i is PlatformMenu) yield* _all(i.menus);
    if (i is PlatformMenuItemGroup) yield* _all(i.members);
  }
}
