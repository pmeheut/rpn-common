/// The AI-link tools every app of the family shares, with the same names,
/// arguments and meaning (README: "The family contract"): the skin tools
/// and the settings tools. The calculator tools (get_state, press_keys…)
/// are each app's, to the same contract.
library;

import 'dart:convert';
import 'dart:io' show Platform;

import 'package:shortcuts/shortcuts.dart'
    show Chord, canonicalFunction, menuBarUse;
import 'package:skin/skin.dart';

import 'mcp_server.dart';

/// What the skin tools need from the app.
abstract interface class SkinTarget {
  /// The shown calculator's skin, created from the built-in one if needed.
  SkinDocument get skinDoc;

  /// After a change of [skinDoc]: save and redraw.
  void skinDocChanged();

  /// The layout of the window, by id (`large-screen`…).
  String get layoutShown;
}

/// get_skin, change_skin, undo_skin_change, redo_skin_change. [author]
/// marks the changes ("AI link", "Assistant"). [keyboardFunctions] are the
/// functions of the calculator shown that keyboard keys can be given (an
/// app's `ShortcutMap.functions.keys`): change_skin then refuses keys for
/// any other name (a model writing `shortcuts."1/x"`, quotes included).
/// Chords are always checked with [Chord.parse].
List<McpTool> skinTools(
  SkinTarget h, {
  String author = 'AI link',
  Iterable<String> Function()? keyboardFunctions,
}) => [
  McpTool(
    name: 'get_skin',
    description:
        'The skin of the calculator shown: its name, the list of changes '
        '(number, label, on/off, by whom), the layout of the current window, '
        'the label sizes in effect for each key style (defaults included: '
        'primarySize and primarySizeLong of the face height, gSize of the '
        'face height, fSize of the strip above the key, radius in pixels), '
        'and the skin file as it is now (or only the part at [path], e.g. '
        '"keyStyles.default" or "variants.@large-screen"). The file holds '
        'only what differs from the defaults. Colours are "#RRGGBB". '
        '"shortcuts" holds the computer-keyboard keys the user changed: '
        'function → chords such as "q", "\\\\", "alt+Enter", "Page Down".',
    readOnly: true,
    properties: {
      'path': {'type': 'string'},
    },
    handler: (a) {
      final d = h.skinDoc;
      final path = skinPath(a['path']);
      return {
        'name': d.name,
        'layoutShown': h.layoutShown,
        'changes': [
          for (var i = 0; i < d.changes.length; i++)
            {
              'n': i + 1,
              'label': d.changes[i].label,
              'path': d.changes[i].pathText,
              'on': d.changes[i].enabled,
              'by': d.changes[i].author,
            },
        ],
        'labelSizes': {
          for (final e in d.skin.keyStyles.entries)
            e.key: {
              'primarySize': e.value.primarySize,
              'primarySizeLong': e.value.primarySizeLong,
              'fSize': e.value.fSize,
              'gSize': e.value.gSize,
              'radius': e.value.radius,
            },
        },
        'canRedo': d.redoList.length,
        'value': d.valueAt(path),
      };
    },
  ),
  McpTool(
    name: 'change_skin',
    description:
        'Sets one value of the skin, as one change in its list marked as '
        'made by an AI (the user can switch it off or undo it). [path] is '
        'dotted ("keyStyles.default.gSize", "colors.body", "keys.36.primary", '
        '"variants.@phone-upright.padding"); [value] is any JSON value, '
        'null to remove; [label] says it in plain words ("g labels smaller"). '
        'Computer-keyboard keys: path "shortcuts.<function>" or "shortcuts" '
        'with {"1/x": ["k"]} (a function listed has exactly those chords, '
        '[] for none; the others keep the defaults). '
        'A change that would break the skin is refused, and so is moving, '
        'swapping, adding or removing keys or changing what a key does.',
    properties: {
      'path': {'type': 'string'},
      'value': <String, Object?>{},
      'label': {'type': 'string'},
    },
    required: ['path', 'label'],
    handler: (a) {
      final path = skinPath(a['path']);
      if (path.isEmpty) throw const McpToolError('path is empty');
      if ('${a['path']}'.split('.').any((p) => p.trim().isEmpty)) {
        throw McpToolError(
          'path "${a['path']}" has an empty part: write it as '
          '"keyStyles.default.gSize".',
        );
      }
      // A locked field named in the path: refused at once. A value is
      // judged by its effect below (a switch sent whole with a new colour
      // and the same state is fine).
      if (lockedSkinPath({'path': a['path']}) case final why?) {
        throw McpToolError(why);
      }
      final d = h.skinDoc;
      // The effect, whatever the route (a parent path, null, JSON text):
      // where the keys are and what they do must stay as they are.
      void set(Object? v) {
        final after = d.jsonWith(path, v);
        if (_changedFact(d.json, after) case final at?) {
          throw McpToolError(_lockedWhy(at));
        }
        if (_unknownField(d.json, after) case final why?) {
          throw McpToolError(why);
        }
        if (_badShortcut(d.json, after, keyboardFunctions?.call())
            case final why?) {
          throw McpToolError(why);
        }
        d.set(path, v, '${a['label']}', author: author);
      }

      try {
        try {
          set(a['value']);
        } on SkinEditException {
          // Small models often quote numbers ("0.18") or send a list or
          // map as JSON text: try the value they meant.
          final n = switch (a['value']) {
            final String v => num.tryParse(v.trim()) ?? _jsonOrNull(v),
            _ => null,
          };
          if (n == null) rethrow;
          set(n); // judged by its effect too
        }
      } on SkinEditException catch (e) {
        throw McpToolError('Refused: ${e.message}');
      }
      h.skinDocChanged();
      return {'changes': d.changes.length, 'value': d.valueAt(path)};
    },
  ),
  McpTool(
    name: 'redo_skin_change',
    description: 'Redoes the last undone change of the skin.',
    handler: (_) {
      final d = h.skinDoc;
      if (!d.canRedo) throw const McpToolError('No change to redo.');
      d.redo();
      h.skinDocChanged();
      return 'Redone: ${d.changes.last.label}';
    },
  ),
  McpTool(
    name: 'undo_skin_change',
    description: 'Undoes the last change of the skin (it can be redone).',
    handler: (_) {
      final d = h.skinDoc;
      if (!d.canUndo) throw const McpToolError('No change to undo.');
      final label = d.changes.last.label;
      d.undo();
      h.skinDocChanged();
      return 'Undone: $label';
    },
  ),
];

