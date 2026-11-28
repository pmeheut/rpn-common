/// The on-device assistant: a small language model (on the phone or the
/// computer) that changes an app for its user through the app's own tools
/// (those of its AI link), called directly, with no server, through a plain
/// JSON protocol any chat model can follow: each turn the model answers with
/// one JSON object, a tool call or a reply. Shared by the
/// calculator apps.
library;

import 'dart:async';
import 'dart:convert';

import 'package:mcp_server/mcp_server.dart';
import 'package:skin/skin.dart';

/// What the app runs on, as the model is told it: what applies there
/// differs (keyboard keys on a computer; orientation and full screen on a
/// phone or a tablet).
enum DeviceKind { phone, tablet, computer }

class AssistantDevice {
  const AssistantDevice(this.kind, this.os);

  final DeviceKind kind;

  /// The system's name: "iOS", "Android", "macOS", "Windows", "Linux".
  final String os;

  bool get computer => kind == DeviceKind.computer;

  /// The line in the system prompt.
  String get line => switch (kind) {
    DeviceKind.computer =>
      'The app runs on a computer ($os), in a window, used with a mouse and '
          'a keyboard.',
    DeviceKind.tablet => 'The app runs on a tablet ($os), used by touch.',
    DeviceKind.phone => 'The app runs on a phone ($os), used by touch.',
  };

  @override
  String toString() => '${kind.name} ($os)';
}

/// The skin's computer-keyboard keys (skin `shortcuts`): only the desktop
/// versions have them.
const keyboardKeysRefusal =
    'Keyboard keys exist only in the desktop version (macOS, Windows, '
    'Linux); on this device the keys are tapped.';

/// One message of the conversation with the model.
typedef ChatMessage = ({String role, String text});

/// A chat model: on-device (LiteRT-LM, Apple's) or a local server.
abstract interface class ChatModel {
  /// Short name shown to the user ("Gemma 4 E4B", "Apple").
  String get name;

  /// The model's next message after [messages] (role system/user/assistant).
  Future<String> reply(List<ChatMessage> messages);
}

/// What one request did.
class AssistantTurn {
  AssistantTurn(
    this.reply,
    this.calls,
    this.changes, {
    this.skinChangesAdded = 0,
    this.settingsBefore = const {},
    this.time = Duration.zero,
  });

  /// Skin changes this turn added (undone by as many undo_skin_change).
  final int skinChangesAdded;

  /// The settings this turn moved, with their values before.
  final Map<String, Object?> settingsBefore;

  /// How long the request took.
  final Duration time;

  /// The model's last words.
  final String reply;

  /// The tools called, with their arguments and outcome.
  final List<({String tool, Map<String, Object?> args, String? error})> calls;

  /// What really changed, in plain words: new skin changes by the AI and
  /// settings whose value moved.
  final List<String> changes;
}

/// The assistant: runs a user's request through [model] and the app's
/// [tools]. The tools follow the AI link's names: get_skin, change_skin,
/// undo_skin_change, redo_skin_change, get_settings, change_setting (any
/// may be missing). What changed is read from [skinDoc]'s change list and
/// from get_settings, not from the model's words.
class Assistant {
  Assistant(
    this.model, {
    required Iterable<McpTool> tools,
    required this.role,
    this.skinDoc,
    this.glossary = '',
    this.device,
    Set<String> hiddenSettings = const {},
    this.shortDescriptions = defaultShortDescriptions,
    this.maxSteps = 8,
    this.maxResult = 1500,
  }) : tools = {
         for (final t in tools) t.name: _onDevice(t, device, hiddenSettings),
       };

