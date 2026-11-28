/// The family contract (README, "The family contract") as a check an app's
/// tests run: `expect(await familyContractProblems(server, name: …), isEmpty)`
/// once per model. Pure Dart, no test framework: it returns the problems in
/// plain words. It talks to the server as a client would ([McpServer.handle],
/// no port opened).
library;

import 'dart:convert';

import 'mcp_server.dart';

/// The core tools, with the arguments each must require and accept.
const familyCoreTools =
    <String, ({List<String> required, List<String> props, bool readOnly})>{
      'get_state': (required: [], props: [], readOnly: true),
      'select_calculator': (
        required: ['calculator'],
        props: ['calculator'],
        readOnly: false,
      ),
      'press_keys': (
        required: ['keys'],
        props: ['keys', 'timeout'],
        readOnly: false,
      ),
      'get_program': (required: [], props: [], readOnly: true),
      'load_program': (
        required: ['listing'],
        props: ['listing'],
        readOnly: false,
      ),
      'debug': (
        required: ['action'],
        props: ['action', 'line', 'on', 'timeout'],
        readOnly: false,
      ),
      'get_registers': (required: [], props: [], readOnly: true),
      'get_skin': (required: [], props: ['path'], readOnly: true),
      'change_skin': (
        required: ['path', 'label'],
        props: ['path', 'value', 'label'],
        readOnly: false,
      ),
      'undo_skin_change': (required: [], props: [], readOnly: false),
      'redo_skin_change': (required: [], props: [], readOnly: false),
      'get_settings': (required: [], props: [], readOnly: true),
      'change_setting': (
        required: ['name', 'value'],
        props: ['name', 'value'],
        readOnly: false,
      ),
    };

/// The debug actions every app takes.
const familyDebugActions = [
  'step',
  'back',
  'goto',
  'run',
  'stop',
  'breakpoint',
  'clear_breakpoints',
];

/// Fields each read tool's result must have.
const _fields = {
  'get_state': [
    'calculator',
    'display',
    'mode',
    'stack',
    'format',
    'annunciators',
    'programLines',
    'line',
  ],
  'get_program': ['lines', 'current', 'breakpoints', 'listing'],
  'get_registers': ['registers', 'flagsSet'],
  'get_skin': ['name', 'layoutShown', 'changes', 'canRedo'],
};

/// Calls that every app must refuse, without changing anything.
const _refused = <(String, Map<String, Object?>)>[
  ('select_calculator', {'calculator': 'no-such-calculator'}),
  (
    'press_keys',
    {
      'keys': ['1', '2', 'NO SUCH KEY 9 9'],
    },
  ),
  ('load_program', {'listing': 'NO SUCH STEP 9 9 9'}),
  ('debug', {'action': 'no_such_action'}),
  ('debug', {'action': 'goto', 'line': 99999}),
  (
    'change_skin',
    {'path': 'keyboards.portrait.grid', 'value': [], 'label': 'x'},
  ),
  (
    'change_skin',
    {
      'path': 'keys.42',
      'value': '{"style": "f", "action": "clx"}',
      'label': 'x',
    },
  ),
  (
    'change_skin',
    {'path': 'keyboards', 'value': '{"portrait": {"grid": []}}', 'label': 'x'},
  ),
  ('change_skin', {'path': ' keys.1.Action', 'value': 'x', 'label': 'x'}),
  ('change_skin', {'path': 'Keys.1.ACTION', 'value': 'x', 'label': 'x'}),
  // Keyboard keys for a function the keyboard does not have (a model's
  // quotes kept in the name), or a chord that is not one.
  (
    'change_skin',
    {
      'path': 'shortcuts."1/x"',
      'value': ['k'],
      'label': 'x',
    },
  ),
  (
    'change_skin',
    {
      'path': 'shortcuts',
      'value': {
        'NO SUCH FUNCTION': ['k'],
      },
      'label': 'x',
    },
  ),
  // A field the skin format does not have: taken, and read by nothing.
  ('change_skin', {'path': 'theme', 'value': 'dark', 'label': 'x'}),
  ('change_setting', {'name': 'no_such_setting', 'value': true}),
];