/// One app setting the AI may read and change (what a user changes in
/// MENU). [get] and [set] read and write the app's settings; [values] are
/// the values it takes.
class McpSetting {
  const McpSetting({
    required this.about,
    required this.values,
    required this.get,
    required this.set,
  });
  final String about;
  final List<Object> values;
  final Object Function() get;

  /// Applies and saves the value (the app's settings update).
  final void Function(Object value) set;
}

/// get_settings and change_setting over [settings], by name.
List<McpTool> settingsTools(Map<String, McpSetting> settings) => [
  McpTool(
    name: 'get_settings',
    description:
        'The app settings (as in MENU), each with its value, the values it '
        'takes and what it does. Colours, label sizes and the layout are '
        'in the skin (get_skin).',
    readOnly: true,
    handler: (_) => {
      for (final e in settings.entries)
        e.key: {
          'value': e.value.get(),
          'values': e.value.values,
          'about': e.value.about,
        },
    },
  ),
  McpTool(
    name: 'change_setting',
    description:
        'Changes one app setting (see get_settings for the names and '
        'values), as the user would in MENU.',
    properties: {
      'name': {'type': 'string', 'enum': settings.keys.toList()},
      'value': <String, Object?>{},
    },
    required: ['name', 'value'],
    handler: (a) {
      final s = settings['${a['name']}'];
      if (s == null) {
        throw McpToolError(
          'No setting "${a['name']}". The settings are: '
          '${[for (final e in settings.entries) '${e.key} (${e.value.values.join(' or ')})'].join('; ')}. '
          'Try again with one of these names.',
        );
      }
      final v = settingValue(s.values, a['value']);
      if (v == null) {
        throw McpToolError(
          '"${a['name']}" takes one of ${s.values.join(', ')}.',
        );
      }
      s.set(v);
      return {a['name']: s.get()};
    },
  ),
];

