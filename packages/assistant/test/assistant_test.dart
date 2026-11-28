import 'package:assistant/assistant.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mcp_server/mcp_server.dart';

class _Script implements ChatModel {
  _Script(this.script);
  final List<String> script;
  final sent = <List<ChatMessage>>[];
  @override
  String get name => 'script';
  @override
  Future<String> reply(List<ChatMessage> messages) async {
    sent.add(List.of(messages));
    return script.removeAt(0);
  }
}

void main() {
  test('the JSON in a message is found, fences and words around it', () {
    expect(parseModelMessage('```json\n{"reply": "ok"}\n```'), {'reply': 'ok'});
    expect(parseModelMessage('no json here'), isNull);
  });

  test('a tool call, its result, a reply; settings changes are read back', () async {
    var display = 'dots';
    final tools = [
      McpTool(
        name: 'get_settings',
        description: 'the settings',
        readOnly: true,
        handler: (_) => {'display': display},
      ),
      McpTool(
        name: 'change_setting',
        description: 'sets a setting',
        properties: {'name': {}, 'value': {}},
        handler: (a) {
          if (a['value'] == 'bad') throw const McpToolError('no such value');
          display = '${a['value']}';
          return {'display': display};
        },
      ),
    ];
    final m = _Script([
      '{"tool": "change_setting", "args": {"name": "display", "value": "bad"}}',
      '{"tool": "change_setting", "args": {"name": "display", "value": "text"}}',
      'Sure. {"reply": "Done."}',
    ]);
    final a = Assistant(m, tools: tools, role: 'You set up TestApp.');
    expect(
      a.systemPrompt,
      startsWith('You set up TestApp. You act through tools.'),
    );
    final t = await a.ask('readable display please');
    expect(t.reply, 'Done.');
    expect(t.calls.first.error, 'no such value');
    expect(m.sent[1].last.text, contains('Error: no such value'));
    expect(t.changes, ['display: text']);
    await a.undo(t);
    expect(display, 'dots');
  });

  group('the device', () {
    var settings = <String, Object?>{'display': 'lcd', 'orientation': 'auto'};
    final changes = <String>[];
    List<McpTool> tools() => [
      McpTool(
        name: 'get_settings',
        description: 'the settings',
        readOnly: true,
        handler: (_) => {...settings},
      ),
      McpTool(
        name: 'change_setting',
        description: 'sets a setting',
        handler: (a) {
          settings = {...settings, '${a['name']}': a['value']};
          return 'ok';
        },
      ),
      McpTool(
        name: 'change_skin',
        description: 'sets a skin value',
        handler: (a) {
          changes.add('${a['path']}');
          return 'ok';
        },
      ),
    ];

    test('the system prompt says what it runs on', () {
      final a = Assistant(
        _Script([]),
        tools: tools(),
        role: 'You edit X.',
        device: const AssistantDevice(DeviceKind.phone, 'iOS'),
      );
      expect(
        a.systemPrompt,
        startsWith('You edit X. The app runs on a phone (iOS)'),
      );
    });

    test(
      'a setting hidden on this device is not offered nor changed',
      () async {
        final a = Assistant(
          _Script([
            '{"tool": "change_setting", "args": {"name": "orientation", "value": "portrait"}}',
            '{"reply": "There is no orientation here."}',
          ]),
          tools: tools(),
          role: 'r',
          device: const AssistantDevice(DeviceKind.computer, 'macOS'),
          hiddenSettings: {'orientation'},
        );
        final r = a.tools['get_settings']!.handler(const {}) as Map;
        expect(r.keys, ['display']);
        final t = await a.ask('lock it in portrait');
        expect(t.calls.single.error, contains('no setting "orientation"'));
        expect(settings['orientation'], 'auto');
        expect(t.changes, isEmpty);
      },
    );

    test('keyboard keys: refused off a computer, allowed on one', () async {
      const call =
          '{"tool": "change_skin", "args": {"path": "shortcuts.1/x", "value": ["k"]}}';
      final phone = Assistant(
        _Script([call, '{"reply": "Only on the desktop."}']),
        tools: tools(),
        role: 'r',
        device: const AssistantDevice(DeviceKind.phone, 'Android'),
      );
      final t = await phone.ask('give 1/x the key k');
      expect(t.calls.single.error, keyboardKeysRefusal);
      // Nor inside a value, nor by the root or a spaced path.
      final skin = phone.tools['change_skin']!;
      for (final args in [
        {
          'path': '',
          'value': {
            'shortcuts': {
              '1/x': ['k'],
            },
          },
        },
        {
          'path': ' shortcuts ',
          'value': {
            '1/x': ['k'],
          },
        },
        {
          'path': 'colors',
          'value': {
            'shortcuts': {
              '1/x': ['k'],
            },
          },
        },
      ]) {
        expect(
          () => skin.handler(args),
          throwsA(isA<McpToolError>()),
          reason: '$args',
        );
      }
      expect(changes, isEmpty);
      final mac = Assistant(
        _Script([call, '{"reply": "Done."}']),
        tools: tools(),
        role: 'r',
        device: const AssistantDevice(DeviceKind.computer, 'macOS'),
      );
      final u = await mac.ask('give 1/x the key k');
      expect(u.calls.single.error, isNull);
      expect(changes, ['shortcuts.1/x']);
    });
  });
}
