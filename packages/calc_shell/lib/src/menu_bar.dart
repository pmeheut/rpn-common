/// The apps' menu bar: one model, built from the MENU entries the app already
/// gives ([familyMenuBar]), laid out by platform, drawn by a backend
/// ([MenuBarBackend]): the Mac's native bar now, a Win32 one later, none
/// elsewhere. Nothing here knows which app or model it serves.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:rpn_menu_bar/rpn_menu_bar.dart';

import 'menu.dart';
import 'undo.dart';

/// A shortcut of a menu item: [key] with ⌘ on a Mac, Ctrl elsewhere (plus
/// Shift when [shift]). Every one is in shortcuts' `menuBarChords`, so no
/// calculator key can take it (a test checks).
@immutable
class BarShortcut {
  const BarShortcut(this.key, {this.shift = false});
  final LogicalKeyboardKey key;
  final bool shift;

  /// As a menu writes it: `⇧⌘Z` on a Mac, `Ctrl+Shift+Z` elsewhere.
  String label(TargetPlatform p) {
    final k = key.keyLabel.toUpperCase();
    return p == TargetPlatform.macOS
        ? '${shift ? '⇧' : ''}⌘$k'
        : 'Ctrl+${shift ? 'Shift+' : ''}$k';
  }
}

/// Items the platform itself provides (the Mac's Hide, Quit, Window menu
/// items; Windows' Exit). A backend draws the ones it has.
enum SystemItem {
  hide,
  hideOthers,
  showAll,
  quit,
  minimize,
  zoom,
  bringAllToFront,
  exit,
}

enum BarItemKind { action, choice, submenu, divider, system }

/// One item of a menu.
@immutable
class BarItem {
  /// Does [onSelect]; greyed when [enabled] is false.
  const BarItem.action(
    String this.title,
    VoidCallback this.onSelect, {
    this.shortcut,
    this.shortcutText,
    this.enabled = true,
    this.mnemonic,
  }) : kind = BarItemKind.action,
       checked = false,
       items = const [],
       system = null;

  /// One of several values, ticked when [checked] (a model, a theme).
  const BarItem.choice(
    String this.title, {
    required this.checked,
    required VoidCallback this.onSelect,
    this.mnemonic,
  }) : kind = BarItemKind.choice,
       shortcut = null,
       shortcutText = null,
       enabled = true,
       items = const [],
       system = null;

  const BarItem.submenu(String this.title, this.items, {this.mnemonic})
    : kind = BarItemKind.submenu,
      onSelect = null,
      shortcut = null,
      shortcutText = null,
      enabled = true,
      checked = false,
      system = null;

  const BarItem.system(SystemItem this.system)
    : kind = BarItemKind.system,
      title = null,
      onSelect = null,
      shortcut = null,
      shortcutText = null,
      enabled = true,
      checked = false,
      items = const [],
      mnemonic = null;

  static const divider = BarItem._divider();
  const BarItem._divider()
    : kind = BarItemKind.divider,
      title = null,
      onSelect = null,
      shortcut = null,
      shortcutText = null,
      enabled = true,
      checked = false,
      items = const [],
      system = null,
      mnemonic = null;

  final BarItemKind kind;
  final String? title;
  final VoidCallback? onSelect;

  /// The shortcut the backend binds (the Mac's key equivalent).
  final BarShortcut? shortcut;

  /// A shortcut only shown, handled elsewhere (Windows' "Ctrl+Y", F-keys).
  final String? shortcutText;
  final bool enabled, checked;
  final List<BarItem> items;
  final SystemItem? system;

  /// The letter Alt opens it with on Windows; null: the first free one.
  final String? mnemonic;
}

/// One menu of the bar.
@immutable
class BarMenu {
  const BarMenu(this.title, this.items, {this.mnemonic});
  final String title;
  final List<BarItem> items;
  final String? mnemonic;
}

