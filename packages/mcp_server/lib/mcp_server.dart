/// A small MCP (Model Context Protocol) server for an app's own operations.
///
/// It speaks the Streamable HTTP transport with plain JSON responses (no
/// event stream), listens on the loopback interface only, and refuses
/// requests from web pages (an `Origin` that is not local), so only programs
/// on the same computer — Claude Desktop through a bridge, Claude Code, an
/// editor — can reach it. Nothing in it is specific to a calculator.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// One operation the AI can call.
class McpTool {
  const McpTool({
    required this.name,
    required this.description,
    required this.handler,
    this.properties = const {},
    this.required = const [],
    this.readOnly = false,
  });

  final String name;
  final String description;

  /// JSON Schema properties of the arguments.
  final Map<String, Object?> properties;
  final List<String> required;

  /// Changes nothing (a hint for the AI client).
  final bool readOnly;

  /// Does the work. Returns what the AI reads back: a string as is,
  /// anything else as JSON. Throw [McpToolError] for a plain refusal.
  final FutureOr<Object?> Function(Map<String, Object?> args) handler;

  Map<String, Object?> toJson() => {
    'name': name,
    'description': description,
    'inputSchema': {
      'type': 'object',
      'properties': properties,
      if (required.isNotEmpty) 'required': required,
    },
    'annotations': {'readOnlyHint': readOnly},
  };
}

/// A refusal the AI should read ("No program line 40").
class McpToolError implements Exception {
  const McpToolError(this.message);
  final String message;
  @override
  String toString() => message;
}

class McpServer {
  McpServer({
    required this.name,
    required this.version,
    required this.tools,
    this.instructions,
  });

  final String name, version;

  /// The tools; may be replaced while the server runs (another model shown):
  /// the next list and call see the new ones. Clients are not notified
  /// (no event stream), so keep the names stable across models.
  List<McpTool> tools;

  /// Told to the AI when it connects: what the app is, how to use it.
  final String? instructions;

  /// Called after each tool call, e.g. to show it in the app.
  void Function(String tool, Map<String, Object?> args)? onCall;

  HttpServer? _http;

  /// The port listened on, or null when stopped.
  int? get port => _http?.port;

  /// The address to give the AI client.
  String? get url => port == null ? null : 'http://127.0.0.1:$port/mcp';

  static const protocolVersions = ['2025-06-18', '2025-03-26', '2024-11-05'];

  /// Starts listening on 127.0.0.1:[port] (0: any free port).
  Future<void> start({int port = 0}) async {
    if (_http != null) return;
    final h = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    _http = h;
    h.listen(_serve, onError: (_) {});
  }

  Future<void> stop() async {
    final h = _http;
    _http = null;
    await h?.close(force: true);
  }

  static bool _localHost(String? host) =>
      host == 'localhost' ||
      host == '127.0.0.1' ||
      host == '[::1]' ||
      host == '::1';

  /// No Origin (a native client) or a page served from this computer. A
  /// sandboxed page or a data: URL sends "null": refused, as any web page.
  static bool _localOrigin(String? origin) {
    if (origin == null || origin.isEmpty) return true;
    if (origin == 'null') return false;
    return _localHost(Uri.tryParse(origin)?.host);
  }

  /// The Host header names this computer (a DNS-rebinding page names its
  /// own domain).
  static bool _localHostHeader(String? host) {
    if (host == null) return true;
    final h = host.startsWith('[')
        ? host.substring(0, host.indexOf(']') + 1)
        : host.split(':').first;
    return _localHost(h.toLowerCase());
  }

  Future<void> _serve(HttpRequest req) async {
    final res = req.response;
    try {
      if (!_localOrigin(req.headers.value('origin')) ||
          !_localHostHeader(req.headers.value('host'))) {
        res.statusCode = HttpStatus.forbidden;
        return;
      }
      if (req.uri.path != '/mcp') {
        res.statusCode = HttpStatus.notFound;
        return;
      }
      if (req.method == 'DELETE') return; // end of session: nothing kept
      if (req.method != 'POST') {
        // No server-initiated event stream.
        res.statusCode = HttpStatus.methodNotAllowed;
        res.headers.set('allow', 'POST, DELETE');
        return;
      }
      // JSON only: a web page cannot send it to another site without a
      // CORS preflight, which is never answered.
      if (req.headers.contentType?.mimeType != 'application/json') {
        res.statusCode = HttpStatus.unsupportedMediaType;
        return;
      }
      Object? body;
      try {
        body = jsonDecode(await utf8.decoder.bind(req).join());
      } on FormatException {
        _json(res, _error(null, -32700, 'Parse error'));
        return;
      }
      final replies = <Object?>[
        if (body is List)
          for (final m in body) await handle(m)
        else
          await handle(body),
      ].nonNulls.toList();
      if (replies.isEmpty) {
        res.statusCode = HttpStatus.accepted;
        return;
      }
      _json(res, body is List ? replies : replies.single);
    } finally {
      await res.close();
    }
  }

  static void _json(HttpResponse res, Object? value) {
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(value));
  }

  static Map<String, Object?> _error(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };

  /// One JSON-RPC message; null for a notification. Public for tests and
  /// for other transports (stdio).
  Future<Map<String, Object?>?> handle(Object? m) async {
    if (m is! Map<String, Object?> || m['method'] is! String) {
      return _error(m is Map ? m['id'] : null, -32600, 'Invalid request');
    }
    final id = m['id'];
    if (!m.containsKey('id')) return null; // notification
    final params = m['params'] is Map<String, Object?>
        ? m['params'] as Map<String, Object?>
        : const <String, Object?>{};
    Map<String, Object?> ok(Object? result) => {
      'jsonrpc': '2.0',
      'id': id,
      'result': result,
    };
    switch (m['method']) {
      case 'initialize':
        final asked = params['protocolVersion'];
        return ok({
          'protocolVersion': protocolVersions.contains(asked)
              ? asked
              : protocolVersions.first,
          'capabilities': {
            'tools': {'listChanged': false},
          },
          'serverInfo': {'name': name, 'version': version},
          'instructions': ?instructions,
        });
      case 'ping':
        return ok(<String, Object?>{});
      case 'tools/list':
        return ok({
          'tools': [for (final t in tools) t.toJson()],
        });
      case 'tools/call':
        final tool = tools.where((t) => t.name == params['name']).firstOrNull;
        if (tool == null) {
          return _error(id, -32602, 'Unknown tool ${params['name']}');
        }
        final args = params['arguments'] is Map<String, Object?>
            ? params['arguments'] as Map<String, Object?>
            : <String, Object?>{};
        try {
          final r = await tool.handler(args);
          onCall?.call(tool.name, args);
          return ok({
            'content': [
              {
                'type': 'text',
                'text': r is String
                    ? r
                    : const JsonEncoder.withIndent(' ').convert(r),
              },
            ],
            'isError': false,
          });
        } on Object catch (e) {
          return ok({
            'content': [
              {
                'type': 'text',
                'text': e is McpToolError ? e.message : 'Failed: $e',
              },
            ],
            'isError': true,
          });
        }
      default:
        return _error(id, -32601, 'Unknown method ${m['method']}');
    }
  }
}
