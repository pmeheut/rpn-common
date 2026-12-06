import 'package:material_ui/material_ui.dart';

import 'page_header.dart';

/// Where an entry sits in MENU: the family order, with the
/// AI assistant first.
/// Entries are shown in this order; entries of one slot in the order given.
/// An app's own entries take the slot they belong with: [tools] for things
/// done to the calculator (Undo, Copy X, Paste, a stopwatch…), [settings]
/// for how it behaves (key feedback, shortcuts…). Actions may sit in any
/// slot: they are one tap on the first page.
enum MenuSlot {
  assistant,
  calculator,
  tools,
  display,
  theme,
  settings,
  programs,
  backup,
  aiLink,
  help,
  feedback,
  about,
}

/// Lets a MENU page go back to the titles or close MENU.
abstract interface class MenuNav {
  /// Back to the list of titles.
  void back();

  /// Closes MENU.
  void close();

  /// Opens the page [id] (an entry's [MenuEntry.id]).
  void open(String id);
}

/// One of a page's [MenuEntry.choices]: [title], ticked when [checked].
class MenuChoice {
  const MenuChoice(this.title, {required this.checked, required this.onSelect});
  final String title;
  final bool checked;
  final VoidCallback onSelect;
}

/// One line of MENU's first page: it opens a page of its own inside the
/// sheet ([MenuEntry.page]) or does something ([MenuEntry.action]).
class MenuEntry {
  /// A page inside the sheet: [pageBuilder] gives its items, drawn as panels;
  /// put [menuJoin] between two items to draw them in one panel.
  const MenuEntry.page({
    required this.id,
    required this.slot,
    required this.icon,
    required this.title,
    this.summary,
    this.enabled,
    this.choices,
    required List<Widget> Function(BuildContext context, MenuNav nav)
    this.pageBuilder,
  }) : onTap = null,
       closeFirst = false;

  /// An action: [onTap] runs after MENU is closed when [closeFirst] (a
  /// page drawn over the calculator), or with MENU left open under it (a
  /// page pushed over MENU, whose back arrow comes back to it).
  const MenuEntry.action({
    required this.id,
    required this.slot,
    required this.icon,
    required this.title,
    this.summary,
    this.enabled,
    required VoidCallback this.onTap,
    this.closeFirst = true,
  }) : pageBuilder = null,
       choices = null;

  final String id;
  final MenuSlot slot;
  final IconData icon;
  final String title;

  /// The line under the title (where the page stands); read each time the
  /// sheet rebuilds: when it opens, changes page, or [showMenuSheet]'s
  /// `listenable` fires.
  final String? Function()? summary;

  /// Whether the line can be tapped now (Undo with nothing to undo is
  /// greyed); read when [summary] is. Null: always.
  final bool Function()? enabled;

  /// A page's items (null for an action).
  final List<Widget> Function(BuildContext context, MenuNav nav)? pageBuilder;
  final VoidCallback? onTap;
  final bool closeFirst;

  /// The page's main choice, when it is one of a few values (the model, the
  /// theme): the menu bar's View shows them as a submenu, ticked. Read each
  /// time the bar rebuilds. Null or empty: not in View.
  final List<MenuChoice> Function()? choices;

  bool get isPage => pageBuilder != null;

  /// Help, Send feedback and About, as every app has them.
  /// [summary] is read at each rebuild (it may name the model in use).
  static MenuEntry help(VoidCallback onTap, {String? Function()? summary}) =>
      MenuEntry.action(
        id: 'help',
        slot: MenuSlot.help,
        icon: Icons.help_outline,
        title: 'Help',
        summary: summary,
        onTap: onTap,
        closeFirst: false,
      );

  static MenuEntry feedback(VoidCallback onTap) => MenuEntry.action(
    id: 'feedback',
    slot: MenuSlot.feedback,
    icon: Icons.feedback_outlined,
    title: 'Send feedback',
    summary: () => 'A bug, an idea or a question',
    onTap: onTap,
    closeFirst: false,
  );

  static MenuEntry about(VoidCallback onTap) => MenuEntry.action(
    id: 'about',
    slot: MenuSlot.about,
    icon: Icons.info_outline,
    title: 'About',
    summary: () => 'Version, website, privacy, licences',
    onTap: onTap,
    closeFirst: false,
  );
}

/// Put between two items of a page to draw them in one panel.
const Widget menuJoin = _Join();