/// The text field that has the focus, or null: Edit's items then act on it
/// (undo the typing, copy the selection), not on the calculator.
BuildContext? focusedTextField() {
  final c = FocusManager.instance.primaryFocus?.context;
  if (c == null || !c.mounted) return null;
  // A screen being replaced still has the focus while the new one builds
  // its bar: its element is deactivated, and looking up its ancestors
  // asserts in debug builds (in release it is a harmless parent walk;
  // debugIsActive is always false there).
  if (kDebugMode && c is Element && !c.debugIsActive) return null;
  if (c.widget is EditableText) return c;
  return c.findAncestorStateOfType<EditableTextState>() == null ? null : c;
}

/// [intent] for the focused text field; false when no text field has the
/// focus.
bool _toText(Intent intent) {
  final c = focusedTextField();
  if (c == null) return false;
  Actions.maybeInvoke(c, intent);
  return true;
}

/// The app's menu bar on [platform], from its MENU [entries] (the same list
/// MENU shows, in any order): About, Help and Send feedback by their slots,
/// a View submenu for each page with `choices`, and the other actions
/// (Assistant, Program tools…) in a Calculator menu (Tools on Windows), in
/// MENU's order ([toolsTitle] names that menu; null: Calculator on the
/// Mac, Tools on Windows). Undo and Redo come from [undo]; Copy X
/// ([copyXLabel]) and Paste are the app's ([copyX], [paste]: left out when
/// null). On Windows a menu's Alt letter is dropped when it is in
/// [altTaken] (the letters the calculator's keys use with Alt). [settings] opens MENU,
/// [saveAndLoad] the saved states. Edit's items act on the focused text
/// field instead, when one has the focus. Linux and the phones get [].
List<BarMenu> familyMenuBar({
  required TargetPlatform platform,
  required String appName,
  required List<MenuEntry> entries,
  CalcUndo? undo,
  VoidCallback? onUndo,
  VoidCallback? onRedo,
  VoidCallback? settings,
  VoidCallback? saveAndLoad,
  VoidCallback? copyX,
  VoidCallback? paste,
  String copyXLabel = 'Copy X',
  String? toolsTitle,
  Set<String> altTaken = const {},
}) {
  final mac = platform == TargetPlatform.macOS;
  if (!mac && platform != TargetPlatform.windows) return const [];
  final ordered = menuOrder(entries);
  MenuEntry? bySlot(MenuSlot s) =>
      ordered.where((e) => e.slot == s && !e.isPage).firstOrNull;
  final about = bySlot(MenuSlot.about),
      help = bySlot(MenuSlot.help),
      feedback = bySlot(MenuSlot.feedback);
  const own = {'undo', 'redo'};
  final tools = [
    for (final e in ordered)
      if (!e.isPage &&
          !own.contains(e.id) &&
          e != about &&
          e != help &&
          e != feedback)
        BarItem.action(
          '${e.title}…',
          e.onTap!,
          enabled: e.enabled?.call() ?? true,
        ),
  ];
  final view = [
    for (final e in ordered)
      if (e.choices?.call() case final c? when c.isNotEmpty)
        BarItem.submenu(e.title, [
          for (final x in c)
            BarItem.choice(x.title, checked: x.checked, onSelect: x.onSelect),
        ]),
  ];
  final text = focusedTextField() != null;
  void edit(Intent i, VoidCallback? calc) {
    if (!_toText(i)) calc?.call();
  }

  final doUndo = onUndo ?? undo?.undo, doRedo = onRedo ?? undo?.redo;
  final editItems = [
    if (doUndo != null)
      BarItem.action(
        'Undo',
        () =>
            edit(const UndoTextIntent(SelectionChangedCause.keyboard), doUndo),
        shortcut: const BarShortcut(LogicalKeyboardKey.keyZ),
        enabled: text || (undo?.canUndo ?? true),
      ),
    if (doRedo != null)
      BarItem.action(
        'Redo',
        () =>
            edit(const RedoTextIntent(SelectionChangedCause.keyboard), doRedo),
        shortcut: const BarShortcut(LogicalKeyboardKey.keyZ, shift: true),
        shortcutText: mac ? null : 'Ctrl+Y',
        enabled: text || (undo?.canRedo ?? true),
      ),
    BarItem.divider,
    if (copyX != null || text)
      BarItem.action(
        text ? 'Copy' : copyXLabel,
        () => edit(CopySelectionTextIntent.copy, copyX),
        shortcut: const BarShortcut(LogicalKeyboardKey.keyC),
      ),
    if (paste != null || text)
      BarItem.action(
        'Paste',
        () =>
            edit(const PasteTextIntent(SelectionChangedCause.keyboard), paste),
        shortcut: const BarShortcut(LogicalKeyboardKey.keyV),
      ),
    if (text)
      BarItem.action(
        'Select All',
        () =>
            _toText(const SelectAllTextIntent(SelectionChangedCause.keyboard)),
        shortcut: const BarShortcut(LogicalKeyboardKey.keyA),
      ),
  ];
  final helpItems = [
    if (help != null)
      BarItem.action(
        mac ? '$appName Help' : 'Help',
        help.onTap!,
        mnemonic: 'H',
      ),
    if (feedback != null) BarItem.action('Send feedback…', feedback.onTap!),
  ];
  final settingsItem = settings == null
      ? null
      : BarItem.action(
          'Settings…',
          settings,
          shortcut: const BarShortcut(LogicalKeyboardKey.comma),
          mnemonic: 'S',
        );
  if (mac) {
    return _tidy([
      BarMenu(appName, [
        if (about != null) BarItem.action('About $appName', about.onTap!),
        BarItem.divider,
        ?settingsItem,
        BarItem.divider,
        const BarItem.system(SystemItem.hide),
        const BarItem.system(SystemItem.hideOthers),
        const BarItem.system(SystemItem.showAll),
        BarItem.divider,
        const BarItem.system(SystemItem.quit),
      ]),
      BarMenu('Edit', editItems),
      BarMenu('View', view),
      BarMenu(toolsTitle ?? 'Calculator', tools),
      const BarMenu('Window', [
        BarItem.system(SystemItem.minimize),
        BarItem.system(SystemItem.zoom),
        BarItem.divider,
        BarItem.system(SystemItem.bringAllToFront),
      ]),
      BarMenu('Help', helpItems),
    ]);
  }
  String? alt(String letter) =>
      altTaken.contains(letter.toLowerCase()) ? null : letter;
  return _tidy([
    BarMenu('File', [
      if (saveAndLoad != null) BarItem.action('Save and load…', saveAndLoad),
      BarItem.divider,
      const BarItem.system(SystemItem.exit),
    ], mnemonic: alt('F')),
    BarMenu('Edit', [
      ...editItems,
      BarItem.divider,
      ?settingsItem,
    ], mnemonic: alt('E')),
    BarMenu('View', view, mnemonic: alt('V')),
    BarMenu(toolsTitle ?? 'Tools', tools, mnemonic: alt('T')),
    BarMenu('Help', [
      ...helpItems,
      BarItem.divider,
      if (about != null) BarItem.action('About $appName', about.onTap!),
    ], mnemonic: alt('H')),
  ]);
}