/// What [server] does against the family contract, as plain sentences;
/// empty when it conforms. [name] is the app's server name
/// (`voyager-rpn`…); [models] the ids select_calculator must offer, when
/// given. The refused calls are checked by reading the state, program,
/// registers, skin changes and settings before and after.
/// [keyboardFunction] is a function the calculator's computer keyboard has,
/// for the shortcut checks (a model with no 1/x key names another).
Future<List<String>> familyContractProblems(
  McpServer server, {
  required String name,
  List<String>? models,
  String keyboardFunction = '1/x',
}) async {
  final problems = <String>[];
  var id = 0;
  Future<Map<String, Object?>> rpc(String method, [Object? params]) async {
    final r = await server.handle({
      'jsonrpc': '2.0',
      'id': ++id,
      'method': method,
      'params': ?params,
    });
    return Map<String, Object?>.from(r!);
  }

  final init =
      (await rpc('initialize', {'protocolVersion': '2025-06-18'}))['result']
          as Map?;
  final info = init?['serverInfo'] as Map?;
  if (info?['name'] != name) {
    problems.add('serverInfo name is "${info?['name']}", not "$name"');
  }

  final listed = <String, Map<String, Object?>>{
    for (final t
        in ((await rpc('tools/list'))['result']! as Map)['tools']! as List)
      (t as Map)['name'] as String: Map<String, Object?>.from(t),
  };
  for (final e in familyCoreTools.entries) {
    final t = listed[e.key];
    if (t == null) {
      problems.add('core tool ${e.key} is missing');
      continue;
    }
    final schema = t['inputSchema'] as Map? ?? const {};
    final props = (schema['properties'] as Map?)?.keys.toSet() ?? const {};
    final req = (schema['required'] as List?)?.toSet() ?? const {};
    for (final p in e.value.props) {
      if (!props.contains(p)) problems.add('${e.key} has no argument "$p"');
    }
    for (final r in e.value.required) {
      if (!req.contains(r)) problems.add('${e.key} does not require "$r"');
    }
    for (final r in req) {
      if (!e.value.required.contains(r)) {
        problems.add(
          '${e.key} requires "$r", which the contract leaves optional',
        );
      }
    }
    final ro = (t['annotations'] as Map?)?['readOnlyHint'] == true;
    if (ro != e.value.readOnly) {
      problems.add(
        '${e.key} readOnlyHint is $ro, the contract says ${e.value.readOnly}',
      );
    }
  }
  if (listed['debug'] case final d?) {
    final action =
        ((d['inputSchema'] as Map)['properties'] as Map?)?['action'] as Map?;
    final actions = (action?['enum'] as List?)?.toSet() ?? const {};
    for (final a in familyDebugActions) {
      if (!actions.contains(a)) problems.add('debug has no action "$a"');
    }
  }
  if ((models, listed['select_calculator']) case (final models?, final s?)) {
    final calc =
        ((s['inputSchema'] as Map)['properties'] as Map?)?['calculator']
            as Map?;
    final offered = (calc?['enum'] as List?) ?? const [];
    if (offered.toSet().length != models.length ||
        !offered.toSet().containsAll(models)) {
      problems.add('select_calculator offers $offered, not $models');
    }
  }
  if (problems.isNotEmpty) return problems;

  Future<(bool, String)> call(String tool, Map<String, Object?> args) async {
    final r =
        (await rpc('tools/call', {'name': tool, 'arguments': args}))['result']
            as Map?;
    if (r == null) return (true, 'no result');
    final text = ((r['content'] as List).first as Map)['text'] as String;
    return (r['isError'] == true, text);
  }

  Future<String> snapshot() async {
    final parts = <String, Object?>{};
    for (final t in [
      'get_state',
      'get_program',
      'get_registers',
      'get_skin',
      'get_settings',
    ]) {
      final (err, text) = await call(t, {});
      if (err) {
        problems.add('$t failed: $text');
        continue;
      }
      final v = jsonDecode(text);
      if (_fields[t] case final want?) {
        for (final f in want) {
          if (v is! Map || !v.containsKey(f)) problems.add('$t has no "$f"');
        }
      }
      parts[t] = v;
    }
    if (parts['get_state'] case {'stack': final Map s}) {
      for (final r in ['X', 'Y', 'Z', 'T', 'LASTX']) {
        if (!s.containsKey(r)) problems.add('get_state stack has no "$r"');
      }
    }
    return jsonEncode(parts);
  }

  final before = await snapshot();
  // A key whose action the skin sets: no route may drop or change it (a
  // parent path, null, a map without it, JSON text).
  final refused = [..._refused];
  final (_, skinText) = await call('get_skin', {});
  final keys = (jsonDecode(skinText) as Map)['value'] is Map
      ? ((jsonDecode(skinText) as Map)['value'] as Map)['keys']
      : null;
  if (keys is Map) {
    final k = keys.entries
        .where((e) => e.value is Map && (e.value as Map).containsKey('action'))
        .firstOrNull;
    if (k != null) {
      Map<String, Object?> at(String path, Object? v) => {
        'path': path,
        'value': v,
        'label': 'x',
      };
      refused.addAll([
        for (final a in [
          at('keys', <String, Object?>{}),
          at('keys', null),
          at('keys', {
            '1': {'style': 'f'},
          }),
          at('keys.${k.key}', {'primary': 'X'}),
          at('keys.${k.key}', null),
          at('keys.${k.key}', '{"style": "f"}'),
        ])
          ('change_skin', a),
      ]);
    }
  }
  // A slide switch: what it drives may not change (its colours may).
  final switches = (jsonDecode(skinText) as Map)['value'] is Map
      ? ((jsonDecode(skinText) as Map)['value'] as Map)['switches']
      : null;
  if (switches is Map && switches.isNotEmpty) {
    final id = switches.keys.first;
    final sw = Map<String, Object?>.from(switches[id] as Map);
    Map<String, Object?> at(String path, Object? v) => {
      'path': path,
      'value': v,
      'label': 'x',
    };
    refused.addAll([
      for (final a in [
        at('switches.$id.state', 'other'),
        at('switches.$id.positions', ['A', 'B']),
        at('switches.$id.models', ['zzz']),
        at('switches.$id', jsonEncode({...sw, 'state': 'other'})),
        at('switches', null),
      ])
        ('change_skin', a),
    ]);
  }
  // The variants' order picks the layout: reversed, it must be refused.
  if ((jsonDecode(skinText) as Map)['value'] case {'variants': final List v}
      when v.length > 1) {
    final r = v.reversed.toList();
    refused.addAll([
      ('change_skin', {'path': 'variants', 'value': r, 'label': 'x'}),
      (
        'change_skin',
        {'path': 'variants', 'value': jsonEncode(r), 'label': 'x'},
      ),
    ]);
  }
  refused.add((
    'change_skin',
    {'path': 'colors..body', 'value': '#000000', 'label': 'x'},
  ));
  refused.addAll([
    (
      'change_skin',
      {
        'path': 'variants.0.platforms',
        'value': ['zzz'],
        'label': 'x',
      },
    ),
    (
      'change_skin',
      {
        'path': 'variants.0.models',
        'value': ['zzz'],
        'label': 'x',
      },
    ),
  ]);
  // A shortcut with no key is no shortcut: refused.
  refused.add((
    'change_skin',
    {
      'path': 'shortcuts',
      'value': {
        keyboardFunction: [''],
      },
      'label': 'x',
    },
  ));
  // The menu bar's chords (Undo…) cannot press a key: refused.
  refused.add((
    'change_skin',
    {
      'path': 'shortcuts',
      'value': {
        keyboardFunction: ['ctrl+z'],
      },
      'label': 'x',
    },
  ));
  for (final (tool, args) in refused) {
    final (err, text) = await call(tool, args);
    if (!err) {
      problems.add('$tool ${jsonEncode(args)} was not refused');
    } else if (text.trim().isEmpty || text.startsWith('Failed:')) {
      problems.add(
        '$tool ${jsonEncode(args)} crashed instead of a plain refusal: $text',
      );
    }
    if (await snapshot() != before) {
      problems.add(
        '$tool ${jsonEncode(args)} was refused but changed something',
      );
      return problems;
    }
  }
  // Looks stay free: a bracket's word, a label span, even labels and the
  // label rule are
  // not locked (each change is undone after).
  final skinValue = (jsonDecode(skinText) as Map)['value'];
  final looks = <Map<String, Object?>>[];
  if (skinValue case {'keyboards': final Map kbs}) {
    for (final e in kbs.entries) {
      if (e.value case {'brackets': final List b} when b.isNotEmpty) {
        looks.add({
          'path': 'keyboards.${e.key}.brackets.0.text',
          'value': 'CLR',
          'label': 'x',
        });
        break;
      }
    }
  }
  if (skinValue case {'keyboards': final Map kbs} when kbs.isNotEmpty) {
    final kb = kbs.entries.first;
    looks.add({
      'path': 'keyboards.${kb.key}.evenLabels',
      'value': !(kb.value is Map && (kb.value as Map)['evenLabels'] == true),
      'label': 'x',
    });
    looks.add({
      'path': 'keyboards.${kb.key}.labelRule',
      'value': kb.value is Map && (kb.value as Map)['labelRule'] == 2 ? 1 : 2,
      'label': 'x',
    });
  }
  if (keys is Map && keys.isNotEmpty) {
    looks.add({
      'path': 'keys.${keys.keys.first}.labelSpan',
      'value': 1.5,
      'label': 'x',
    });
  }
  // The computer-keyboard shortcuts are looks too, and read back as set.
  final keys1x = {
    keyboardFunction: ['k', 'alt+Enter'],
  };
  looks.add({'path': 'shortcuts', 'value': keys1x, 'label': 'x'});
  for (final args in looks) {
    final (err, text) = await call('change_skin', args);
    if (err) {
      problems.add('change_skin ${jsonEncode(args)} was refused: $text');
      continue;
    }
    if (args['path'] == 'shortcuts') {
      final (_, got) = await call('get_skin', {'path': 'shortcuts'});
      if (jsonEncode((jsonDecode(got) as Map)['value']) != jsonEncode(keys1x)) {
        problems.add('get_skin "shortcuts" did not read back $keys1x: $got');
      }
    }
    await call('undo_skin_change', {});
    // After an undo a redo is possible; the rest must be as before.
    String noRedo(String t) {
      final m = jsonDecode(t) as Map;
      if (m['get_skin'] case final Map g) g.remove('canRedo');
      return jsonEncode(m);
    }

    if (noRedo(await snapshot()) != noRedo(before)) {
      problems.add(
        'change_skin ${jsonEncode(args)} then undo_skin_change did not '
        'restore the skin',
      );
      return problems;
    }
  }
  return problems;
}