/// [v] as one of [values], forgiving the usual slips of small models
/// ("true" for true, "34" for 34, any case).
Object? settingValue(List<Object> values, Object? v) {
  for (final x in values) {
    if (x == v || '$x'.toLowerCase() == '$v'.trim().toLowerCase()) return x;
  }
  return null;
}

/// Parts of the skin no AI may change, through the AI link or the
/// assistant: an AI fine-tunes the look — colours,
/// sizes, spacing, labels — but where the keys are and what they do stay.
const _lockedFields = {
  'grid', // the key positions
  'action', // what a key does
  'modelKeys',
  'children', 'type', 'keyboard', 'splitAtHinge', 'when', // the layouts
  'platforms', 'models', 'id', // where a layout or a skin is used
  // A slide switch: what it drives and where; its colours stay free.
  'state', 'positions', 'switch',
  // (and a switch node's `switches` list; the skin's `switches` map holds
  // the switches, whose looks may change)
};

/// The refusal, naming the locked field the change would touch.
String _lockedWhy(String field) =>
    'Refused: this would change $field, which is not allowed here. Where '
    'keys sit, what they do, what a switch drives and where a layout is '
    'used are locked; only colours, sizes, spacing and labels may change.';

/// The first locked field (dotted) that differs between two skin files,
/// or null.
String? _changedFact(Object? before, Object? after) {
  final a = lockedFacts(before).split('\n').toSet();
  final b = lockedFacts(after).split('\n').toSet();
  final diff = [...a.difference(b), ...b.difference(a)]..sort();
  if (diff.isEmpty) return null;
  final at = diff.first.split('=').first;
  return at.substring(1).replaceAll('/', '.');
}

/// A locked field's name, whatever its case or spaces (" Action").
bool _locked(Object? k) {
  final t = '$k'.trim().toLowerCase();
  return _lockedFields.any((f) => f.toLowerCase() == t);
}

/// Why [args] of a change_skin call touch a locked part, or null. A quick
/// first check; change_skin also compares [lockedFacts] before and after.
String? lockedSkinPath(Map<String, Object?> args) {
  final path = '${args['path']}'.split('.');
  if (path.where(_locked).firstOrNull case final f?)
    return _lockedWhy(f.trim());
  bool holds(Object? v) => switch (v) {
    final Map<Object?, Object?> m =>
      m.keys.any(_locked) ||
          m.entries.any((e) => e.key == 'switches' && e.value is List) ||
          m.values.any(holds),
    final List<Object?> l => l.any(holds),
    _ => false,
  };
  return holds(args['value'])
      ? _lockedWhy('a locked field in the value')
      : null;
}

/// Every locked field of a skin file with where it is, as one text: two
/// skins whose keys sit and act the same give the same text.
String lockedFacts(Object? json) {
  final out = <String>[];
  void walk(Object? v, String at) {
    switch (v) {
      case final Map<Object?, Object?> m:
        for (final e in m.entries) {
          final p = '$at/${e.key}';
          if (_locked(e.key) || (e.key == 'switches' && e.value is List)) {
            out.add('$p=${jsonEncode(e.value)}');
          } else {
            walk(e.value, p);
          }
        }
      case final List<Object?> l:
        // Items found by id: their order is a fact too (the first variant
        // that fits the screen is the layout shown).
        final ids = [
          for (final x in l)
            if (x is Map && x['id'] != null) '${x['id']}',
        ];
        if (ids.isNotEmpty) out.add('$at/order=${jsonEncode(ids)}');
        for (var i = 0; i < l.length; i++) {
          final x = l[i];
          walk(x, '$at/${x is Map && x['id'] != null ? '@${x['id']}' : i}');
        }
    }
  }

  walk(json, '');
  out.sort();
  return out.join('\n');
}