  /// [t] as it stands on [device]: [hidden] settings (those that do nothing
  /// there) left out of get_settings and refused by change_setting, and the
  /// skin's keyboard keys refused off a computer.
  static McpTool _onDevice(
    McpTool t,
    AssistantDevice? device,
    Set<String> hidden,
  ) {
    FutureOr<Object?> Function(Map<String, Object?>)? handler;
    switch (t.name) {
      case 'get_settings' when hidden.isNotEmpty:
        // Synchronous when the tool is: the turn reads the settings so.
        Object? keep(Object? r) => r is Map
            ? {
                for (final e in r.entries)
                  if (!hidden.contains(e.key)) e.key: e.value,
              }
            : r;
        handler = (a) {
          final r = t.handler(a);
          return r is Future ? r.then(keep) : keep(r);
        };
      case 'change_setting' when hidden.isNotEmpty:
        handler = (a) {
          if (hidden.contains('${a['name']}')) {
            throw McpToolError(
              'There is no setting "${a['name']}" on this device'
              '${device == null ? '' : ' (a ${device.kind.name})'}.',
            );
          }
          return t.handler(a);
        };
      case 'change_skin' when device != null && !device.computer:
        // By its path, or inside a value set higher up (change_skin refuses
        // the root path itself, but a value is not trusted for that).
        handler = (a) {
          final first = '${a['path']}'.split('.').first.trim();
          final v = a['value'];
          if (first == 'shortcuts' ||
              first.isEmpty ||
              (v is Map && v.containsKey('shortcuts'))) {
            throw McpToolError(keyboardKeysRefusal);
          }
          return t.handler(a);
        };
    }
    if (handler == null) return t;
    return McpTool(
      name: t.name,
      description: t.description,
      handler: handler,
      properties: t.properties,
      required: t.required,
      readOnly: t.readOnly,
    );
  }

  /// What the app runs on; said in the system prompt when given.
  final AssistantDevice? device;

  final ChatModel model;
  final Map<String, McpTool> tools;
  final int maxSteps;

  /// The first line of the system prompt: what the assistant does, in which
  /// app ("You edit the look and the settings of …, for its user.").
  final String role;

  /// How the app's skin and settings are organised, for the model.
  final String glossary;

  /// The tools' descriptions given to the model (else their AI-link ones).
  final Map<String, String> shortDescriptions;

  /// The skin being edited, if the app has one.
  final SkinDocument Function()? skinDoc;

  /// Longest tool result passed on, in characters (Apple's model has a
  /// 4096-token context for everything).
  final int maxResult;

  /// Called with each raw message of the model (for the bench log).
  void Function(String)? onModelMessage;

  /// The conversation so far (without the system message), so "undo that"
  /// knows what "that" is.
  final List<ChatMessage> history = [];

  String get systemPrompt {
    final list = [
      for (final t in tools.values)
        '- ${t.name}(${t.properties.keys.join(', ')}): '
            '${shortDescriptions[t.name] ?? t.description}',
    ].join('\n');
    return '''
$role${device == null ? '' : ' ${device!.line}'} You act through tools.
Answer each turn with ONE JSON object and nothing else:
{"tool": "<name>", "args": {...}} to use a tool (you then get its result), or
{"reply": "<one or two short sentences for the user>"} when you are done.
After a tool's result, reply at once unless something else is still to do. Never undo or redo unless the user asks.
Use numbers for numbers. Read a value with get_skin (with a path) before changing it relative to its current value.

Tools:
$list

$glossary''';
  }

  /// Runs one user request to its end.
  Future<AssistantTurn> ask(String request) async {
    final sw = Stopwatch()..start();
    final before = _snapshot();
    history.add((role: 'user', text: request));
    final calls = <({String tool, Map<String, Object?> args, String? error})>[];
    final undone = <String>[]; // "Undone: …" / "Redone: …"
    var reply = '';
    final seenCalls = <String>{};
    final asksUndo = RegExp(
      r'undo|redo|revert|back|previous|annul|cancel',
      caseSensitive: false,
    ).hasMatch(request);
    for (var step = 0; step < maxSteps; step++) {
      final out = await model.reply([
        (role: 'system', text: systemPrompt),
        ...history,
      ]);
      onModelMessage?.call(out);
      history.add((role: 'assistant', text: out.trim()));
      final msg = parseModelMessage(out);
      if (msg == null) {
        // Plain words instead of JSON: take them as the reply.
        reply = out.trim();
        break;
      }
      if (msg['reply'] case final Object r) {
        reply = '$r';
        break;
      }
      var name = '${msg['tool']}';
      var args = switch (msg['args']) {
        final Map<String, Object?> m => m,
        _ => <String, Object?>{},
      };
      // Small models send a skin path to change_setting: take it as meant.
      if (name == 'change_setting' && '${args['name']}'.contains('.')) {
        name = 'change_skin';
        args = {
          'path': args['name'],
          'value': args['value'],
          'label': args['label'] ?? args['name'],
        };
      }
      // The same call twice in a row of steps: the model is looping.
      if (!seenCalls.add('$name ${jsonEncode(args)}') &&
          !name.startsWith('get_')) {
        reply = 'Done.';
        break;
      }
      final tool = tools[name];
      String result;
      String? error;
      if (tool == null) {
        error = 'No tool "$name". Tools: ${tools.keys.join(', ')}.';
        result = error;
      } else if (name.endsWith('_skin_change') && !asksUndo) {
        error = 'The user did not ask to undo or redo anything.';
        result = 'Error: $error';
      } else {
        try {
          final r = await tool.handler(args);
          result = r is String ? r : jsonEncode(r);
        } on McpToolError catch (e) {
          error = e.message;
          result = 'Error: ${e.message}';
        } on Object catch (e) {
          error = '$e';
          result = 'Error: $e';
        }
      }
      calls.add((tool: name, args: args, error: error));
      if (error == null && name.endsWith('_skin_change')) undone.add(result);
      if (result.length > maxResult) {
        result = '${result.substring(0, maxResult)}…';
      }
      history.add((role: 'user', text: 'Result of $name: $result'));
      if (step == maxSteps - 1) reply = 'I stopped: too many steps.';
    }
    if (reply.isNotEmpty && history.last.role != 'assistant') {
      history.add((role: 'assistant', text: jsonEncode({'reply': reply})));
    }
    final now = _settings();
    return AssistantTurn(
      reply,
      calls,
      [...undone, ..._changesSince(before)],
      skinChangesAdded: undone.isEmpty
          ? (_skinChanges - before.skinChanges).clamp(0, 999)
          : 0,
      settingsBefore: {
        for (final e in before.settings.entries)
          if (now[e.key] != e.value) e.key: e.value,
      },
      time: sw.elapsed,
    );
  }