/// Without empty menus, and without dividers at an end or twice in a row.
List<BarMenu> _tidy(List<BarMenu> menus) => [
  for (final m in menus)
    if (_tidyItems(m.items) case final items when items.isNotEmpty)
      BarMenu(m.title, items, mnemonic: m.mnemonic),
];

List<BarItem> _tidyItems(List<BarItem> items) {
  final out = <BarItem>[];
  for (final i in items) {
    if (i.kind == BarItemKind.divider &&
        (out.isEmpty || out.last.kind == BarItemKind.divider)) {
      continue;
    }
    out.add(i);
  }
  while (out.isNotEmpty && out.last.kind == BarItemKind.divider) {
    out.removeLast();
  }
  return out;
}

/// Draws a menu bar around the app.
abstract interface class MenuBarBackend {
  Widget wrap(List<BarMenu> menus, Widget child);

  /// Whether the bar answers its own shortcuts (the Mac's key
  /// equivalents): the app's key handlers then leave them to it
  /// ([CalcUndo.menuBarOwnsKeys]).
  bool get ownsShortcuts;
}

/// No menu bar: the child as it is (Linux, the phones, tests).
class NoMenuBar implements MenuBarBackend {
  const NoMenuBar();
  @override
  Widget wrap(List<BarMenu> menus, Widget child) => child;
  @override
  bool get ownsShortcuts => false;
}

