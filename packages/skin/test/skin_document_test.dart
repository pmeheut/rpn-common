import 'dart:convert';
import 'dart:io';

import 'package:skin/skin.dart';
import 'package:test/test.dart';

Map<String, Object?> baseJson() =>
    jsonDecode(File('test/fixtures/voyager-default.json').readAsStringSync())
        as Map<String, Object?>;

SkinDocument doc() =>
    SkinDocument(name: 'Mine', baseId: 'voyager-default', base: baseJson());

const gSize = ['keyStyles', 'default', 'gSize'];

void main() {
  test('a change applies, undo and redo walk the list', () {
    final d = doc();
    expect(d.skin.styleOf('11').gSize, 0.22);
    d.set(gSize, 0.18, 'g labels: size 22 % → 18 %');
    expect(d.skin.styleOf('11').gSize, 0.18);
    expect(d.changes.single.before, isNull); // default value, not in file
    d.undo();
    expect(d.skin.styleOf('11').gSize, 0.22);
    expect(d.canRedo, isTrue);
    d.redo();
    expect(d.skin.styleOf('11').gSize, 0.18);
    d.undo();
    d.set(['colors', 'key'], '#000000', 'Keys: black');
    expect(d.canRedo, isFalse); // a new change empties redo
  });

  test('switching off, replaced-by-later, delete and restore', () {
    final d = doc();
    d.set(gSize, 0.18, 'a');
    d.set(['colors', 'body'], '#000000', 'b');
    d.set(gSize, 0.15, 'c');
    expect(d.isReplaced(0), isTrue);
    expect(d.isReplaced(1), isFalse);
    d.setEnabled(2, false);
    expect(d.isReplaced(0), isFalse);
    expect(d.skin.styleOf('11').gSize, 0.18);
    final gone = d.delete([0, 1]);
    expect(d.changes.single.label, 'c');
    expect(d.skin.color('body'), 0xFF34383D);
    d.restore(gone);
    expect([for (final c in d.changes) c.label], ['a', 'b', 'c']);
    expect(d.skin.color('body'), 0xFF000000);
  });

  test('a key named by its number gets a new entry', () {
    final d = doc();
    d.set(['keys', 36, 'primary'], 'ENT', 'ENTER renamed');
    expect(d.valueAt(['keys', '36', 'primary']), 'ENT');
    expect(d.valueAt(['keys', 36, 'primary']), 'ENT');
    d.set(['keyStyles', 'orange'], {'face': '#F08020'}, 'orange style');
    d.set(['keys', 36, 'style'], 'orange', 'ENTER orange');
    expect(d.skin.keys['36']?.style, 'orange');
    // A key's own colour, over its style; a misspelt field is refused.
    d.set(['keys', 35, 'face'], '#2060C0', 'blue key');
    expect(d.skin.styleOf('35').face, 0xFF2060C0);
    expect(d.skin.styleOf('35').faceTop, isNull);
    expect(d.skin.styleOf('34').face, isNot(0xFF2060C0));
    expect(
      () => d.set(['keys', 35, 'colour'], '#2060C0', 'bad'),
      throwsA(isA<SkinEditException>()),
    );
  });

  test('an invalid change is refused and nothing changes', () {
    final d = doc();
    expect(
      () => d.set(['colors', 'key'], 'not a colour', 'bad'),
      throwsA(isA<SkinEditException>()),
    );
    expect(d.changes, isEmpty);
    expect(
      () => d.set(['variants', 9, 'id'], 'x', 'bad'),
      throwsA(isA<SkinEditException>()),
    );
    // Label sizes are fractions of a height: 10 would fill ten keys.
    for (final v in [10, 0, -0.2]) {
      expect(
        () => d.set(['keyStyles', 'default', 'gSize'], v, 'bad'),
        throwsA(isA<SkinEditException>()),
      );
    }
    d.set(['keyStyles', 'default', 'gSize'], 0.18, 'g smaller');
    d.undo();
    // A grid row that breaks a key rectangle.
    final row = (d.valueAt(['keyboards', 'portrait', 'grid', 0]) as String);
    expect(
      () => d.set(
        ['keyboards', 'portrait', 'grid', 0],
        row.replaceFirst(RegExp(r'^\S+'), '36'),
        'bad',
      ),
      throwsA(isA<SkinEditException>()),
    );
  });

  test('switching off is refused when the rest depends on it', () {
    final d = doc();
    d.set(['colors', 'accent'], '#FF0000', 'new token');
    d.set(['keyStyles', 'f', 'face'], 'accent', 'f key uses it');
    expect(() => d.setEnabled(0, false), throwsA(isA<SkinEditException>()));
    expect(d.changes[0].enabled, isTrue);
  });

  test('merge, snapshots and the file round trip', () {
    final d = doc();
    d.set(gSize, 0.18, 'a');
    d.saveSnapshot('Try A');
    d.set(['colors', 'body'], '#000000', 'b');
    d.loadSnapshot('Try A');
    expect(d.changes.length, 1);
    final again = SkinDocument.fromJson(
      jsonDecode(jsonEncode(d.toJson())) as Map<String, Object?>,
      (id) => id == 'voyager-default' ? baseJson() : null,
    );
    expect(again.skin.styleOf('11').gSize, 0.18);
    expect(again.snapshots.keys, ['Try A']);
    again.merge();
    expect(again.changes, isEmpty);
    expect(again.skin.styleOf('11').gSize, 0.18);
    expect(again.toJson()['inlineBase'], isNotNull);
  });

  test(
    'rebase keeps the changes and switches off those that no longer apply',
    () {
      final d = doc();
      d.set(gSize, 0.18, 'a');
      d.set(['keyStyles', 'f', 'face'], 'gold', 'f key in gold');
      final newer = baseJson();
      (newer['colors'] as Map)['body'] = '#111111';
      (newer['colors'] as Map).remove('gold');
      for (final st in (newer['keyStyles'] as Map).values) {
        (st as Map).remove('legendF');
      }
      final off = d.rebase(newer);
      expect([for (final c in off) c.label], ['f key in gold']);
      expect(d.skin.color('body'), 0xFF111111);
      expect(d.skin.styleOf('11').gSize, 0.18);
    },
  );

  test('a dragged slider amends its own last change', () {
    final d = doc();
    d.set(gSize, 0.20, 'g 20');
    d.set(gSize, 0.18, 'g 18', amendLast: true);
    d.set(gSize, 0.16, 'g 16', amendLast: true);
    expect(d.changes.single.label, 'g 16');
    expect(d.changes.single.before, isNull);
    d.set(['colors', 'body'], '#000000', 'b');
    d.set(gSize, 0.15, 'g 15', amendLast: true); // last is another path
    expect(d.changes.length, 3);
  });

  test('a layout is named by its id, wherever it is in the list', () {
    final d = doc();
    const path = ['variants', '@phone-upright', 'padding'];
    d.set(path, [20, 8, 20, 6], 'wider margins');
    final v = d.skin.variants.firstWhere((v) => v.id == 'phone-upright');
    expect(v.padding.left, 20);
    expect(
      () => d.set(['variants', '@nope', 'padding'], [1, 1, 1, 1], 'bad'),
      throwsA(isA<SkinEditException>()),
    );
  });
}
