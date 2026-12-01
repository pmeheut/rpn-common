import 'dart:convert';
import 'dart:io';

import 'package:calc_shell/calc_shell.dart';
import 'package:flutter_test/flutter_test.dart';

const app = AppInfo(id: 'test', name: 'Test RPN', version: '1.0.0');

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('replies'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a reply code: random, base64url, accepted by the server', () {
    final a = FeedbackReplies.newToken(), b = FeedbackReplies.newToken();
    expect(a, isNot(b));
    expect(RegExp(r'^[A-Za-z0-9_-]{22,64}$').hasMatch(a), isTrue);
  });

  test('the report carries the code only when given', () {
    expect(
      feedbackReport(
        app,
        message: 'm',
        calculator: 'C',
      ).containsKey('replyToken'),
      isFalse,
    );
    expect(
      feedbackReport(
        app,
        message: 'm',
        calculator: 'C',
        replyToken: 'x',
      )['replyToken'],
      'x',
    );
  });

  test(
    'conversations: kept, newest first, forgotten after 90 days, at most 20',
    () {
      var now = DateTime.utc(2026, 1, 1);
      final r = FeedbackReplies(File('${dir.path}/f.json'), now: () => now);
      r.recordSent('t1', 'first', 'HP-15C');
      now = now.add(const Duration(days: 1));
      r.recordSent('t2', 'second', 'HP-12C');
      now = now.add(const Duration(hours: 1));
      r.recordSent('t1', 'more', 'HP-15C');
      expect(r.load().map((t) => t.token), ['t1', 't2']);
      expect(r.load().first.messages.map((m) => m.text), ['first', 'more']);
      now = now.add(const Duration(days: 91));
      expect(r.load(), isEmpty);
      for (var i = 0; i < 25; i++) {
        now = now.add(const Duration(minutes: 1));
        r.recordSent('n$i', 'x', 'C');
      }
      expect(r.load().length, maxFeedbackThreads);
      expect(r.load().first.token, 'n24');
    },
  );

  test('a damaged file reads as no conversation', () {
    final f = File('${dir.path}/f.json')..writeAsStringSync('{not json');
    expect(FeedbackReplies(f).load(), isEmpty);
  });

  group('answers from the server', () {
    setUpAll(() => HttpOverrides.global = null);

    test('fetched once, marked unread, then read; offline is silent', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final asked = <Map>[];
      server.listen((req) async {
        expect(req.method, 'POST');
        expect(req.uri.path, '/api/feedback/replies');
        expect(req.headers.value('x-rpn-app'), 'test');
        final b = jsonDecode(await utf8.decoder.bind(req).join()) as Map;
        asked.add(b);
        req.response.write(
          jsonEncode({
            'replies': [
              {
                'token': 't1',
                'id': 7,
                'sent': '2030-01-02T00:00:00Z',
                'text': 'Fixed.',
              },
              {
                'token': 'unknown',
                'id': 8,
                'sent': '2030-01-02T00:00:00Z',
                'text': '?',
              },
            ],
          }),
        );
        await req.response.close();
      });
      final r = FeedbackReplies(File('${dir.path}/f.json'));
      final url = Uri.parse(
        'http://127.0.0.1:${server.port}/api/feedback/replies',
      );
      expect(await r.fetch(app, url: url), 0, reason: 'nothing to ask about');
      expect(asked, isEmpty);
      r.recordSent('t1', 'bug', 'HP-15C');
      expect(await r.fetch(app, url: url), 1);
      expect(asked.single['tokens'], ['t1']);
      expect(r.unread, 1);
      expect(r.load().single.messages.last.text, 'Fixed.');
      expect(await r.fetch(app, url: url), 0, reason: 'the same answer twice');
      r.markRead('t1');
      expect(r.unread, 0);
      await server.close(force: true);
      expect(await r.fetch(app, url: url), 0);
    });

    test('a report sent while answers are fetched is kept', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final r = FeedbackReplies(File('${dir.path}/f.json'));
      server.listen((req) async {
        await utf8.decoder.bind(req).join();
        r.recordSent('t2', 'meanwhile', 'HP-12C'); // during the wait
        req.response.write(
          jsonEncode({
            'replies': [
              {
                'token': 't1',
                'id': 1,
                'sent': '2030-01-01T00:00:00Z',
                'text': 'A',
              },
            ],
          }),
        );
        await req.response.close();
      });
      r.recordSent('t1', 'bug', 'HP-15C');
      final url = Uri.parse('http://127.0.0.1:${server.port}/x');
      expect(await r.fetch(app, url: url), 1);
      expect(r.load().map((t) => t.token).toSet(), {'t1', 't2'});
      await server.close(force: true);
    });
  });
}