/// The Mac's own menu bar, through Flutter's [PlatformMenuBar].
///
/// Flutter allows one PlatformMenuBar at a time. When an app replaces its
/// screen (a model switch, a backup restored) and each screen has its own
/// [FamilyMenuBar], the new bar is made before the old one is gone; so the
/// bar carries one key, [sharedKey], and Flutter moves it from the old
/// screen to the new one instead of making a second. The bar has no child
/// (it sits beside the app), so only the bar moves, never the screen's own
/// state. Two bars shown at once need their own [barKey].
class MacMenuBar implements MenuBarBackend {
  const MacMenuBar({this.barKey});

  /// The key of every bar that is not given one.
  static final sharedKey = GlobalKey(debugLabel: 'family menu bar');

  final GlobalKey? barKey;

  @override
  bool get ownsShortcuts => true;

  /// What each bar last sent the Mac, by key: the menus are sent again only
  /// when what they show changes. Sending them closes the menu the user has
  /// open, and an app rebuilds far more often (a clock, the focus, every
  /// keystroke) than its menus change.
  static final _sent = <GlobalKey, _MacSent>{};

  /// Always a PlatformMenuBar, even with no menus, so the app beside it
  /// keeps its place in the tree when the menus change.
  @override
  Widget wrap(List<BarMenu> menus, Widget child) {
    final key = barKey ?? sharedKey;
    final shown = _signature(menus);
    final actions = <VoidCallback?>[];
    _collect(menus.expand((m) => m.items), actions);
    var sent = _sent[key];
    if (sent == null || sent.shown != shown) {
      final s = sent = _MacSent(shown);
      var n = 0;
      // Each item calls the action of its place in the menus, as given by
      // the latest build, so a callback that changed reaches the bar
      // without the menus being sent again.
      VoidCallback? at(VoidCallback? now) {
        if (now == null) return null;
        final k = n++;
        return () => s.actions[k]?.call();
      }

      s.menus = [
        for (final m in menus)
          PlatformMenu(label: m.title, menus: _groups(m.items, at)),
      ];
      _sent[key] = s;
    }
    sent.actions = actions;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned(
          left: 0,
          top: 0,
          width: 0,
          height: 0,
          child: PlatformMenuBar(key: key, menus: sent.menus),
        ),
      ],
    );
  }

  /// The actions in the order [_groups] wires them (null where an item has
  /// none: a disabled one).
  static void _collect(Iterable<BarItem> items, List<VoidCallback?> out) {
    for (final i in items) {
      switch (i.kind) {
        case BarItemKind.submenu:
          _collect(i.items, out);
        case BarItemKind.choice:
          out.add(i.onSelect);
        case BarItemKind.action:
          if (i.enabled && i.onSelect != null) out.add(i.onSelect);
        case BarItemKind.divider || BarItemKind.system:
          break;
      }
    }
  }

  /// Everything the Mac shows of [menus]: titles, ticks, greying, shortcuts.
  static String _signature(List<BarMenu> menus) {
    final b = StringBuffer();
    void items(List<BarItem> list) {
      for (final i in list) {
        b
          ..write(i.kind.index)
          ..write('|')
          ..write(i.title)
          ..write('|')
          ..write(i.checked)
          ..write(i.enabled && i.onSelect != null)
          ..write('|')
          ..write(i.shortcut?.key.keyId)
          ..write(i.shortcut?.shift)
          ..write(i.system?.index)
          ..write('[');
        items(i.items);
        b.write(']');
      }
    }

    for (final m in menus) {
      b.write('{${m.title}:');
      items(m.items);
      b.write('}');
    }
    return b.toString();
  }

  /// The items, in groups between the dividers (how the Mac draws lines).
  static List<PlatformMenuItem> _groups(
    List<BarItem> items,
    VoidCallback? Function(VoidCallback?) at,
  ) {
    final groups = <List<PlatformMenuItem>>[[]];
    for (final i in items) {
      if (i.kind == BarItemKind.divider) {
        groups.add([]);
      } else if (_item(i, at) case final p?) {
        groups.last.add(p);
      }
    }
    final full = groups.where((g) => g.isNotEmpty).toList();
    return full.length == 1
        ? full.single
        : [for (final g in full) PlatformMenuItemGroup(members: g)];
  }

  static PlatformMenuItem? _item(
    BarItem i,
    VoidCallback? Function(VoidCallback?) at,
  ) => switch (i.kind) {
    BarItemKind.system => switch (_provided(i.system!)) {
      final t? when PlatformProvidedMenuItem.hasMenu(t) =>
        PlatformProvidedMenuItem(type: t),
      _ => null,
    },
    BarItemKind.submenu => PlatformMenu(
      label: i.title!,
      menus: _groups(i.items, at),
    ),
    BarItemKind.choice => PlatformMenuItem(
      label: '${i.checked ? '✓ ' : '    '}${i.title}',
      onSelected: at(i.onSelect),
    ),
    BarItemKind.action => PlatformMenuItem(
      label: i.title!,
      shortcut: i.shortcut == null
          ? null
          : SingleActivator(
              i.shortcut!.key,
              meta: true,
              shift: i.shortcut!.shift,
            ),
      onSelected: i.enabled ? at(i.onSelect) : null,
    ),
    BarItemKind.divider => null,
  };

  static PlatformProvidedMenuItemType? _provided(SystemItem s) => switch (s) {
    SystemItem.hide => PlatformProvidedMenuItemType.hide,
    SystemItem.hideOthers => PlatformProvidedMenuItemType.hideOtherApplications,
    SystemItem.showAll => PlatformProvidedMenuItemType.showAllApplications,
    SystemItem.quit => PlatformProvidedMenuItemType.quit,
    SystemItem.minimize => PlatformProvidedMenuItemType.minimizeWindow,
    SystemItem.zoom => PlatformProvidedMenuItemType.zoomWindow,
    SystemItem.bringAllToFront =>
      PlatformProvidedMenuItemType.arrangeWindowsInFront,
    SystemItem.exit => null,
  };
}

