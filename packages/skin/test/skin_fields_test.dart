import 'dart:io';

import 'package:skin/skin.dart';
import 'package:test/test.dart';

void main() {
  // skinFileFields lists the fields accepted at the top of a skin file.
  // It must stay the list Skin.fromJson reads: the fields
  // read on its top-level reader `r`, found in the source (the skin has no
  // writer to round-trip through).
  test('skinFileFields is every top-level field Skin.fromJson reads', () {
    final src = File('lib/src/skin_model.dart').readAsStringSync();
    final start = src.indexOf('factory Skin.fromJson(');
    expect(start, isNonNegative);
    // The body: up to the brace that closes the factory.
    var depth = 0, i = src.indexOf('{', start), end = -1;
    for (; i < src.length; i++) {
      if (src[i] == '{') depth++;
      if (src[i] == '}' && --depth == 0) {
        end = i;
        break;
      }
    }
    final body = src.substring(start, end);
    final read = {
      for (final m in RegExp(
        r"(?<![A-Za-z0-9_.])r\s*\.\s*[A-Za-z]+\(\s*'([A-Za-z]+)'",
      ).allMatches(body))
        m[1]!,
    };
    expect(read, hasLength(greaterThan(8)), reason: 'the scan found $read');
    expect(read, skinFileFields);
  });
}
