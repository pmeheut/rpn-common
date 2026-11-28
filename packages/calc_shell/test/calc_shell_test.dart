import 'dart:convert';
import 'dart:io';

import 'package:calc_shell/calc_shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const app = AppInfo(
  id: 'test',
  name: 'Test RPN',
  version: '1.2.3',
  build: '7',
  models: 'HP-00C',
  docs: 'https://rpnclassic.xyz/docs/',
  aboutLines: ['In the spirit of the HP-00C.'],
);

void main() {
  test('the version line', () {
    expect(app.versionLine, 'Version 1.2.3 (build 7)');
    expect(
      const AppInfo(id: 'x', name: 'X', version: '1.0.0').versionLine,
      'Version 1.0.0',
    );
  });

  test('the report carries the app, version, platform and calculator', () {
    final r = feedbackReport(
      app,
      message: 'hi',
      email: '',
      calculator: 'HP-15C',
    );
    expect(r['app'], 'test');
    expect(r['appVersion'], '1.2.3+7');
    expect(r['platform'], isNotNull);
    expect(r['osVersion'], isNotEmpty);
    expect(r['calculator'], 'HP-15C');
    expect(r.containsKey('email'), isFalse);
    expect(r.containsKey('state'), isFalse);
    final s = feedbackReport(
      app,
      message: 'hi',
      email: 'a@b.cd',
      calculator: 'HP-15C',
      state: {'x': '1'},
    );
    expect(s['email'], 'a@b.cd');
    expect(s['state'], {'x': '1'});
  });

  group('sending', () {
    // flutter_test answers every HTTP request with 400; use real sockets.
    setUpAll(() => HttpOverrides.global = null);

    test('stored, refused, unreachable', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final seen = <Map>[];
      var status = 201;
      server.listen((req) async {
        expect(req.headers.value('x-rpn-app'), 'test');
        seen.add(jsonDecode(await utf8.decoder.bind(req).join()) as Map);
        req.response
          ..statusCode = status
          ..write(
            jsonEncode(status == 201 ? {'id': 1} : {'error': 'too many'}),
          );
        await req.response.close();
      });
      final url = Uri.parse('http://127.0.0.1:${server.port}/api/feedback');
      final report = feedbackReport(app, message: 'm', calculator: 'HP-12C');
      expect(await sendFeedback(app, report, url: url), isNull);
      expect(seen.single['message'], 'm');
      status = 429;
      expect(await sendFeedback(app, report, url: url), 'too many');
      await server.close(force: true);
      expect(await sendFeedback(app, report, url: url), isNotNull);
    });
  });

  testWidgets('About shows the version, the links and the trademark line', (
    t,
  ) async {
    final opened = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: AboutPage(
          app: app,
          open: (u) async {
            opened.add(u);
            return true;
          },
        ),
      ),
    );
    expect(find.text('Test RPN'), findsOneWidget);
    expect(find.text('HP-00C'), findsOneWidget);
    expect(find.text('Version 1.2.3 (build 7)'), findsOneWidget);
    expect(find.text('Documentation'), findsOneWidget);
    expect(find.text('In the spirit of the HP-00C.'), findsOneWidget);
    expect(find.textContaining('trademarks of HP Inc.'), findsOneWidget);
    expect(find.textContaining('Privacy'), findsWidgets);
    await t.tap(find.text('Privacy'));
    await t.pump();
    expect(opened, ['https://rpnclassic.xyz/privacy']);
  });

  testWidgets('About without documentation has no such link', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: AboutPage(
          app: AppInfo(id: 'x', name: 'X', version: '1'),
        ),
      ),
    );
    expect(find.text('Documentation'), findsNothing);
    expect(find.text('Website'), findsOneWidget);
  });

  testWidgets('the feedback form sends only with a message', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFeedback(
              context,
              app: app,
              calculator: 'HP-00C',
              state: () => {},
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('Send feedback'), findsOneWidget);
    expect(find.text('Attach the HP-00C state'), findsOneWidget);
    final send = find.widgetWithText(FilledButton, 'Send');
    expect(t.widget<FilledButton>(send).onPressed, isNull);
    await t.enterText(find.byType(TextField).first, 'a bug');
    await t.pump();
    expect(t.widget<FilledButton>(send).onPressed, isNotNull);
  });

  testWidgets('PageHeader: back arrow, title, close', (t) async {
    var closed = false;
    await t.pumpWidget(
      MaterialApp(
        home: Material(
          child: PageHeader(
            'Look',
            subtitle: 'Theme',
            onClose: () => closed = true,
          ),
        ),
      ),
    );
    expect(find.text('Look'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    await t.tap(find.byIcon(Icons.close));
    expect(closed, isTrue);
  });

  testWidgets('a state over the limit is not sent: the box is unticked', (
    t,
  ) async {
    const small = AppInfo(id: 'x', name: 'X', version: '1', maxStateChars: 10);
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFeedback(
              context,
              app: small,
              calculator: 'HP-00C',
              state: () => {'tape': 'x' * 100},
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'a bug');
    await t.tap(find.byType(Checkbox));
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Send'));
    await t.pump();
    expect(find.textContaining('too large to attach'), findsOneWidget);
    expect(t.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
  });

  group('the form against a server', () {
    setUpAll(() => HttpOverrides.global = null);

    // Opens the form for an app whose reports go to a local server that
    // answers [status] with [error]; returns what the server received.
    Future<List<Map>> open(
      WidgetTester t, {
      required int status,
      String? error,
      Map<String, Object?> Function()? state,
    }) async {
      final seen = <Map>[];
      final server = (await t.runAsync(
        () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      ))!;
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        seen.add(jsonDecode(await utf8.decoder.bind(req).join()) as Map);
        req.response
          ..statusCode = status
          ..write(jsonEncode(error == null ? {'id': 1} : {'error': error}));
        await req.response.close();
      });
      final local = AppInfo(
        id: 'test',
        name: 'Test',
        version: '1',
        feedbackUrl: 'http://127.0.0.1:${server.port}/api/feedback',
      );
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showFeedback(
                context,
                app: local,
                calculator: 'HP-00C',
                state: state ?? () => {'x': '1'},
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'a bug');
      return seen;
    }

    Future<void> send(WidgetTester t) async {
      await t.tap(find.widgetWithText(FilledButton, 'Send'));
      // Real sockets: let the request go out and come back.
      for (var i = 0; i < 20; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
    }

    testWidgets('a 413 "state too large" unticks the box', (t) async {
      final seen = await open(t, status: 413, error: stateTooLargeError);
      await t.tap(find.byType(Checkbox));
      await t.pump();
      await send(t);
      expect(seen.single['state'], {'x': '1'});
      expect(seen.single['platform'], isNotNull);
      expect(seen.single.containsKey('osVersion'), isTrue);
      expect(find.textContaining('too large to attach'), findsOneWidget);
      expect(t.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    });

    testWidgets('an invalid e-mail, refused by the server, is told', (t) async {
      await open(t, status: 400, error: 'invalid email');
      await t.enterText(find.byType(TextField).at(1), 'not-an-address');
      await send(t);
      expect(find.textContaining('Not sent: invalid email'), findsOneWidget);
      expect(find.text('Send feedback'), findsOneWidget);
    });

    testWidgets('a state that cannot be encoded is told, not sent', (t) async {
      final seen = await open(t, status: 201, state: () => {'x': Object()});
      await t.tap(find.byType(Checkbox));
      await t.pump();
      await send(t);
      expect(seen, isEmpty);
      expect(find.textContaining('could not be attached'), findsOneWidget);
      expect(t.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    });
  });

  testWidgets('showAbout with a closed sheet\'s context says why', (t) async {
    late BuildContext sheet;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (c) {
                sheet = c;
                return const Text('sheet');
              },
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    Navigator.of(sheet).pop();
    await t.pumpAndSettle();
    expect(
      () => showAbout(sheet, app: app),
      throwsA(
        isA<FlutterError>().having(
          (e) => e.message,
          'message',
          contains('no longer mounted'),
        ),
      ),
    );
  });
}