/// Windows' own menu bar, through the menu_bar plugin (a Win32 HMENU). The
/// shortcuts stay with Flutter: bound here, for the items that have one
/// (Ctrl+Y and Ctrl+Shift+Z both redo), when no key handler below took the
/// key first (a text field, the calculator's own Undo).
class WindowsMenuBar implements MenuBarBackend {
  const WindowsMenuBar();

  @override
  bool get ownsShortcuts => false;

  @override
  Widget wrap(List<BarMenu> menus, Widget child) =>
      _WindowsBar(menus: menus, child: child);

  /// [menus] as the plugin takes them, with `&` before each Alt letter:
  /// the menus' own, then in each menu the items' (theirs first, else the
  /// first free letter of their words), never twice in one menu. Choices
  /// get none: Windows picks one by its first letter anyway.
  static List<NativeMenu> native(List<BarMenu> menus) {
    final bar = <String>{};
    return [
      for (final m in menus)
        NativeMenu(_mnemonic(m.title, m.mnemonic, bar), _items(m.items)),
    ];
  }

  static List<NativeItem> _items(List<BarItem> items) {
    final taken = <String>{
      // Exit's x, and the letters items ask for, before any is guessed.
      if (items.any((i) => i.system == SystemItem.exit)) 'x',
    };
    final asked = {
      for (final i in items)
        if (i.mnemonic case final l?) i: l.toLowerCase(),
    };
    final wanted = <BarItem, String?>{};
    for (final MapEntry(key: i, value: l) in asked.entries) {
      wanted[i] = taken.add(l) ? l : null;
    }
    String title(BarItem i) => _mnemonic(
      i.title!,
      wanted[i] ?? (asked.containsKey(i) ? null : _free(i.title!, taken)),
      taken,
    );
    NativeItem? item(BarItem i) => switch (i.kind) {
      BarItemKind.divider => const NativeDivider(),
      BarItemKind.system =>
        i.system == SystemItem.exit ? const NativeClose('E&xit') : null,
      BarItemKind.submenu => NativeSubmenu(title(i), _items(i.items)),
      BarItemKind.choice => NativeChoice(
        _plain(i.title!),
        i.onSelect!,
        checked: i.checked,
      ),
      BarItemKind.action => NativeAction(
        title(i),
        i.onSelect!,
        shortcut: i.shortcutText ?? i.shortcut?.label(TargetPlatform.windows),
        enabled: i.enabled,
      ),
    };
    return [for (final i in items) ?item(i)];
  }

