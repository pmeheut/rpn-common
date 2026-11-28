/// The assistant's on-device model, through flutter_edge_ai: Gemma 4 E4B,
/// downloaded once (3.7 GB) — the smallest Gemma that did the skin requests.
/// The system's own model (Apple Foundation Models) was tried and dropped:
/// 7/16 on a Mac, 2/16 on an iPhone.
library;

import 'dart:ffi' show Abi;

import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';
import 'package:path_provider/path_provider.dart';

import 'assistant.dart' show ChatMessage, ChatModel;

/// The Gemma file's name in the app's documents folder.
const gemmaFileName = 'gemma-4-E4B-it.litertlm';

/// Whether the on-device model can run here: flutter_edge_ai_litertlm
/// ships its engine for Android, iOS and macOS on arm64, Linux x64 and
/// arm64, and Windows x64 only. On Windows ARM64 (and anything else) offer
/// the local-server model instead, and say why Gemma is not offered.
bool get onDeviceModelSupported => _onDeviceAbis.contains(Abi.current());

const _onDeviceAbis = {
  Abi.androidArm64,
  Abi.iosArm64,
  Abi.macosArm64,
  Abi.linuxX64,
  Abi.linuxArm64,
  Abi.windowsX64,
};

bool _initialized = false;

Future<void> _init() async {
  if (_initialized) return;
  await FlutterEdgeAi.initialize(inferenceEngines: [LiteRtLmEngine()]);
  _initialized = true;
}

/// Whether a Gemma model is on this device (downloaded, or copied into the
/// documents folder).
Future<bool> gemmaInstalled() async {
  await _init();
  final docs = await getApplicationDocumentsDirectory();
  return File('${docs.path}/$gemmaFileName').existsSync() ||
      (await FlutterEdgeAi.listInstalledModels()).any(_isGemma);
}

bool _isGemma(String id) => id.toLowerCase().contains('gemma');

/// Deletes the model from the device (3.7 GB back); [open] is closed first.
Future<void> removeGemma([ChatModel? open]) async {
  await _init();
  if (open is EdgeAiChatModel) await open.close();
  for (final id in await FlutterEdgeAi.listInstalledModels()) {
    if (_isGemma(id)) await FlutterEdgeAi.uninstallModel(id);
  }
  final f = File(
    '${(await getApplicationDocumentsDirectory()).path}/$gemmaFileName',
  );
  if (f.existsSync()) f.deleteSync();
  final part = File('${f.path}.part');
  if (part.existsSync()) part.deleteSync();
}

/// Gemma 4 E4B: from [file] when given (a computer), else downloaded once
/// from Hugging Face, with [onProgress] in percent.
Future<ChatModel> openGemma({
  String? file,
  void Function(int percent)? onProgress,
}) async {
  await _init();
  // A bare file name is looked for in the app's documents folder (copied
  // there from a computer for tests).
  if (file != null && !file.startsWith('/')) {
    file = '${(await getApplicationDocumentsDirectory()).path}/$file';
  }
  file ??= await downloadGemma(onProgress: onProgress);
  await FlutterEdgeAi.installModel(
    modelType: ModelType.gemma4,
    fileType: ModelFileType.litertlm,
  ).fromFile(file).install();
  final m = await FlutterEdgeAi.getActiveModel(
    maxTokens: 8192,
    preferredBackend: PreferredBackend.gpu,
  );
  return EdgeAiChatModel(m, 'Gemma 4 E4B');
}

/// Where Gemma 4 E4B is downloaded from (the file flutter_edge_ai's catalog
/// names, at a fixed revision).
// rpnclassic.xyz checks this URL and size every week; change both together
// with that check.
const _gemmaUrl =
    'https://huggingface.co/litert-community/gemma-4-E4B-it-litert-lm/'
    'resolve/2eee7ac325f20eb8c9ac1d0e972f7c84663062da/$gemmaFileName';
