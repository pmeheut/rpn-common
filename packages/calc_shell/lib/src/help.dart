import 'package:material_ui/material_ui.dart';

import 'page_header.dart';

/// One function of one key, as MENU → Help lists it. The app gives the
/// words; the page knows nothing of any model.
class HelpItem {
  const HelpItem({
    required this.name,
    required this.text,
    this.key,
    this.shift = '',
    this.keying = '',
    this.section,
  });

  /// What is printed on the key or above it: `FIX`, `sin`, `7`.
  final String name;

  /// What it does, in the app's own words.
  final String text;

  /// The key it belongs to (any value the app uses for keys), so the help
  /// for one key can be picked out: see [showKeyHelpSheet].
  final Object? key;

  /// '' for the key's own function, 'f' or 'g' for a shifted one: drawn in
  /// the theme's accent (gold) or second accent (blue). Other shifts (h, a
  /// prefix) are drawn plain.
  final String shift;

  /// How to key it, shown next to a shifted function: `f 7`.
  final String keying;

  /// A heading the item sits under; a new heading starts when it changes.
  final String? section;
}

/// MENU → Help: [items] in the order given, with a search field over names
/// and texts. [onAskKey], when given, adds "Tap a key": it closes the page
/// so the user can tap the key they want explained.
Future<void> showHelpScreen(
  BuildContext context, {
  required String title,
  required List<HelpItem> items,
  VoidCallback? onAskKey,
  String searchHint = 'Search the keys',
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => HelpScreen(
      title: title,
      items: items,
      onAskKey: onAskKey,
      searchHint: searchHint,
    ),
  ),
);

/// The page [showHelpScreen] pushes.
class HelpScreen extends StatefulWidget {
  const HelpScreen({
    super.key,
    required this.title,
    required this.items,
    this.onAskKey,
    this.searchHint = 'Search the keys',
  });

  final String title;
  final List<HelpItem> items;
  final VoidCallback? onAskKey;
  final String searchHint;

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final q = helpFold(query.trim());
    final shown = [
      for (final e in widget.items)
        if (q.isEmpty ||
            helpFold(e.name).contains(q) ||
            helpFold(e.text).contains(q) ||
            helpFold(e.section ?? '').contains(q))
          e,
    ];
    return Scaffold(
      appBar: AppBar(
        leading: const BackArrow(),
        title: Text(widget.title),
        actions: [
          if (widget.onAskKey != null)
            TextButton.icon(
              key: const Key('help-tap-a-key'),
              icon: const Icon(Icons.touch_app_outlined),
              label: const Text('Tap a key'),
              onPressed: () {
                closeAll(context);
                widget.onAskKey!();
              },
            ),
          const CloseAll(),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                key: const Key('help-search'),
                decoration: InputDecoration(
                  labelText: 'Search',
                  prefixIcon: const Icon(Icons.search),
                  hintText: widget.searchHint,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => query = v),
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text('Nothing found'))
                  : ListView.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, i) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (shown[i].section case final s?
                              when i == 0 || shown[i - 1].section != s)
                            _SectionTitle(s),
                          HelpTile(shown[i]),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What one key does: the [items] the app picked for it, in a sheet over
/// the calculator.
Future<void> showKeyHelpSheet(
  BuildContext context, {
  required String title,
  required List<HelpItem> items,
}) => showModalBottomSheet<void>(
  context: context,
  builder: (context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      children: [
        PageHeader(title),
        for (final e in items) HelpTile(e),
        const SizedBox(height: 8),
      ],
    ),
  ),
);

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// One line of help: the name (gold for f, blue for g), how to key it,
/// and what it does.
class HelpTile extends StatelessWidget {
  const HelpTile(this.item, {super.key});
  final HelpItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (item.shift) {
      'f' => theme.colorScheme.primary,
      'g' => theme.colorScheme.secondary,
      _ => null,
    };
    // One label for a screen reader: name, how to key it, what it does.
    return MergeSemantics(
      child: ListTile(
        title: Row(
          children: [
            Text(
              item.name,
              style: theme.textTheme.titleMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (item.keying.isNotEmpty) ...[
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  item.keying,
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(item.text),
      ),
    );
  }
}

/// [s] for searching: lower case, accents and ligatures folded, so
/// "resume" finds "Résumé".
String helpFold(String s) {
  final out = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    out.write(_folds[c] ?? c);
  }
  return out.toString();
}

const _folds = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'æ': 'ae',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'œ': 'oe',
  'ß': 'ss',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ğ': 'g',
  'ı': 'i',
  'ł': 'l',
  'ő': 'o',
  'ű': 'u',
  'š': 's',
  'ž': 'z',
  'ź': 'z',
  'ż': 'z',
  'ś': 's',
  'ć': 'c',
  'ń': 'n',
  'ą': 'a',
  'ę': 'e',
  'č': 'c',
  'ř': 'r',
  'ý': 'y',
  'ÿ': 'y',
};
