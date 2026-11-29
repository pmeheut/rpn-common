import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// Named states kept on this device, one file each in [dir]: one setup
/// per job or per course. What a state holds is the app's: it gives the
/// file's content for a state ([wrap], by default the state itself) and
/// the state in a file's text ([unwrap], null when it is not one), so a
/// state file can be the app's backup file.
class SavedStates {
  SavedStates(
    this.dir, {
    Map<String, Object?> Function(Map<String, Object?> state)? wrap,
    Map<String, Object?>? Function(String text)? unwrap,
  }) : wrap = wrap ?? ((s) => s),
       unwrap = unwrap ?? _plain;

  final Directory dir;
  final Map<String, Object?> Function(Map<String, Object?> state) wrap;
  final Map<String, Object?>? Function(String text) unwrap;

  static Map<String, Object?>? _plain(String text) {
    try {
      final j = jsonDecode(text);
      return j is Map<String, Object?> ? j : null;
    } on FormatException {
      return null;
    }
  }

  /// [name] as a file name: letters and digits of any language, spaces,
  /// - and _ (no path or control characters), at most 40; empty when
  /// nothing is left.
  static String clean(String name) => name
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N} _\-]', unicode: true), '')
      .trim()
      .characters
      .take(40)
      .toString()
      .trim();

  /// Names Windows keeps for devices, refused as file names whatever the
  /// extension (CON.json cannot be created).
  static bool reserved(String name) => RegExp(
    r'^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])$',
    caseSensitive: false,
  ).hasMatch(name.trim());

  File _file(String name) => File('${dir.path}/${clean(name)}.json');

  /// The names, most recently saved first.
  List<String> list() {
    if (!dir.existsSync()) return [];
    final files =
        dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.json'))
            .toList()
          ..sort(
            (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
          );
    return [
      for (final f in files)
        f.uri.pathSegments.last.replaceFirst(RegExp(r'\.json$'), ''),
    ];
  }

  bool exists(String name) => _file(name).existsSync();

  void save(String name, Map<String, Object?> state) {
    dir.createSync(recursive: true);
    _file(name).writeAsStringSync(jsonEncode(wrap(state)));
  }

  /// The state saved as [name]; null when it cannot be read or is not a
  /// state.
  Map<String, Object?>? read(String name) {
    try {
      return unwrap(_file(name).readAsStringSync());
    } on Object {
      return null;
    }
  }

  void rename(String from, String to) => _file(from).renameSync(_file(to).path);

  void delete(String name) => _file(name).deleteSync();
}

/// The list of saved states: save the current one under a name, switch to
/// one, rename, duplicate or delete.
class SavedStatesScreen extends StatefulWidget {
  const SavedStatesScreen({
    super.key,
    required this.states,
    required this.current,
    required this.onLoad,
    this.replaced =
        'The calculators, their programs and settings are replaced by this '
        'state. Save the current one first to keep it.',
  });

  final SavedStates states;

  /// The calculator's state as it is now (saved first). It may throw a FileSystemException when
  /// the state cannot be read; nothing is saved then, and the reason is shown.
  final Map<String, Object?> Function() current;

  /// Replaces the calculators by a saved state.
  final void Function(Map<String, Object?> state) onLoad;

  /// What switching replaces, told before switching.
  final String replaced;

  @override
  State<SavedStatesScreen> createState() => _SavedStatesScreenState();
}

class _SavedStatesScreenState extends State<SavedStatesScreen> {
  SavedStates get s => widget.states;

  Future<String?> _askName(String title, [String initial = '']) =>
      showDialog<String>(
        context: context,
        builder: (_) => _NameDialog(title: title, initial: initial),
      );

  void _note(String text) {
    final m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(SnackBar(content: Text(text)));
  }

  /// [change] to the files, a short message instead when it fails (a
  /// read-only folder, a full disk).
  void _files(void Function() change) {
    try {
      setState(change);
    } on FileSystemException catch (e) {
      _note('Not done: ${e.osError?.message ?? e.message}');
    }
  }

  Future<bool> _confirm(String title, String body, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ==
      true;

  /// A name not empty, and if taken, replacing it agreed. Renaming
  /// [initial] to itself in other capitals replaces nothing (a Mac's or
  /// Windows' files are the same then).
  Future<String?> _newName(
    String title, [
    String initial = '',
    bool renaming = false,
  ]) async {
    final raw = await _askName(title, initial);
    if (raw == null) return null;
    final name = SavedStates.clean(raw);
    if (name.isEmpty) return null;
    if (SavedStates.reserved(name)) {
      _note('"$name" cannot be used as a name');
      return null;
    }
    final itself = renaming && name.toLowerCase() == initial.toLowerCase();
    if (!itself &&
        s.exists(name) &&
        !await _confirm(
          'Replace "$name"?',
          'A state of that name is already saved.',
          'Replace',
        )) {
      return null;
    }
    return name;
  }

  Future<void> _saveCurrent() async {
    final name = await _newName('Save the current state as');
    if (name == null) return;
    // Inside _files: current() may fail too (an app that cannot write its state throws a
    // FileSystemException), and is then reported like a failed save instead of escaping.
    _files(() => s.save(name, widget.current()));
  }

  Future<void> _load(String name) async {
    final state = s.read(name);
    if (state == null) return _note('"$name" cannot be read');
    if (!await _confirm('Switch to "$name"?', widget.replaced, 'Switch')) {
      return;
    }
    if (mounted) Navigator.pop(context);
    widget.onLoad(state);
  }

  Future<void> _action(String name, String what) async {
    switch (what) {
      case 'rename':
        final to = await _newName('Rename "$name"', name, true);
        if (to != null && to != name) _files(() => s.rename(name, to));
      case 'duplicate':
        final state = s.read(name);
        if (state == null) return _note('"$name" cannot be read');
        final to = await _newName('Copy "$name" as', '$name copy');
        if (to != null) _files(() => s.save(to, state));
      case 'delete':
        if (await _confirm(
          'Delete "$name"?',
          'This cannot be undone.',
          'Delete',
        )) {
          _files(() => s.delete(name));
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = s.list();
    return Scaffold(
      appBar: AppBar(title: const Text('Saved states')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _saveCurrent,
        icon: const Icon(Icons.add),
        label: const Text('Save the current state'),
      ),
      body: names.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No saved state yet. Save the current one to come back to '
                  'it later, or keep one per job or per course.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              children: [
                for (final n in names)
                  ListTile(
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: Text(n),
                    onTap: () => _load(n),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'More for "$n"',
                      onSelected: (w) => _action(n, w),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'rename', child: Text('Rename')),
                        PopupMenuItem(
                          value: 'duplicate',
                          child: Text('Duplicate'),
                        ),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Asks for a name; its text field's controller is disposed with it.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});
  final String title, initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: text,
      autofocus: true,
      decoration: const InputDecoration(hintText: 'Name'),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, text.text),
        child: const Text('OK'),
      ),
    ],
  );
}

/// Asks before "Reset everything": [what] (the app's calculators,
/// programs and settings) back to how they were when the app was
/// installed. True when agreed. The saved states are not touched.
Future<bool> confirmResetEverything(
  BuildContext context, {
  String what = 'The calculators, their programs and all the settings',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reset everything?'),
        content: Text(
          '$what go back to how they were when the app was installed. '
          'Saved states are kept. This cannot be undone: save the current '
          'state first to keep it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    ) ==
    true;
