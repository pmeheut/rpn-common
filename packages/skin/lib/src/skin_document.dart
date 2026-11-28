import 'dart:convert';

import 'skin_model.dart';

/// One edit of a skin: set the value at [path] (keys of objects, indexes of
/// lists) of the skin file.
class SkinChange {
  SkinChange({
    required this.path,
    required this.value,
    required this.before,
    required this.label,
    this.author = 'user',
    DateTime? time,
    this.enabled = true,
  }) : time = time ?? DateTime.now();

  /// Where, e.g. `['keyStyles', 'default', 'gSize']`.
  final List<Object> path;

  /// The new value (JSON), and the one it replaced; null [before] means the
  /// property did not exist. A null [value] removes the property.
  final Object? value, before;

  /// In plain words: `g labels: size 22 % → 18 %`.
  final String label;

  /// `user` or `ai`.
  final String author;
  final DateTime time;
  bool enabled;

  String get pathText => path.join('.');

  /// True when setting [path] also changes what [other] sets (same place, or
  /// a place that holds it).
  bool covers(SkinChange other) =>
      path.length <= other.path.length &&
      [for (var i = 0; i < path.length; i++) path[i] == other.path[i]]
          .every((x) => x);

  Map<String, Object?> toJson() => {
    'path': path,
    'value': value,
    'before': before,
    'label': label,
    'author': author,
    'time': time.toUtc().toIso8601String(),
    'enabled': enabled,
  };

  static SkinChange fromJson(Map<String, Object?> j) => SkinChange(
    path: [for (final p in j['path'] as List) p as Object],
    value: j['value'],
    before: j['before'],
    label: '${j['label'] ?? ''}',
    author: '${j['author'] ?? 'user'}',
    time: DateTime.tryParse('${j['time']}'),
    enabled: j['enabled'] != false,
  );
}

/// A refused edit, with the reason in plain words.
class SkinEditException implements Exception {
  SkinEditException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A user's skin: a base skin file and the list of changes on top of it,
/// with undo / redo, on/off switches, deletion, merging and named
/// snapshots.
class SkinDocument {
  SkinDocument({
    required this.name,
    required this.baseId,
    required Map<String, Object?> base,
    this.inlineBase = false,
    List<SkinChange>? changes,
    List<SkinChange>? redo,
    Map<String, List<SkinChange>>? snapshots,
  }) : _base = _copy(base) as Map<String, Object?>,
       changes = changes ?? [],
       redoList = redo ?? [],
       snapshots = snapshots ?? {} {
    _rebuild();
  }

  String name;

  /// The built-in skin this one starts from (its `id`).
  final String baseId;

  /// True after [merge]: the base is kept in the document, not taken from
  /// the built-in skin.
  bool inlineBase;
  Map<String, Object?> _base;
  Map<String, Object?> get base => _base;

  final List<SkinChange> changes;
  final List<SkinChange> redoList;
  final Map<String, List<SkinChange>> snapshots;

  late Skin _skin;
  late Map<String, Object?> _json;

  /// The skin with the switched-on changes applied.
  Skin get skin => _skin;

  /// Its file content.
  Map<String, Object?> get json => _json;

  /// The value at [path] in the current skin, or null.
  Object? valueAt(List<Object> path) => _get(_json, path);

  /// Applies a new change setting [path] to [value]. Refused (nothing
  /// changes) if the skin would be invalid. A change that sets the value it
  /// already has is ignored.
  ///
  /// With [amendLast], a last change of the same [path] is updated instead
  /// of adding one (a slider being dragged makes one change, not fifty).
  void set(
    List<Object> path,
    Object? value,
    String label, {
    String author = 'user',
    bool amendLast = false,
  }) {
    final last = changes.lastOrNull;
    if (amendLast &&
        last != null &&
        last.enabled &&
        last.pathText == path.join('.')) {
      final c = SkinChange(
        path: path,
        value: _copy(value),
        before: last.before,
        label: label,
        author: author,
      );
      final same = jsonEncode(c.before) == jsonEncode(value);
      final list = [...changes.sublist(0, changes.length - 1), if (!same) c];
      _try(list);
      changes
        ..clear()
        ..addAll(list);
      redoList.clear();
      _rebuild();
      return;
    }
    final before = _copy(valueAt(path));
    if (jsonEncode(before) == jsonEncode(value)) return;
    final c = SkinChange(
      path: path,
      value: _copy(value),
      before: before,
      label: label,
      author: author,
    );
    _try([...changes, c]);
    changes.add(c);
    redoList.clear();
    _rebuild();
  }

