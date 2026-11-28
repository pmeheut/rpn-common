import 'package:mcp_server/contract.dart';
import 'package:mcp_server/mcp_server.dart';
import 'package:test/test.dart';

void main() {
  test('a server without the core tools is told what is missing', () async {
    final s = McpServer(
      name: 'x-rpn',
      version: '1',
      tools: [
        McpTool(
          name: 'press_keys',
          description: 'Keys.',
          properties: {
            'keys': {'type': 'array'},
          },
          handler: (_) => 'ok',
        ),
      ],
    );
    final p = await familyContractProblems(s, name: 'y-rpn');
    expect(p, contains('serverInfo name is "x-rpn", not "y-rpn"'));
    expect(p, contains('core tool get_state is missing'));
    expect(p, contains('press_keys does not require "keys"'));
    expect(p, contains('press_keys has no argument "timeout"'));
    expect(p.where((x) => x.contains('missing')), hasLength(12));
  });
}
