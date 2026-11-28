import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skin/skin.dart';
import 'package:skin_renderer/skin_renderer.dart';

final skin = Skin.fromJson(
  jsonDecode(
    jsonEncode({
      'formatVersion': 1,
      'id': 't',
      'colors': {'legend': '#FFFFFF'},
      'keyboards': {
        'k': {
          'grid': ['11'],
        },
      },
      'switches': {
        'prgm-run': {
          'positions': ['PRGM', 'RUN'],
          'state': 'programMode',
          'models': ['hp25'],
        },
      },
      'variants': [
        {
          'id': 'v',
          'layout': {
            'type': 'column',
            'children': [
              {
                'type': 'row',
                'size': 32,
                'children': [
                  {'type': 'region', 'id': 'menu'},
                  {'type': 'switch', 'switch': 'prgm-run'},
                ],
              },
              {'type': 'keyboard', 'keyboard': 'k'},
            ],
          },
        },
      ],
    }),
  ) as Map<String, Object?>,
);

Widget view(String model, List<(String, int)> moves, {int at = 1}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: SkinView(
        skin: skin,
        legends: const {},
        regionBuilder: (_, _, _) => const SizedBox(),
        onKey: (_, _) {},
        screen: const ScreenInfo(width: 400, height: 600),
        model: model,
        switchPosition: (_) => at,
        onSwitch: (id, p) {
          moves.add((id, p));
          return true;
        },
      ),
    );

void main() {
  testWidgets('SkinView draws the model\'s switch and reports moves', (
    t,
  ) async {
    final moves = <(String, int)>[];
    await t.pumpWidget(view('hp25', moves));
    expect(find.byType(SkinSwitch), findsOneWidget);
    await t.tap(find.text('PRGM'));
    expect(moves, [('prgm-run', 0)]);
  });

  testWidgets('a model without the switch shows none', (t) async {
    await t.pumpWidget(view('hp21', []));
    expect(find.byType(SkinSwitch), findsNothing);
  });
}