class _Join extends StatelessWidget {
  const _Join();
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// [entries] in MENU order (by slot, then as given).
List<MenuEntry> menuOrder(List<MenuEntry> entries) {
  final indexed = [for (var i = 0; i < entries.length; i++) (i, entries[i])];
  indexed.sort(
    (a, b) => a.$2.slot.index != b.$2.slot.index
        ? a.$2.slot.index - b.$2.slot.index
        : a.$1 - b.$1,
  );
  return [for (final (_, e) in indexed) e];
}

/// MENU: a bottom sheet with a short
/// list of titles, each with a line saying where it stands; a title opens
/// its page in the sheet, or an action. The arrow goes back one page, the
/// × closes MENU, and so does the system back gesture, a page at a time.
///
/// [listenable] (the app's settings) rebuilds the sheet when it changes.
/// [page] opens MENU on that page (coming back from a page drawn over the
/// calculator). [context] must be the calculator screen's.
///
/// When MENU closes, the keyboard focus goes back where it was before (the
/// calculator, on a computer), if that is still on screen; an action that
/// rebuilt the screen (another model) owns its focus. The returned future
/// completes then.
Future<void> showMenuSheet(
  BuildContext context, {
  required List<MenuEntry> entries,
  Listenable? listenable,
  String? page,
  String title = 'Menu',
}) async {
  final focus = FocusManager.instance.primaryFocus;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => MenuSheet(
      entries: entries,
      listenable: listenable,
      page: page,
      title: title,
    ),
  );
  restoreFocus(focus);
}

/// Gives the focus back to [node] if it is still on screen and its page is
/// the one in front (not when an action opened a page over it, or rebuilt
/// the screen).
void restoreFocus(FocusNode? node) {
  final at = node?.context;
  if (node == null || at == null || !at.mounted || !node.canRequestFocus) {
    return;
  }
  if (ModalRoute.of(at)?.isCurrent == false) return;
  node.requestFocus();
}

/// The sheet's content; [showMenuSheet] shows it.
class MenuSheet extends StatefulWidget {
  const MenuSheet({
    super.key,
    required this.entries,
    this.listenable,
    this.page,
    this.title = 'Menu',
  });

  final List<MenuEntry> entries;
  final Listenable? listenable;
  final String? page;
  final String title;

  @override
  State<MenuSheet> createState() => _MenuSheetState();
}

class _MenuSheetState extends State<MenuSheet> implements MenuNav {
  late String? _page = widget.page;

  MenuEntry? get _open {
    for (final e in widget.entries) {
      if (e.id == _page && e.isPage) return e;
    }
    return null;
  }

  @override
  void back() => setState(() => _page = null);

  /// Closes the sheet itself, even with a page pushed over it, and does
  /// nothing once it is gone (a call after an await).
  @override
  void close() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final nav = Navigator.of(context);
    if (route.isCurrent) {
      nav.pop();
    } else {
      nav.removeRoute(route);
    }
  }

  @override
  void open(String id) => setState(() => _page = id);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.listenable ?? const _Never(),
    builder: (context, _) {
      final page = _open;
      return PopScope(
        canPop: page == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) back();
        },
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (page != null)
                PageHeader(page.title, onBack: back, onClose: close)
              else
                PageHeader(widget.title, back: false, onClose: close),
              Flexible(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: menuPanels(
                        context,
                        page == null
                            ? [
                                for (final e in menuOrder(widget.entries))
                                  _title(e),
                              ]
                            : page.pageBuilder!(context, this),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _title(MenuEntry e) {
    final summary = e.summary?.call();
    return ListTile(
      enabled: e.enabled?.call() ?? true,
      key: Key('menu-${e.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: Icon(e.icon),
      title: Text(e.title),
      subtitle: summary == null ? null : Text(summary),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        if (e.isPage) return open(e.id);
        if (e.closeFirst) close();
        e.onTap!();
      },
    );
  }
}

/// [items] drawn as MENU's raised panels, in the key colour like keys on
/// the case; items joined by [menuJoin] share one,
/// with a thin line between them.
List<Widget> menuPanels(BuildContext context, List<Widget> items) {
  final groups = <List<Widget>>[];
  var join = false;
  for (final w in items) {
    if (w is _Join) {
      join = true;
    } else if (join && groups.isNotEmpty) {
      groups.last.add(w);
      join = false;
    } else {
      groups.add([w]);
    }
  }
  final scheme = Theme.of(context).colorScheme;
  Widget pad(Widget w) => w is SegmentedButton
      ? Padding(padding: const EdgeInsets.all(12), child: w)
      : w;
  return [
    for (final g in groups)
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < g.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: scheme.outlineVariant,
                  ),
                pad(g[i]),
              ],
            ],
          ),
        ),
      ),
  ];
}

/// A MENU page line that opens something else: a page drawn over the
/// calculator ([closeFirst], MENU is closed first) or pushed over MENU.
Widget menuLink(
  MenuNav nav, {
  required IconData icon,
  required String title,
  String? subtitle,
  required VoidCallback onTap,
  bool closeFirst = true,
}) => ListTile(
  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
  leading: Icon(icon),
  title: Text(title),
  subtitle: subtitle == null ? null : Text(subtitle),
  trailing: const Icon(Icons.chevron_right),
  onTap: () {
    if (closeFirst) nav.close();
    onTap();
  },
);

class _Never implements Listenable {
  const _Never();
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}
