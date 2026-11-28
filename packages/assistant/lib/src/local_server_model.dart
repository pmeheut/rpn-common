/// The chat models the assistant can use.
library;

import 'dart:convert';
import 'dart:io';

import 'assistant.dart' show ChatMessage, ChatModel;

/// A model behind an OpenAI-compatible chat endpoint on this computer
/// (llama.cpp's llama-server, LM Studio, Ollama): for trying models on the
/// desktop before they go on a phone.
class LocalServerModel implements ChatModel {
  LocalServerModel(this.url, {this.name = 'local server'});
  final Uri url;
  @override
  final String name;

  @override
  Future<String> reply(List<ChatMessage> messages) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(url);
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'messages': [
            for (final m in messages) {'role': m.role, 'content': m.text},
          ],
          'temperature': 0.2,
        }),
      );
      final res = await req.close();
      final body = jsonDecode(await utf8.decoder.bind(res).join()) as Map;
      final choice = (body['choices'] as List).first as Map;
      return '${(choice['message'] as Map)['content'] ?? ''}';
    } finally {
      client.close();
    }
  }
}
