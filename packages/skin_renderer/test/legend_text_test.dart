// A legend of only a barred letter (x̄ under the 0 key) is as tall as its
// own text, not as the default 14 px text style: on a small key the taller
// line squeezed the main legend above it.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skin_renderer/skin_renderer.dart';

void main() {
  testWidgets('a barred letter alone keeps its own line height', (
    tester,
  ) async {
    const style = TextStyle(fontSize: 8);
    Future<Size> sizeOf(String text) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: UnconstrainedBox(child: legendText(text, style)),
          ),
        ),
      );
      return tester.getSize(find.byType(RichText).first);
    }

    final plain = await sizeOf('x');
    expect((await sizeOf('x̄')).height, plain.height);
    expect((await sizeOf('x̂')).height, plain.height);
  });

  // x̂ (x and a combining circumflex) showed as a missing-glyph box: the
  // bundled symbol font has the mark but not the letter. The hat is drawn,
  // as the bar over x̄ is, and the mark never reaches a text run.
  test('a letter with a circumflex is drawn apart, the mark left out', () {
    const style = TextStyle(fontSize: 8);
    for (final text in ['x̂', 'x̂ ŷ', 'r x̂']) {
      final spans = legendSpans(text, style);
      expect(spans.whereType<WidgetSpan>(), hasLength(1), reason: text);
      for (final s in spans.whereType<TextSpan>()) {
        expect(s.text, isNot(contains('\u0302')), reason: text);
      }
    }
    expect(legendSpans('ŷ', style), [isA<TextSpan>()]); // precomposed: a glyph
  });

  testWidgets('the hat is painted over the letter', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: legendText('x̂', const TextStyle(fontSize: 20))),
      ),
    );
    final paint = find.descendant(
      of: find.byType(RichText).first,
      matching: find.byType(CustomPaint),
    );
    expect(paint, findsOneWidget);
    expect(
      find.descendant(of: paint, matching: find.text('x')),
      findsOneWidget,
    );
  });
}
