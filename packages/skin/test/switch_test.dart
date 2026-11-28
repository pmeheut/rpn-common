import 'dart:convert';

import 'package:skin/skin.dart';
import 'package:test/test.dart';

Skin parse(Map<String, Object?> extra, {Object? layout}) => Skin.fromJson(
  jsonDecode(
    jsonEncode({
      'formatVersion': 1,
      'id': 't',
      'colors': {'legend': '#FFFFFF', 'switchTrack': '#101010'},
      'keyboards': {
        'k': {
          'grid': ['11'],
        },
      },
      'variants': [
        {
          'id': 'v',
          'layout':
              layout ??
              {
                'type': 'column',
                'children': [
                  {
                    'type': 'row',
                    'size': 32,
                    'children': [
                      {'type': 'region', 'id': 'menu'},
                      {
                        'type': 'switch',
                        'switches': ['prgm-run', 'deg-rad'],
                      },
                    ],
                  },
                  {'type': 'keyboard', 'keyboard': 'k'},
                ],
              },
        },
      ],
      ...extra,
    }),
  ) as Map<String, Object?>,
);

const switches = {
  'switches': {
    'prgm-run': {
      'positions': ['PRGM', 'RUN'],
      'state': 'programMode',
      'models': ['hp25'],
    },
    'deg-rad': {
      'positions': ['DEG', 'RAD'],
      'state': 'angle',
      'models': ['hp21'],
      'thumb': '#C0C0C0',
    },
    'prgm-timer-run': {
      'positions': ['PRGM', 'TIMER', 'RUN'],
      'state': 'mode',
    },
  },
};

void main() {
  test('switches parse, and each model finds its own or none', () {
    final s = parse(switches);
    final node = SwitchNode(const ['prgm-run', 'deg-rad']);
    expect(s.switchFor(node.ids, 'hp25')!.id, 'prgm-run');
    expect(s.switchFor(node.ids, 'hp21')!.id, 'deg-rad');
    expect(s.switchFor(node.ids, 'hp31e'), isNull, reason: 'no switch');
    expect(s.switches['prgm-timer-run']!.isFor('anything'), isTrue);
  });

  test('the layout node is placed, at the row\'s end', () {
    final r = resolveSkin(
      parse(switches),
      const ScreenInfo(width: 400, height: 700),
    );
    expect(r.switches, hasLength(1));
    final (node, rect) = r.switches.single;
    expect(node.ids, ['prgm-run', 'deg-rad']);
    expect(rect.height, 32);
    expect(rect.right, closeTo(r.area.right, 1e-6));
  });

  test('colours: tokens of the skin, #hex, or the defaults', () {
    final s = parse(switches);
    final pr = s.switches['prgm-run']!, dr = s.switches['deg-rad']!;
    expect(pr.trackIn(s), 0xFF101010);
    expect(pr.thumbIn(s), SwitchDef.thumbDefault, reason: 'no such token');
    expect(dr.thumbIn(s), 0xFFC0C0C0);
    expect(pr.inkIn(s), 0xFFFFFFFF);
    expect(
      s
          .withColors({'switchTrack': 0xFF223344})
          .switches['prgm-run']!
          .trackIn(s.withColors({'switchTrack': 0xFF223344})),
      0xFF223344,
    );
  });

  test('` goes round the positions', () {
    final d = parse(switches).switches['prgm-timer-run']!;
    expect([d.next(0), d.next(1), d.next(2)], [1, 2, 0]);
  });

  test('errors: one position, unknown switch, bad colour', () {
    expect(
      () => parse({
        'switches': {
          'x': {
            'positions': ['ON'],
            'state': 's',
          },
        },
      }),
      throwsA(isA<SkinFormatException>()),
    );
    expect(() => parse({}), throwsA(isA<SkinFormatException>()));
    expect(
      () => parse({
        'switches': {
          'prgm-run': {
            'positions': ['A', 'B'],
            'state': 's',
            'track': 'noSuchToken',
          },
          'deg-rad': {
            'positions': ['A', 'B'],
            'state': 's',
          },
        },
      }),
      throwsA(isA<SkinFormatException>()),
    );
  });
}
