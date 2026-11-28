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
  });
}
