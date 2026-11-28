import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortcuts/shortcuts.dart';
import 'package:skin_renderer/skin_renderer.dart' show chordOf;

import 'page_header.dart';

/// MENU → Keyboard keys: which computer keys press which calculator
/// functions. The user's changes are a skin's `shortcuts` (function →
/// chord specs); [build] makes the app's [ShortcutMap] from them, and
/// [onChanged] stores them (in the skin, as one undoable change).
Future<void> showShortcutEditor(
  BuildContext context, {
  required ShortcutMap Function(Map<String, List<String>> custom) build,
  required Map<String, List<String>> custom,
  required void Function(Map<String, List<String>> custom) onChanged,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) =>
        ShortcutEditor(build: build, custom: custom, onChanged: onChanged),
  ),
);

/// The page [showShortcutEditor] pushes.
class ShortcutEditor extends StatefulWidget {
  const ShortcutEditor({
    super.key,
    required this.build,
    required this.custom,
    required this.onChanged,
  });

  final ShortcutMap Function(Map<String, List<String>> custom) build;
  final Map<String, List<String>> custom;
  final void Function(Map<String, List<String>> custom) onChanged;

  @override
  State<ShortcutEditor> createState() => _ShortcutEditorState();
}

class _ShortcutEditorState extends State<ShortcutEditor> {
  late Map<String, List<String>> custom = {
    for (final e in widget.custom.entries) e.key: [...e.value],
  };
  late ShortcutMap map = widget.build(custom);
  String query = '';

  void _set(Map<String, List<String>> next) {
    setState(() {
      custom = next;
      map = widget.build(custom);
    });
    widget.onChanged(custom);
  }

  /// [fn] with exactly [chords]; a chord another function had is taken
  /// from it.
  void _give(String fn, List<Chord> chords) {
    final next = {
      for (final e in custom.entries) e.key: [...e.value],
    };
    for (final c in chords) {
      for (final e in map.functions.entries) {
        if (e.key != fn && e.value.chords.contains(c)) {
          next[e.key] = [
            for (final o in e.value.chords)
              if (o != c) o.spec,
          ];
        }
      }
    }
    next[fn] = [for (final c in chords) c.spec];
    _set(next);
  }

  String? _owner(Chord c, String except) {
    for (final e in map.functions.entries) {
      if (e.key != except && e.value.chords.contains(c)) return e.key;
    }
    return null;
  }

  Future<void> _add(String fn) async {
    final c = await showDialog<Chord>(
      context: context,
      builder: (_) => const _CaptureDialog(),
    );
    if (c == null || !mounted) return;
    final now = map.functions[fn]!.chords;
    if (now.contains(c)) return;
    if (menuBarUse(c, _os) case final use?) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${c.label} is the menu bar\'s $use'),
          content: const Text(
            'It stays with the menu bar. Choose another key for this function.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    if (_owner(c, fn) case final other?) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${c.label} is already $other'),
          content: Text('Give ${c.label} to $fn instead? $other loses it.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Give it'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    _give(fn, [...now, c]);
  }

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final names = map.functions.keys.toList()
      ..sort((a, b) {
        // Functions with a key first, then the rest, each alphabetically.
        final ka = map.functions[a]!.chords.isEmpty ? 1 : 0;
        final kb = map.functions[b]!.chords.isEmpty ? 1 : 0;
        return ka != kb ? ka - kb : a.toLowerCase().compareTo(b.toLowerCase());
      });
    final shown = [
      for (final n in names)
        if (q.isEmpty ||
            n.toLowerCase().contains(q) ||
            map.functions[n]!.chords.any(
              (c) => c.label.toLowerCase().contains(q),
            ))
          n,
    ];
    return Scaffold(
      appBar: AppBar(
        leading: const BackArrow(),
        title: const Text('Keyboard keys'),
        actions: [
          TextButton(
            onPressed: custom.isEmpty ? null : () => _set({}),
            child: const Text('Reset to defaults'),
          ),
          const CloseAll(),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search a function or a key',
                ),
                onChanged: (v) => setState(() => query = v),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final fn in shown) _row(fn, map.functions[fn]!),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    String fn,
    ({
      List<String> presses,
      List<Chord> chords,
      List<Chord> defaults,
      bool changed,
    })
    f,
  ) => ListTile(
    key: ValueKey('shortcut-$fn'),
    title: Text(fn),
    subtitle: Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final c in f.chords)
          InputChip(
            label: Text(c.label),
            deleteButtonTooltipMessage: 'Remove ${c.label}',
            onDeleted: () => _give(fn, [
              for (final o in f.chords)
                if (o != c) o,
            ]),
          ),
        if (f.chords.isEmpty) const Text('No key'),
        if (f.changed)
          TextButton(
            onPressed: () => _set({...custom}..remove(fn)),
            child: Text(
              f.defaults.isEmpty
                  ? 'Default (none)'
                  : 'Default (${f.defaults.map((c) => c.label).join(' ')})',
            ),
          ),
      ],
    ),
    trailing: IconButton(
      icon: const Icon(Icons.add),
      tooltip: 'Add a key',
      onPressed: () => _add(fn),
    ),
  );
}

/// "Press a key": the next key pressed, as a chord (modifier keys alone
/// are waited past). Cancel closes it with nothing.
class _CaptureDialog extends StatelessWidget {
  const _CaptureDialog();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Press a key'),
    content: Focus(
      autofocus: true,
      onKeyEvent: (_, e) {
        // Escape cancels and Tab is left alone, so neither can be given
        // to a function by accident.
        if (e is KeyDownEvent) {
          if (e.logicalKey == LogicalKeyboardKey.escape) {
            Navigator.pop(context);
          } else if (e.logicalKey != LogicalKeyboardKey.tab) {
            if (chordOf(e) case final c?) Navigator.pop(context, c);
          }
        }
        return KeyEventResult.handled;
      },
      child: const Text(
        'Press the key, with Shift, Ctrl, Alt or Option if you want. '
        'Escape cancels.',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
    ],
  );
}

/// This computer, as shortcuts' menuBarUse names it.
String get _os => switch (defaultTargetPlatform) {
  TargetPlatform.macOS => 'macos',
  TargetPlatform.windows => 'windows',
  _ => 'linux',
};
