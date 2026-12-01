import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'feedback.dart';
import 'page_header.dart';

/// One message of a feedback conversation: the user's own, or an answer.
class FeedbackMessage {
  const FeedbackMessage({
    required this.mine,
    required this.at,
    required this.text,
    this.id,
  });
  final bool mine;
  final DateTime at;
  final String text;

  /// The server's id, for answers.
  final int? id;

  Map<String, Object?> toJson() => {
    'mine': mine,
    'at': at.toUtc().toIso8601String(),
    'text': text,
    'id': ?id,
  };

  static FeedbackMessage fromJson(Map<String, Object?> j) => FeedbackMessage(
    mine: j['mine'] == true,
    at: DateTime.parse(j['at']! as String),
    text: j['text']! as String,
    id: j['id'] as int?,
  );
}

/// The reports sent with one reply code, and the answers to them.
class FeedbackThread {
  FeedbackThread({
    required this.token,
    required this.calculator,
    required this.messages,
    this.unread = false,
  });
  final String token;
  final String calculator;
  final List<FeedbackMessage> messages;
  bool unread;

  DateTime get last => messages.last.at;
  bool get answered => messages.any((m) => !m.mine);

  Map<String, Object?> toJson() => {
    'token': token,
    'calculator': calculator,
    'unread': unread,
    'messages': [for (final m in messages) m.toJson()],
  };

  static FeedbackThread fromJson(Map<String, Object?> j) => FeedbackThread(
    token: j['token']! as String,
    calculator: (j['calculator'] as String?) ?? '',
    unread: j['unread'] == true,
    messages: [
      for (final m in j['messages']! as List)
        FeedbackMessage.fromJson((m as Map).cast<String, Object?>()),
    ],
  );
}

/// Answers to feedback without an e-mail address. Each report is sent with
/// a random reply code that only this copy of the app keeps; the developer's
/// answers are stored on the server under the code's hash, and the app asks
/// for them at start, while a conversation is less than [keepDays] old.
/// A conversation's code is reused when the user answers back, so it links
/// those messages; it carries nothing about the user or the device (an
/// e-mail address, when typed, does). [file] is the app's to give (its
/// support folder).
class FeedbackReplies {
  FeedbackReplies(this.file, {DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final File file;
  final DateTime Function() _now;

  /// How long the app keeps asking about a conversation after its last message.
  static const keepDays = 90;

  /// The conversations still kept, newest first. A damaged file reads as none.
  List<FeedbackThread> load() {
    try {
      if (!file.existsSync()) return [];
      final cutoff = _now().subtract(const Duration(days: keepDays));
      final all = <FeedbackThread>[];
      for (final t in jsonDecode(file.readAsStringSync()) as List) {
        try {
          all.add(FeedbackThread.fromJson((t as Map).cast<String, Object?>()));
        } catch (_) {} // one damaged entry is dropped, not the others
      }
      return all
          .where((t) => t.messages.isNotEmpty && t.last.isAfter(cutoff))
          .toList()
        ..sort((a, b) => b.last.compareTo(a.last));
    } catch (_) {
      return [];
    }
  }

  void _save(List<FeedbackThread> threads) {
    file.parent.createSync(recursive: true);
    final tmp = File('${file.path}.tmp')
      ..writeAsStringSync(jsonEncode([for (final t in threads) t.toJson()]));
    tmp.renameSync(file.path);
  }

  /// A new code: 192 random bits, base64url.
  static String newToken() {
    final r = Random.secure();
    return base64Url
        .encode(List<int>.generate(24, (_) => r.nextInt(256)))
        .replaceAll('=', '');
  }

  /// Keeps [text], sent with [token] (a new or an existing conversation).
  void recordSent(String token, String text, String calculator) {
    final threads = load();
    final msg = FeedbackMessage(mine: true, at: _now(), text: text);
    final t = threads.where((t) => t.token == token).firstOrNull;
    if (t == null) {
      threads.insert(
        0,
        FeedbackThread(token: token, calculator: calculator, messages: [msg]),
      );
    } else {
      t.messages.add(msg);
    }
    _save(threads.take(maxFeedbackThreads).toList());
  }

  /// Conversations with an answer not yet read.
  int get unread => load().where((t) => t.unread).length;

  /// Marks [token]'s conversation read.
  void markRead(String token) {
    final threads = load();
    for (final t in threads) {
      if (t.token == token) t.unread = false;
    }
    _save(threads);
  }

  /// Asks the server for answers; returns how many are new (0 when offline,
  /// or with nothing to ask about). [url] replaces the app's (tests).
  Future<int> fetch(AppInfo app, {Uri? url}) async {
    final tokens = [for (final t in load()) t.token];
    if (tokens.isEmpty) return 0;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final body = await () async {
        final req = await client.postUrl(
          url ?? Uri.parse('${app.feedbackUrl}/replies'),
        );
        req.headers
          ..contentType = ContentType.json
          ..set('x-rpn-app', app.id);
        req.write(jsonEncode({'tokens': tokens}));
        final res = await req.close();
        final text = await utf8.decoder.bind(res).join();
        return res.statusCode == 200 ? text : null;
      }().timeout(const Duration(seconds: 30));
      if (body == null) return 0;
      // Read again after the wait: a report sent meanwhile is kept.
      final threads = load();
      var added = 0;
      for (final r in (jsonDecode(body) as Map)['replies'] as List) {
        if (r is! Map) continue;
        final t = threads.where((t) => t.token == r['token']).firstOrNull;
        final id = r['id'];
        if (t == null || id is! int || t.messages.any((x) => x.id == id)) {
          continue;
        }
        // Appended, not sorted by time: the device clock may be off.
        t.messages.add(
          FeedbackMessage(
            mine: false,
            at: DateTime.tryParse('${r['sent']}') ?? _now(),
            text: '${r['text']}',
            id: id,
          ),
        );
        t.unread = true;
        added++;
      }
      if (added > 0) _save(threads);
      return added;
    } catch (_) {
      return 0;
    } finally {
      client.close(force: true);
    }
  }
}

/// At most this many conversations are kept (the server takes 20 codes a call).
const maxFeedbackThreads = 20;

/// At start: asks for answers and, when there is a new one, says so with a
/// button that opens them. Silent when offline or with nothing to ask about.
/// [context] must be the calculator screen's.
Future<void> checkFeedbackReplies(
  BuildContext context, {
  required AppInfo app,
  required FeedbackReplies replies,
}) async {
  final added = await replies.fetch(app);
  if (added == 0 || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 10),
      content: Text('${app.name}: an answer to your feedback.'),
      action: SnackBarAction(
        label: 'Read',
        onPressed: () =>
            showFeedbackAnswers(context, app: app, replies: replies),
      ),
    ),
  );
}