  /// The first letter of [title]'s words not in [taken], else any of its
  /// letters, else none.
  static String? _free(String title, Set<String> taken) {
    final lower = title.toLowerCase();
    final initials = [
      for (final w in RegExp(r'[a-z]+').allMatches(lower)) w[0]![0],
    ];
    final letters = lower.split('').where((c) => RegExp('[a-z]').hasMatch(c));
    for (final c in [...initials, ...letters]) {
      if (!taken.contains(c)) return c;
    }
    return null;
  }

  /// A title shown as it is (an `&` is not an Alt letter).
  static String _plain(String t) => t.replaceAll('&', '&&');

  /// [title] with `&` before [letter] (taken now in [taken]); as it is
  /// when [letter] is null or not in it.
  static String _mnemonic(String title, String? letter, Set<String> taken) {
    final t = _plain(title);
    final at = letter == null
        ? -1
        : t.toLowerCase().indexOf(letter.toLowerCase());
    if (at < 0) return t;
    taken.add(letter!.toLowerCase());
    return '${t.substring(0, at)}&${t.substring(at)}';
  }

  /// The Alt letter of a [native] title, or null.
  @visibleForTesting
  static String? letterOf(String title) =>
      RegExp('&([^&])')
          .firstMatch(title.replaceAll('&&', ''))?[1]
          ?.toLowerCase();

  /// The keys of [menus]' items: Ctrl (+ Shift) with their key, and
  /// Ctrl+Y for an item that shows it. Each runs the item [current] has
  /// for that key when it is pressed, if enabled then.
  static Map<ShortcutActivator, VoidCallback> bindings(
    List<BarMenu> Function() current,
  ) => {
    for (final k in _keys(current()).keys)
      SingleActivator(k.$1, control: true, shift: k.$2): () {
        final i = _keys(current())[k];
        if (i != null && i.enabled) i.onSelect!();
      },
  };

  /// The items by their key and Shift (Ctrl always).
  static Map<(LogicalKeyboardKey, bool), BarItem> _keys(List<BarMenu> menus) {
    final out = <(LogicalKeyboardKey, bool), BarItem>{};
    void add(List<BarItem> items) {
      for (final i in items) {
        if (i.kind == BarItemKind.submenu) add(i.items);
        if (i.kind != BarItemKind.action) continue;
        if (i.shortcut case final s?) {
          out[(s.key, s.shift)] = i;
        }
        if (i.shortcutText == 'Ctrl+Y') {
          out[(LogicalKeyboardKey.keyY, false)] = i;
        }
      }
    }

    for (final m in menus) {
      add(m.items);
    }
    return out;
  }
}