const _gemmaBytes = 3659530240;

/// Downloads the model into the documents folder, resuming a download that
/// was cut off, and returns its path. Done here, in the open, rather than by
/// the library's background downloader: on Android that one re-queued the same task endlessly and stayed at 0 %.
Future<String> downloadGemma({void Function(int percent)? onProgress}) async {
  // Stop the library's own downloads left from before.
  try {
    await FileDownloader().reset();
    await FileDownloader().reset(group: 'smart_downloads');
  } on Object {
    // not on this platform
  }
  final docs = await getApplicationDocumentsDirectory();
  final done = File('${docs.path}/$gemmaFileName');
  if (done.existsSync() && done.lengthSync() == _gemmaBytes) return done.path;
  final part = File('${done.path}.part');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
  try {
    for (var attempt = 0; ; attempt++) {
      final have = part.existsSync() ? part.lengthSync() : 0;
      if (have == _gemmaBytes) break;
      try {
        final req = await client.getUrl(Uri.parse(_gemmaUrl));
        if (have > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
        final res = await req.close();
        if (res.statusCode != 200 && res.statusCode != 206) {
          await res.drain<void>();
          throw HttpException('the server answered ${res.statusCode}');
        }
        // 200: the server sent the whole file again.
        var got = res.statusCode == 206 ? have : 0;
        final sink = part.openWrite(
          mode: res.statusCode == 206 ? FileMode.append : FileMode.write,
        );
        var shown = -1;
        try {
          await for (final chunk in res.timeout(const Duration(seconds: 60))) {
            sink.add(chunk);
            got += chunk.length;
            final p = got * 100 ~/ _gemmaBytes;
            if (p != shown) onProgress?.call(shown = p);
          }
        } finally {
          await sink.close();
        }
      } on Object {
        // Cut off: up to 5 retries in a row from where it stopped.
        if (attempt >= 5) rethrow;
        await Future<void>.delayed(Duration(seconds: 2 << attempt));
      }
    }
  } finally {
    client.close(force: true);
  }
  if (part.lengthSync() != _gemmaBytes) {
    part.deleteSync();
    throw const FileSystemException('the downloaded file has the wrong size');
  }
  part.renameSync(done.path);
  return done.path;
}

/// One open chat with an on-device model. The assistant sends the whole
/// conversation each time; only the messages the chat has not seen are
/// added (its own replies it already has).
class EdgeAiChatModel implements ChatModel {
  EdgeAiChatModel(this.model, this.name);
  final InferenceModel model;
  @override
  final String name;

  InferenceChat? _chat;
  String? _system;
  int _seen = 0;

  /// The last reply: how long it took, and its length in characters.
  Duration lastTime = Duration.zero;
  int lastChars = 0;

  @override
  Future<String> reply(List<ChatMessage> messages) async {
    final system = messages.first.role == 'system' ? messages.first.text : '';
    final rest = messages.first.role == 'system'
        ? messages.sublist(1)
        : messages;
    if (_chat == null || system != _system || rest.length < _seen) {
      await _chat?.close();
      _chat = await model.openChat(systemInstruction: system, temperature: 0.2);
      _system = system;
      _seen = 0;
    }
    final chat = _chat!;
    for (final m in rest.skip(_seen)) {
      if (m.role == 'assistant') continue; // the chat has its own reply
      await chat.addQueryChunk(Message.text(text: m.text, isUser: true));
    }
    final sw = Stopwatch()..start();
    final out = StringBuffer();
    await for (final r in chat.generateChatResponseAsync()) {
      if (r is TextResponse) out.write(r.token);
    }
    lastTime = sw.elapsed;
    lastChars = out.length;
    // Everything up to now, plus the reply the assistant is about to add.
    _seen = rest.length + 1;
    return out.toString();
  }

  Future<void> close() async {
    await _chat?.close();
    _chat = null;
    await model.close();
  }
}
