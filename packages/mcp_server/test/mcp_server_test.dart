import 'dart:convert';
import 'dart:io';

import 'package:mcp_server/mcp_server.dart';
import 'package:test/test.dart';

void main() {
  late McpServer server;
  var counter = 0;
  setUp(() async {
    counter = 0;
    server = McpServer(
      name: 'test',
      version: '1',
      instructions: 'A counter.',
      tools: [
        McpTool(
          name: 'add',
          description: 'Adds n to the counter.',
          properties: {
            'n': {'type': 'integer'},
          },
          required: ['n'],
          handler: (a) {
            final n = a['n'];
            if (n is! int) throw const McpToolError('n must be a whole number');
            return {'counter': counter += n};
          },
        ),
      ],
    );
    await server.start();
  });
  tearDown(() => server.stop());

  Future<(int, Object?)> post(
    Object body, {
    String? origin,
    String? host,
    ContentType? type,
  }) async {
    final c = HttpClient();
    final r = await c.postUrl(Uri.parse(server.url!));
    r.headers.contentType = type ?? ContentType.json;
    if (origin != null) r.headers.set('origin', origin);
    if (host != null) r.headers.host = host;
    r.write(jsonEncode(body));
    final res = await r.close();
    final text = await utf8.decoder.bind(res).join();
    c.close();
    return (res.statusCode, text.isEmpty ? null : jsonDecode(text));
  }

  test('initialize, list and call a tool over HTTP', () async {
    final (s, init) = await post({
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'initialize',
      'params': {'protocolVersion': '2025-06-18'},
    });
    expect(s, 200);
    final r = (init as Map)['result'] as Map;
    expect(r['protocolVersion'], '2025-06-18');
    expect(r['instructions'], 'A counter.');
    final (s2, _) = await post({
      'jsonrpc': '2.0',
      'method': 'notifications/initialized',
    });
    expect(s2, 202);
    final (_, list) = await post({
      'jsonrpc': '2.0',
      'id': 2,
      'method': 'tools/list',
    });
    expect(((list as Map)['result'] as Map)['tools'], hasLength(1));
    final (_, call) = await post({
      'jsonrpc': '2.0',
      'id': 3,
      'method': 'tools/call',
      'params': {
        'name': 'add',
        'arguments': {'n': 5},
      },
    });
    final res = (call as Map)['result'] as Map;
    expect(res['isError'], false);
    expect(jsonDecode((res['content'] as List).first['text'] as String), {
      'counter': 5,
    });
  });

  test('the tools can be replaced while it runs', () async {
    server.tools = [
      McpTool(name: 'ping', description: 'Pong.', handler: (_) => 'pong'),
    ];
    final (_, list) = await post({
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'tools/list',
    });
    final tools = ((list as Map)['result'] as Map)['tools'] as List;
    expect([for (final t in tools) (t as Map)['name']], ['ping']);
    final (_, call) = await post({
      'jsonrpc': '2.0',
      'id': 2,
      'method': 'tools/call',
      'params': {'name': 'ping', 'arguments': {}},
    });
    expect(((call as Map)['result'] as Map)['isError'], false);
  });

  test('a refusal is a tool error the AI reads', () async {
    final r = await server.handle({
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'tools/call',
      'params': {
        'name': 'add',
        'arguments': {'n': 'x'},
      },
    });
    final res = r!['result'] as Map;
    expect(res['isError'], true);
    expect((res['content'] as List).first['text'], 'n must be a whole number');
  });

  test('web pages are refused; local ones are not', () async {
    final ping = {'jsonrpc': '2.0', 'id': 1, 'method': 'ping'};
    expect((await post(ping, origin: 'https://evil.example')).$1, 403);
    expect((await post(ping, origin: 'http://localhost:3000')).$1, 200);
    expect((await post(ping, origin: 'http://[::1]:3000')).$1, 200);
    // A sandboxed page or data: URL.
    expect((await post(ping, origin: 'null')).$1, 403);
    // DNS rebinding: a page of evil.example resolved to 127.0.0.1.
    expect((await post(ping, host: 'evil.example')).$1, 403);
    // A form or a no-preflight fetch cannot send JSON.
    expect((await post(ping, type: ContentType.text)).$1, 415);
    expect(
      (await post(
        ping,
        type: ContentType('application', 'json', charset: 'utf-8'),
      )).$1,
      200,
    );
  });
}