  /// The file content [set] of [path] to [value] would give, without
  /// changing anything; throws [SkinEditException] when it would break the
  /// skin. Lets a caller check a change's effect before making it.
  Map<String, Object?> jsonWith(List<Object> path, Object? value) {
    final c = SkinChange(
      path: path,
      value: _copy(value),
      before: null,
      label: '',
      author: '',
    );
    return _apply([...changes, c]).$1;
  }

  bool get canUndo => changes.isNotEmpty;
  bool get canRedo => redoList.isNotEmpty;

  void undo() {
    if (!canUndo) return;
    final c = changes.removeLast();
    try {
      _rebuild();
    } on SkinEditException {
      changes.add(c);
      rethrow;
    }
    redoList.add(c);
  }

  void redo() {
    if (!canRedo) return;
    final c = redoList.last;
    _try([...changes, c]);
    redoList.removeLast();
    changes.add(c);
    _rebuild();
  }

  /// Switches change [i] on or off.
  void setEnabled(int i, bool on) {
    final c = changes[i];
    if (c.enabled == on) return;
    c.enabled = on;
    try {
      _rebuild();
    } on SkinEditException {
      c.enabled = !on;
      rethrow;
    }
  }

  /// Deletes the changes at [indexes]; returns them (newest last) so the
  /// caller can offer an immediate undo with [restore].
  List<(int, SkinChange)> delete(Iterable<int> indexes) {
    final sorted = indexes.toSet().toList()..sort();
    final removed = [for (final i in sorted) (i, changes[i])];
    final kept = [
      for (var i = 0; i < changes.length; i++)
        if (!sorted.contains(i)) changes[i],
    ];
    _try(kept);
    changes
      ..clear()
      ..addAll(kept);
    _rebuild();
    return removed;
  }

  /// Puts back changes returned by [delete].
  void restore(List<(int, SkinChange)> removed) {
    for (final (i, c) in removed) {
      changes.insert(i.clamp(0, changes.length), c);
    }
    _rebuild();
  }

  /// Change [i] has no visible effect because a later switched-on change
  /// sets the same property (or one holding it).
  bool isReplaced(int i) {
    final c = changes[i];
    for (var j = i + 1; j < changes.length; j++) {
      if (changes[j].enabled && changes[j].covers(c)) return true;
    }
    return false;
  }

  /// Folds the switched-on changes into the base and empties the lists.
  void merge() {
    _base = _copy(_json) as Map<String, Object?>;
    inlineBase = true;
    changes.clear();
    redoList.clear();
    _rebuild();
  }

  /// Saves the current list of changes under [name].
  void saveSnapshot(String name) => snapshots[name] = [
    for (final c in changes) SkinChange.fromJson(c.toJson()),
  ];

  /// Replaces the list of changes by snapshot [name] (the current list can
  /// be saved first).
  void loadSnapshot(String name) {
    final s = snapshots[name];
    if (s == null) return;
    final list = [for (final c in s) SkinChange.fromJson(c.toJson())];
    _try(list);
    changes
      ..clear()
      ..addAll(list);
    redoList.clear();
    _rebuild();
  }

  /// A newer version of the built-in base (app update): the changes are
  /// re-applied on top of it. Changes that no longer apply are switched
  /// off and returned.
  List<SkinChange> rebase(Map<String, Object?> newBase) {
    if (inlineBase) return const [];
    final old = _base;
    _base = _copy(newBase) as Map<String, Object?>;
    final off = <SkinChange>[];
    final ok = <SkinChange>[];
    for (final c in changes.where((c) => c.enabled)) {
      try {
        _apply([...ok, c]);
        ok.add(c);
      } on SkinEditException {
        c.enabled = false;
        off.add(c);
      }
    }
    try {
      _rebuild();
    } on SkinEditException {
      _base = old;
      rethrow;
    }
    return off;
  }

  // --- applying ---

  void _rebuild() {
    final (json, skin) = _apply(changes);
    _json = json;
    _skin = skin;
  }

  void _try(List<SkinChange> list) => _apply(list);

