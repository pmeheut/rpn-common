import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rpn_menu_bar/rpn_menu_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('encode: ids are the callbacks\' indexes, in order', () {
    final log = <String>[];
    final callbacks = <VoidCallback>[];
    final encoded = NativeMenuBar.encode([
      NativeMenu('&File', [
        NativeAction('Save', () => log.add('save'), shortcut: 'Ctrl+S'),
        const NativeDivider(),
        const NativeClose('E&xit'),
      ]),
      NativeMenu('&View', [
        NativeSubmenu('Model', [
          NativeChoice('A', () => log.add('a'), checked: true),
          NativeChoice('B', () => log.add('b')),
        ]),
      ]),
    ], callbacks);
    expect(encoded, [
      {
        'title': '&File',
        'items': [
          {
            'kind': 'action',
            'title': 'Save',
            'shortcut': 'Ctrl+S',
            'enabled': true,
            'id': 0,
          },
          {'kind': 'divider'},
          {'kind': 'close', 'title': 'E&xit', 'shortcut': 'Alt+F4'},
        ],
      },
      {
        'title': '&View',
        'items': [
          {
            'kind': 'submenu',
            'title': 'Model',
            'enabled': true,
            'items': [
              {
                'kind': 'choice',
                'title': 'A',
                'checked': true,
                'radio': true,
                'id': 1,
              },
              {
                'kind': 'choice',
                'title': 'B',
                'checked': false,
                'radio': true,
                'id': 2,
              },
            ],
          },
        ],
      },
    ]);
    for (final c in callbacks) {
      c();
    }
    expect(log, ['save', 'a', 'b']);
  });

  group('NativeMenuBar', () {
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('rpn_menu_bar');
    late List<Map> sent;
    var fail = false;
    setUp(() {
      NativeMenuBar.reset();
      sent = [];
      fail = false;
      m.setMockMethodCallHandler(channel, (call) async {
        if (fail) throw PlatformException(code: 'bad_menu');
        sent.add(call.arguments as Map);
        return null;
      });
    });
    Future<void> select(int generation, int id) => m.handlePlatformMessage(
      'rpn_menu_bar',
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('select', {'generation': generation, 'id': id}),
      ),
      (_) {},
    );
    List<NativeMenu> edit(VoidCallback undo, {bool enabled = true}) => [
      NativeMenu('&Edit', [NativeAction('Undo', undo, enabled: enabled)]),
    ];
    List titles(Map s) => [for (final x in s['menus'] as List) x['title']];

    test('sends only changes; select runs the newest callback', () async {
      var hits = '';
      await NativeMenuBar.set(#a, edit(() => hits += '1'));
      await NativeMenuBar.set(#a, edit(() => hits += '2'));
      expect(sent, hasLength(1));
      await select(sent.last['generation'] as int, 0);
      expect(hits, '2');
      await NativeMenuBar.set(#a, edit(() {}, enabled: false));
      expect(sent, hasLength(2));
    });

    test(
      'a choice from an earlier menu still runs; very old ones not',
      () async {
        var hits = '';
        await NativeMenuBar.set(#a, edit(() => hits += '1'));
        final g1 = sent.last['generation'] as int;
        await NativeMenuBar.set(#a, [
          NativeMenu('&View', [NativeAction('Zoom', () => hits += '2')]),
        ]);
        await select(g1, 0); // chosen in the menu open while it changed
        expect(hits, '1');
        for (var i = 0; i < 8; i++) {
          await NativeMenuBar.set(
            #a,
            edit(() => hits += '3', enabled: i.isOdd),
          );
        }
        await select(g1, 0); // too long ago
        expect(hits, '1');
      },
    );

    test(
      'a screen swap: the newest owner shows, the last one clears',
      () async {
        await NativeMenuBar.set(#stale, [const NativeMenu('Old', [])]);
        await NativeMenuBar.set(#fresh, [const NativeMenu('New', [])]);
        await NativeMenuBar.release(#stale);
        expect(
          [for (final s in sent) titles(s)],
          [
            ['Old'],
            ['New'],
          ],
        );
        await NativeMenuBar.release(#fresh);
        expect(titles(sent.last), isEmpty);
      },
    );

    test('a menu open while two newer ones came: its choice runs', () async {
      var hits = '';
      // 5 shown and open; 6 and 7 sent meanwhile (the window keeps 5 until
      // it closes, then the choice made in 5 arrives).
      await NativeMenuBar.set(#a, edit(() => hits += '5'));
      final g5 = sent.last['generation'] as int;
      await NativeMenuBar.set(#a, edit(() => hits += '6', enabled: false));
      await NativeMenuBar.set(#a, edit(() => hits += '7'));
      expect(sent.last['generation'], g5 + 2);
      await select(g5, 0);
      expect(hits, '5');
    });

    test('a window gone: the same menus are sent again', () async {
      await NativeMenuBar.set(#a, edit(() {}));
      await m.handlePlatformMessage(
        'rpn_menu_bar',
        const StandardMethodCodec().encodeMethodCall(const MethodCall('lost')),
        (_) {},
      );
      await NativeMenuBar.set(#a, edit(() {}));
      expect(sent, hasLength(2));
    });

    test('menus not shown after an error are sent again', () async {
      fail = true;
      await expectLater(
        NativeMenuBar.set(#a, edit(() {})),
        throwsA(isA<PlatformException>()),
      );
      fail = false;
      await NativeMenuBar.set(#a, edit(() {}));
      expect(sent, hasLength(1));
    });
  });
}
