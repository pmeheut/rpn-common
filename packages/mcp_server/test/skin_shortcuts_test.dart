import 'dart:convert';
import 'dart:io';

import 'package:mcp_server/family_tools.dart';
import 'package:mcp_server/mcp_server.dart';
import 'package:skin/skin.dart';
import 'package:test/test.dart';

class _Target implements SkinTarget {
  @override
  final skinDoc = SkinDocument(
    name: 'Mine',
    baseId: 'voyager-default',
    base: jsonDecode(
      File('../skin/test/fixtures/voyager-default.json').readAsStringSync(),
    ) as Map<String, Object?>,
  );
  @override
  void skinDocChanged() {}
  @override
  String get layoutShown => 'phone-upright';
}

void main() {
  // Pioneer, 2026-11-27: Gemma wrote shortcuts."1/x", quotes included, and
  // change_skin took it: a function named "1/x" with its quotes, no key.
  group('keyboard keys in change_skin', () {
    late _Target h;
    late McpTool change;
    setUp(() {
      h = _Target();
      change = skinTools(
        h,
        keyboardFunctions: () => ['1/x', 'SIN', 'ENTER', '÷'],
      ).firstWhere((t) => t.name == 'change_skin');
    });
    Object? set(String path, Object? value) =>
        change.handler({'path': path, 'value': value, 'label': 'x'});

    test('a function of the keyboard takes keys, by its path or the map', () {
      set('shortcuts.1/x', ['k']);
      set('shortcuts', {
        '1/x': ['k'],
        'SIN': ['ctrl+s', 'alt+Enter'],
        '/': [], // an alias of ÷
      });
      expect(h.skinDoc.skin.shortcuts, {
        '1/x': ['k'],
        'SIN': ['ctrl+s', 'alt+Enter'],
        '/': <String>[],
      });
    });

    test('a function not on the keyboard is refused, and named', () {
      for (final (path, value) in [
        ('shortcuts."1/x"', ['k']),
        (
          'shortcuts',
          {
            '"1/x"': ['k'],
          },
        ),
        (
          'shortcuts',
          {
            'TAN': ['t'],
          },
        ),
      ]) {
        expect(
          () => set(path, value),
          throwsA(
            isA<McpToolError>().having(
              (e) => e.message,
              'message',
              allOf(contains('no function'), contains('1/x, ENTER')),
            ),
          ),
          reason: path,
        );
      }
      expect(h.skinDoc.changes, isEmpty);
    });

    test('a chord that is not one is refused', () {
      for (final v in [
        ['ctrl+'],
        [7],
        'k',
      ]) {
        expect(
          () => set('shortcuts.1/x', v),
          throwsA(isA<McpToolError>()),
          reason: '$v',
        );
      }
      expect(h.skinDoc.changes, isEmpty);
    });

    test('a chord of the menu bar is refused, and named', () {
      for (final c in ['ctrl+z', 'ctrl+Z', 'ctrl+c', 'ctrl+,']) {
        expect(
          () => set('shortcuts.1/x', [c]),
          throwsA(
            isA<McpToolError>().having(
              (e) => e.message,
              'message',
              contains('menu bar'),
            ),
          ),
          reason: c,
        );
      }
      expect(h.skinDoc.changes, isEmpty);
    });

    test('keys already set are not judged again', () {
      final d = h.skinDoc;
      d.set(
        ['shortcuts'],
        {
          'OLD': ['o'],
        },
        'by hand',
      );
      set('shortcuts.SIN', ['s']);
      expect(d.skin.shortcuts.keys, containsAll(['OLD', 'SIN']));
    });
  });

  group('fields of the skin file', () {
    test('a field the format lacks is refused; theme points to settings', () {
      final h = _Target();
      final change = skinTools(h).firstWhere((t) => t.name == 'change_skin');
      Object? set(String path, Object? v) =>
          change.handler({'path': path, 'value': v, 'label': 'x'});
      expect(
        () => set('theme', 'dark'),
        throwsA(
          isA<McpToolError>().having(
            (e) => e.message,
            'message',
            allOf(contains('no field "theme"'), contains('change_setting')),
          ),
        ),
      );
      expect(
        () => set('Colors.body', '#00FF00'),
        throwsA(
          isA<McpToolError>().having(
            (e) => e.message,
            'message',
            contains('colors, keyStyles'),
          ),
        ),
      );
      expect(h.skinDoc.changes, isEmpty);
      set('colors.body', '#006400'); // a known one still works
      expect(h.skinDoc.changes, hasLength(1));
    });
  });
}