class _WindowsBar extends StatefulWidget {
  const _WindowsBar({required this.menus, required this.child});
  final List<BarMenu> menus;
  final Widget child;

  @override
  State<_WindowsBar> createState() => _WindowsBarState();
}

// Each bar is an owner of the window's bar: when a screen replaces
// another, the new one shows its menus and the old one's dispose leaves
// them (only the last owner removes the bar).
class _WindowsBarState extends State<_WindowsBar> {
  void _send() {
    NativeMenuBar.set(
      this,
      WindowsMenuBar.native(widget.menus),
    ).catchError((Object e) => debugPrint('menu bar: $e'));
  }

  @override
  void initState() {
    super.initState();
    _send();
  }

  @override
  void didUpdateWidget(_WindowsBar old) {
    super.didUpdateWidget(old);
    _send();
  }

  @override
  void dispose() {
    NativeMenuBar.release(this)
        .catchError((Object e) => debugPrint('menu bar: $e'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: WindowsMenuBar.bindings(() => widget.menus),
    child: widget.child,
  );
}

/// The backend for [platform]: the Mac's bar, Windows' bar, or none (Linux,
/// the phones, the web).
MenuBarBackend menuBarBackendFor(TargetPlatform platform) => kIsWeb
    ? const NoMenuBar()
    : switch (platform) {
        TargetPlatform.macOS => const MacMenuBar(),
        TargetPlatform.windows => const WindowsMenuBar(),
        _ => const NoMenuBar(),
      };

/// The app wrapped in its menu bar for [platform] ([menus] builds it, from
/// the same platform), rebuilt when [listenable] fires (give it what the
/// items show: the settings, the CalcUndo, the theme) and when the focus
/// moves (Edit's items follow the focused text field). While a bar that
/// answers its own shortcuts is shown, [CalcUndo.menuBarOwnsKeys] is set.
class FamilyMenuBar extends StatefulWidget {
  FamilyMenuBar({
    super.key,
    required this.menus,
    required this.child,
    TargetPlatform? platform,
    this.listenable,
    this.backend,
  }) : platform = platform ?? defaultTargetPlatform;

  final List<BarMenu> Function(TargetPlatform platform) menus;
  final TargetPlatform platform;
  final Listenable? listenable;
  final MenuBarBackend? backend;
  final Widget child;

  @override
  State<FamilyMenuBar> createState() => _FamilyMenuBarState();
}

class _FamilyMenuBarState extends State<FamilyMenuBar> {
  MenuBarBackend get _backend =>
      widget.backend ?? menuBarBackendFor(widget.platform);

  // The bars in the tree: when a screen replaces another, the new one is
  // made before the old one is disposed, so the flag is theirs together.
  static final _live = <_FamilyMenuBarState>{};

  static void _update() =>
      CalcUndo.menuBarOwnsKeys = _live.any((s) => s._backend.ownsShortcuts);

  @override
  void initState() {
    super.initState();
    _live.add(this);
    _update();
  }

  @override
  void didUpdateWidget(FamilyMenuBar old) {
    super.didUpdateWidget(old);
    _update();
  }

  @override
  void dispose() {
    _live.remove(this);
    _update();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([?widget.listenable, FocusManager.instance]),
    builder: (context, child) =>
        _backend.wrap(widget.menus(widget.platform), child!),
    child: widget.child,
  );
}

/// What a [MacMenuBar] last sent: [shown] its signature, [menus] the items
/// sent, [actions] the callbacks they call now.
class _MacSent {
  _MacSent(this.shown);
  final String shown;
  List<PlatformMenuItem> menus = const [];
  List<VoidCallback?> actions = const [];
}
