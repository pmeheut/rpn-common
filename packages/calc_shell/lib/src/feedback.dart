import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'feedback_replies.dart';
import 'page_header.dart';

String get _osVersion => kIsWeb ? '' : Platform.operatingSystemVersion;

String get _platform => switch (defaultTargetPlatform) {
  TargetPlatform.iOS => 'ios',
  TargetPlatform.android => 'android',
  TargetPlatform.macOS => 'macos',
  TargetPlatform.windows => 'windows',
  _ => 'linux',
};

/// The report as sent: [state] only when the user ticked it.
Map<String, Object?> feedbackReport(
  AppInfo app, {
  required String message,
  String? email,
  required String calculator,
  Map<String, Object?>? state,
  String? replyToken,
}) => {
  'app': app.id,
  // The server keeps one version field: '1.0.0', or '1.0.0+42' with a build.
  'appVersion': app.build == null || app.build!.isEmpty
      ? app.version
      : '${app.version}+${app.build}',
  'platform': _platform,
  'osVersion': kIsWeb ? null : _osVersion,
  'calculator': calculator,
  'message': message,
  if (email != null && email.isNotEmpty) 'email': email,
  'state': ?state,
  'replyToken': ?replyToken,
};

/// The server's answer (413) when the attached state is over its limit.
const stateTooLargeError = 'state too large';

/// Sends [report] for [app]; returns null when stored, else what went wrong
/// in words. [url] replaces [AppInfo.feedbackUrl] (tests).
Future<String?> sendFeedback(
  AppInfo app,
  Map<String, Object?> report, {
  Uri? url,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.postUrl(url ?? Uri.parse(app.feedbackUrl));
    req.headers
      ..contentType = ContentType.json
      ..set('x-rpn-app', app.id);
    req.write(jsonEncode(report));
    final res = await req.close().timeout(const Duration(seconds: 30));
    final body = await utf8.decoder.bind(res).join();
    if (res.statusCode == 201) return null;
    try {
      final e = (jsonDecode(body) as Map)['error'];
      if (e != null) return '$e';
    } catch (_) {}
    return 'the server answered ${res.statusCode}';
  } on SocketException {
    return 'no connection';
  } catch (e) {
    return '$e';
  } finally {
    client.close();
  }
}

/// MENU → Send feedback: a message, an optional address for an answer, and
/// optionally the calculator's state (stack, registers, program).
///
/// [calculator] names the model in use ('HP-15C'); [state] gives its state
/// when the user ticks the box. With [replies], the report carries a reply
/// code so that an answer can reach the app (see [FeedbackReplies]).
///
/// [context] must be the calculator screen's, not the MENU sheet's: a sheet
/// closed before this call leaves its context unmounted (see [navigatorFor]).
Future<void> showFeedback(
  BuildContext context, {
  required AppInfo app,
  required String calculator,
  required Map<String, Object?> Function() state,
  FeedbackReplies? replies,
}) => navigatorFor(context, 'showFeedback').push(
  MaterialPageRoute<void>(
    builder: (context) => _FeedbackPage(
      app: app,
      calculator: calculator,
      state: state,
      replies: replies,
    ),
  ),
);

class _FeedbackPage extends StatefulWidget {
  const _FeedbackPage({
    required this.app,
    required this.calculator,
    required this.state,
    this.replies,
  });
  final AppInfo app;
  final String calculator;
  final Map<String, Object?> Function() state;
  final FeedbackReplies? replies;

  @override
  State<_FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<_FeedbackPage> {
  final _message = TextEditingController();
  final _email = TextEditingController();
  bool _withState = false, _sending = false;
  String? _error;

  /// Earlier conversations, and those with an unread answer: read once.
  late final int _earlier = _safe(() => widget.replies?.load().length ?? 0);
  late final int _unread = _safe(() => widget.replies?.unread ?? 0);
  static int _safe(int Function() f) {
    try {
      return f();
    } catch (_) {
      return 0;
    }
  }

  @override
  void dispose() {
    _message.dispose();
    _email.dispose();
    super.dispose();
  }

  /// Unticks the state box and says why; the next Send goes without it.
  void _stateTooLarge() => setState(() {
    _sending = false;
    _withState = false;
    _error =
        'The ${widget.calculator} state is too large to attach. '
        'Send again to send your text without it.';
  });

  Future<void> _send() async {
    Map<String, Object?>? state;
    if (_withState) {
      try {
        // Read and encoded once, here, so a state that cannot be sent is
        // told rather than making the button do nothing.
        final s = widget.state();
        if (jsonEncode(s).length > widget.app.maxStateChars) {
          _stateTooLarge();
          return;
        }
        state = s;
      } catch (e) {
        setState(() {
          _withState = false;
          _error =
              'The ${widget.calculator} state could not be attached ($e). '
              'Send again to send your text without it.';
        });
        return;
      }
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final token = widget.replies == null ? null : FeedbackReplies.newToken();
    final message = _message.text.trim();
    final problem = await sendFeedback(
      widget.app,
      feedbackReport(
        widget.app,
        message: message,
        email: _email.text.trim(),
        calculator: widget.calculator,
        state: state,
        replyToken: token,
      ),
    );
    if (!mounted) return;
    if (problem == stateTooLargeError && state != null) {
      _stateTooLarge();
      return;
    }
    if (problem == null) {
      if (token != null) {
        try {
          widget.replies!.recordSent(token, message, widget.calculator);
        } catch (_) {} // sent all the same; only the in-app answer is lost
      }
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Feedback sent. Thank you.')),
      );
    } else {
      setState(() {
        _sending = false;
        _error = 'Not sent: $problem. Your text is kept; try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const BackArrow(),
        title: const Text('Send feedback'),
        actions: const [CloseAll()],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('A bug, a wrong result, an idea or a question.'),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              minLines: 5,
              maxLines: 12,
              maxLength: 5000,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'What happened, or what you would like',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: 'E-mail (optional)',
                helperText: widget.replies == null
                    ? 'Only if you want an answer'
                    : 'Only if you want the answer by e-mail too',
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _withState,
              onChanged: (v) => setState(() => _withState = v ?? false),
              title: Text('Attach the ${widget.calculator} state'),
              subtitle: const Text(
                'Stack, registers and program: helps to reproduce a problem',
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Also sent: the app version, the system ($_platform '
              '$_osVersion) and the calculator in use. Stored on '
              'rpnclassic.xyz (in the EU), read by the developer, AI-sorted.'
              '${widget.replies == null ? '' : ' An answer comes back here in the app, '
                        'with or without an e-mail address.'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (widget.replies case final r? when _earlier > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () =>
                      showFeedbackAnswers(context, app: widget.app, replies: r),
                  child: Text(
                    _unread > 0
                        ? 'Your earlier feedback: a new answer'
                        : 'Your earlier feedback and its answers',
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => openLink(widget.app.privacy),
                child: const Text('Privacy: what is kept, and for how long'),
              ),
            ),
            if (_error case final e?) ...[
              const SizedBox(height: 12),
              Text(e, style: TextStyle(color: scheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: _sending
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              label: const Text('Send'),
              onPressed: _sending || _message.text.trim().isEmpty
                  ? null
                  : _send,
            ),
          ],
        ),
      ),
    );
  }
}