  (Map<String, Object?>, Skin) _apply(List<SkinChange> list) {
    final j = _copy(_base) as Map<String, Object?>;
    for (final c in list) {
      if (c.enabled) _set(j, c.path, _copy(c.value));
    }
    try {
      return (j, Skin.fromJson(j));
    } on SkinFormatException catch (e) {
      throw SkinEditException('This change would break the skin: ${e.message}');
    } on Object catch (e) {
      throw SkinEditException('This change would break the skin: $e');
    }
  }

  /// `@id` in a path picks the item of a list whose `id` is that (a
  /// layout by name, whatever its position in the list).
  static int? _byId(List<Object?> list, String p) {
    final id = p.substring(1);
    final i = list.indexWhere((x) => x is Map && x['id'] == id);
    return i < 0 ? null : i;
  }

  static Object? _get(Object? node, List<Object> path) {
    for (var p in path) {
      if (node is List && p is String && p.startsWith('@')) {
        p = _byId(node, p) ?? -1;
      }
      // A number names a map entry too: keys.36 is the key "36".
      if (node is Map && p is int) p = '$p';
      if (node is Map && p is String) {
        node = node[p];
      } else if (node is List && p is int && p >= 0 && p < node.length) {
        node = node[p];
      } else {
        return null;
      }
    }
    return node;
  }

  static void _set(Map<String, Object?> root, List<Object> path, Object? v) {
    if (path.isEmpty) throw SkinEditException('Nothing to change');
    Object? node = root;
    for (var i = 0; i < path.length - 1; i++) {
      var p = path[i];
      if (node is List && p is String && p.startsWith('@')) {
        p = _byId(node, p) ?? -1;
      }
      Object? next;
      if (node is Map && p is int) p = '$p';
      if (node is Map<String, Object?> && p is String) {
        next = node[p] ??= <String, Object?>{};
      } else if (node is List && p is int && p >= 0 && p < node.length) {
        next = node[p];
      } else {
        throw SkinEditException(
          'No place "${path.take(i + 1).join('.')}" in the skin',
        );
      }
      node = next;
    }
    var last = path.last;
    if (node is List && last is String && last.startsWith('@')) {
      last = _byId(node, last) ?? -1;
    }
    if (node is Map && last is int) last = '$last';
    if (node is Map<String, Object?> && last is String) {
      if (v == null) {
        node.remove(last);
      } else {
        node[last] = v;
      }
    } else if (node is List &&
        last is int &&
        last >= 0 &&
        last <= node.length) {
      if (last == node.length) {
        node.add(v);
      } else {
        node[last] = v;
      }
    } else {
      throw SkinEditException('No place "${path.join('.')}" in the skin');
    }
  }

  static Object? _copy(Object? v) =>
      v == null ? null : jsonDecode(jsonEncode(v));

  // --- file ---

  static const fileVersion = 1;

  Map<String, Object?> toJson() => {
    'skinDocument': fileVersion,
    'name': name,
    'base': baseId,
    if (inlineBase) 'inlineBase': _base,
    'changes': [for (final c in changes) c.toJson()],
    'redo': [for (final c in redoList) c.toJson()],
    'snapshots': {
      for (final e in snapshots.entries)
        e.key: [for (final c in e.value) c.toJson()],
    },
  };

  /// Reads a document; [builtIn] gives the built-in skin file for an id.
  static SkinDocument fromJson(
    Map<String, Object?> j,
    Map<String, Object?>? Function(String id) builtIn,
  ) {
    if (j['skinDocument'] != fileVersion) {
      throw SkinEditException('Not a skin file of this version');
    }
    final id = '${j['base']}';
    final inline = j['inlineBase'];
    final base = inline is Map<String, Object?> ? inline : builtIn(id);
    if (base == null) throw SkinEditException('Unknown base skin "$id"');
    List<SkinChange> list(Object? l) => [
      if (l is List)
        for (final c in l) SkinChange.fromJson(c as Map<String, Object?>),
    ];
    return SkinDocument(
      name: '${j['name'] ?? id}',
      baseId: id,
      base: base,
      inlineBase: inline is Map,
      changes: list(j['changes']),
      redo: list(j['redo']),
      snapshots: {
        if (j['snapshots'] case final Map<String, Object?> s)
          for (final e in s.entries) e.key: list(e.value),
      },
    );
  }
}