  /// Takes back what [t] did: its skin changes and its settings.
  Future<void> undo(AssistantTurn t) async {
    for (var i = 0; i < t.skinChangesAdded; i++) {
      await tools['undo_skin_change']?.handler(const {});
    }
    for (final e in t.settingsBefore.entries) {
      await tools['change_setting']?.handler({'name': e.key, 'value': e.value});
    }
    history.add((role: 'user', text: '(The user undid that.)'));
    history.add((role: 'assistant', text: '{"reply": "Undone."}'));
  }

  ({int skinChanges, Map<String, Object?> settings}) _snapshot() =>
      (skinChanges: _skinChanges, settings: _settings());

  int get _skinChanges => skinDoc?.call().changes.length ?? 0;

  Map<String, Object?> _settings() {
    final t = tools['get_settings'];
    final r = t == null ? null : t.handler(const {});
    if (r is! Map) return const {};
    return {
      for (final e in r.entries)
        '${e.key}': (e.value is Map ? (e.value as Map)['value'] : e.value),
    };
  }

  List<String> _changesSince(
    ({int skinChanges, Map<String, Object?> settings}) before,
  ) {
    final d = skinDoc?.call();
    final now = _settings();
    return [
      if (d != null)
        for (var i = before.skinChanges; i < d.changes.length; i++)
          if (d.changes[i].author != 'user') d.changes[i].label,
      for (final e in now.entries)
        if (before.settings[e.key] != e.value) '${e.key}: ${e.value}',
    ];
  }
}

/// The JSON object in a model's message, forgiving code fences and words
/// around it; null when there is none.
Map<String, Object?>? parseModelMessage(String text) {
  final start = text.indexOf('{');
  if (start < 0) return null;
  // The first balanced {...}, strings respected.
  var depth = 0;
  var inString = false;
  for (var i = start; i < text.length; i++) {
    final c = text[i];
    if (inString) {
      if (c == r'\') {
        i++;
      } else if (c == '"') {
        inString = false;
      }
      continue;
    }
    if (c == '"') {
      inString = true;
    } else if (c == '{') {
      depth++;
    } else if (c == '}' && --depth == 0) {
      try {
        final v = jsonDecode(text.substring(start, i + 1));
        if (v is Map<String, Object?> &&
            (v.containsKey('tool') || v.containsKey('reply'))) {
          return v;
        }
      } on FormatException {
        return null;
      }
      return null;
    }
  }
  return null;
}

/// The assistant's own descriptions of its tools: shorter than the AI
/// link's, which are written for large models on the desktop.
const defaultShortDescriptions = {
  'get_skin':
      'the skin, or only the part at path (e.g. "colors" or '
      '"keyStyles.default"); always give a path',
  'change_skin': 'sets the value at path; label says it in a few words',
  'undo_skin_change': 'undoes the last skin change',
  'redo_skin_change': 'redoes the last undone skin change',
  'get_settings': 'the settings with their values',
  'change_setting': 'sets the setting name to value',
};