/// Why [after] (a whole skin file) is refused for a top-level field the
/// skin format does not have, set or changed since [before], or null.
/// Classic's bench, 2026-11-27: "theme" was taken, and nothing read it.
String? _unknownField(Object? before, Object? after) {
  if (after is! Map || before is! Map) return null;
  for (final e in after.entries) {
    if (skinFileFields.contains(e.key)) continue;
    if (jsonEncode(before[e.key]) == jsonEncode(e.value)) continue;
    final hint = switch ('${e.key}'.trim().toLowerCase()) {
      'theme' || 'dark' || 'light' || 'mode' || 'display' =>
        ' The app\'s theme and display are settings: use change_setting '
            '(get_settings lists them).',
      _ => '',
    };
    return 'The skin has no field "${e.key}".$hint The skin\'s fields are: '
        '${skinFileFields.join(', ')}.';
  }
  return null;
}

/// Why the keyboard keys in [after] (a whole skin file) are refused where
/// they differ from [before], or null: a function that is not in
/// [functions] (when given), or a chord that is not one.
String? _badShortcut(
  Object? before,
  Object? after,
  Iterable<String>? functions,
) {
  Map<Object?, Object?> of(Object? j) => switch (j) {
    {'shortcuts': final Map<Object?, Object?> m} => m,
    _ => const {},
  };
  final was = of(before), now = of(after);
  final known = functions?.toSet();
  for (final e in now.entries) {
    if (jsonEncode(was[e.key]) == jsonEncode(e.value)) continue;
    final fn = '${e.key}';
    if (known != null &&
        !known.contains(fn) &&
        !known.contains(canonicalFunction(fn) ?? fn.trim())) {
      final some = (known.toList()..sort()).take(40).join(', ');
      return 'There is no function "$fn" on this calculator\'s keyboard. '
          'Write the function as on the key, without quotes: '
          'path "shortcuts.1/x". Functions: $some'
          '${known.length > 40 ? ', …' : ''}.';
    }
    final chords = e.value;
    if (chords is! List) {
      return 'The keys of "$fn" must be a list of chords, e.g. ["k"], '
          '["ctrl+k"], or [] for none.';
    }
    for (final c in chords) {
      if (c is! String || Chord.parse(c) == null) {
        return '"$c" is not a key: write a character ("k") or a chord '
            '("ctrl+k", "alt+Enter", "Page Down").';
      }
      if (menuBarUse(Chord.parse(c)!, Platform.operatingSystem)
          case final use?) {
        return '"$c" is the menu bar\'s $use: it cannot press a '
            'calculator key. Choose another chord.';
      }
    }
  }
  return null;
}

/// A dotted path; list indexes and `@id` items as the skin document reads
/// them.
List<Object> skinPath(Object? p) => p == null || '$p'.trim().isEmpty
    ? const []
    : [
        for (final s in '$p'.split('.'))
          if (s.trim().isNotEmpty) int.tryParse(s.trim()) ?? s.trim(),
      ];

/// [v] decoded when it is a JSON list or map, else null.
Object? _jsonOrNull(String v) {
  final t = v.trim();
  if (!t.startsWith('[') && !t.startsWith('{')) return null;
  try {
    return jsonDecode(t);
  } on FormatException {
    return null;
  }
}

/// A tool's `timeout` argument in whole seconds (1–600), or [fallback].
int toolSeconds(Object? v, int fallback) =>
    v is num && v > 0 ? v.ceil().clamp(1, 600) : fallback;

/// Waits while [busy] (a program runs); false after [seconds].
Future<bool> settleWhile(bool Function() busy, int seconds) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (busy()) {
    if (DateTime.now().isAfter(end)) return false;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  return true;
}