/// Your feedback and its answers, with a box to answer back.
Future<void> showFeedbackAnswers(
  BuildContext context, {
  required AppInfo app,
  required FeedbackReplies replies,
}) => navigatorFor(context, 'showFeedbackAnswers').push(
  MaterialPageRoute<void>(
    builder: (_) => _AnswersPage(app: app, replies: replies),
  ),
);

class _AnswersPage extends StatefulWidget {
  const _AnswersPage({required this.app, required this.replies});
  final AppInfo app;
  final FeedbackReplies replies;

  @override
  State<_AnswersPage> createState() => _AnswersPageState();
}

class _AnswersPageState extends State<_AnswersPage> {
  late List<FeedbackThread> _threads = widget.replies.load();

  @override
  void initState() {
    super.initState();
    try {
      for (final t in _threads.where((t) => t.unread)) {
        widget.replies.markRead(t.token);
      }
    } catch (_) {} // shown all the same; only the "new" mark stays
  }

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Scaffold(
      appBar: AppBar(
        leading: const BackArrow(),
        title: const Text('Your feedback'),
        actions: const [CloseAll()],
      ),
      body: SafeArea(
        child: _threads.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No feedback from the last 90 days.'),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final t in _threads) ...[
                    for (final m in t.messages)
                      Card(
                        color: m.mine
                            ? null
                            : Theme.of(context).colorScheme.secondaryContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${m.mine ? 'You' : 'Answer'} · ${_day(m.at)}',
                                style: small,
                              ),
                              const SizedBox(height: 4),
                              SelectableText(m.text),
                            ],
                          ),
                        ),
                      ),
                    if (t.answered)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          icon: const Icon(Icons.reply),
                          label: const Text('Answer back'),
                          onPressed: () => _answerBack(t),
                        ),
                      ),
                    const Divider(height: 24),
                  ],
                ],
              ),
      ),
    );
  }

  static String _day(DateTime d) {
    final l = d.toLocal();
    return '${l.year}-${'${l.month}'.padLeft(2, '0')}-${'${l.day}'.padLeft(2, '0')}';
  }

  Future<void> _answerBack(FeedbackThread t) async {
    final text = TextEditingController();
    String? problem;
    var sending = false;
    await showDialog<void>(
      context: context,
      builder: (dc) => StatefulBuilder(
        builder: (dc, set) => AlertDialog(
          title: const Text('Answer back'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: text,
                autofocus: true,
                minLines: 3,
                maxLines: 8,
                maxLength: 5000,
                decoration: const InputDecoration(border: OutlineInputBorder()),
              ),
              if (problem case final p?)
                Text(
                  p,
                  style: TextStyle(color: Theme.of(dc).colorScheme.error),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(dc),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: sending
                  ? null
                  : () async {
                      final msg = text.text.trim();
                      if (msg.isEmpty) return;
                      set(() => sending = true);
                      final p = await sendFeedback(
                        widget.app,
                        feedbackReport(
                          widget.app,
                          message: msg,
                          calculator: t.calculator,
                          replyToken: t.token,
                        ),
                      );
                      if (p == null) {
                        try {
                          widget.replies.recordSent(t.token, msg, t.calculator);
                        } catch (_) {} // sent; only the copy kept here is lost
                        if (dc.mounted) Navigator.pop(dc);
                      } else if (dc.mounted) {
                        set(() {
                          sending = false;
                          problem =
                              'Not sent: $p. Your text is kept; try again.';
                        });
                      }
                    },
              child: const Text('Send'),
            ),
          ],
        ),
      ),
    );
    // [text] is left to the garbage collector: the dialog may still be closing.
    if (mounted) setState(() => _threads = widget.replies.load());
  }
}
