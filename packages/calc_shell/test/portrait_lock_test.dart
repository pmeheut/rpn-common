import 'package:calc_shell/calc_shell.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const up = ['DeviceOrientation.portraitUp'];

void main() {
  test('phone-sized screens upright, larger ones free', () {
    const portrait = [DeviceOrientation.portraitUp];
    expect(portraitLockFor(const Size(390, 844)), portrait);
    expect(portraitLockFor(const Size(844, 390)), portrait);
    expect(
      portraitLockFor(const Size(466, 678)),
      portrait,
    ); // a folding phone, folded
    expect(portraitLockFor(const Size(626, 890)), isEmpty); // and open
    expect(portraitLockFor(const Size(1180, 820)), isEmpty);
    expect(portraitLockFor(const Size(1180, 820), tablets: true), portrait);
  });

  /// The orientation requests sent, on [platform], for a test.
  List<Object?> recording(WidgetTester tester, TargetPlatform platform) {
    debugDefaultTargetPlatformOverride = platform;
    final sent = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        sent.add(call.arguments);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
      tester.view.display.reset();
    });
    return sent;
  }

  /// The device's screen (and the app's window, full screen) at w x h
  /// logical pixels, [ratio] pixels each.
  Future<void> screen(
    WidgetTester tester,
    double w,
    double h, {
    double ratio = 3,
    Size? window,
  }) async {
    tester.view.display.devicePixelRatio = ratio;
    tester.view.devicePixelRatio = ratio;
    tester.view.display.size = Size(w * ratio, h * ratio);
    tester.view.physicalSize = (window ?? Size(w, h)) * ratio;
    await tester.pump();
  }

  testWidgets('Folding phone folding and unfolding: one request per change', (
    tester,
  ) async {
    final sent = recording(tester, TargetPlatform.iOS);
    await screen(tester, 466, 678);
    await tester.pumpWidget(const PhonePortraitLock(child: SizedBox()));
    expect(sent, [up]);
    await screen(tester, 466, 670); // same class: nothing sent
    expect(sent, hasLength(1));
    await screen(tester, 626, 890); // unfolded
    expect(sent.last, isEmpty);
    await screen(tester, 890, 626); // turned, still a tablet
    expect(sent, hasLength(2));
    await screen(tester, 466, 678); // folded again
    expect(sent, [up, [], up]);
  });

  for (final (name, outer, inner) in [
    ('Pixel Fold', const Size(412, 915), const Size(673, 841)),
    ('Galaxy Fold', const Size(412, 915), const Size(884, 1104)),
  ]) {
    testWidgets('$name: outer screen upright, inner one free', (tester) async {
      final sent = recording(tester, TargetPlatform.android);
      await screen(tester, outer.width, outer.height, ratio: 2.625);
      await tester.pumpWidget(const PhonePortraitLock(child: SizedBox()));
      expect(sent, [up]);
      await screen(tester, inner.width, inner.height, ratio: 2.625);
      expect(sent, [up, []]);
      await screen(tester, outer.width, outer.height, ratio: 2.625);
      expect(sent, [up, [], up]);
    });
  }

  testWidgets('split view on a tablet: the screen counts, not the window', (
    tester,
  ) async {
    final sent = recording(tester, TargetPlatform.iOS);
    await screen(tester, 1180, 820, ratio: 2, window: const Size(320, 820));
    await tester.pumpWidget(const PhonePortraitLock(child: SizedBox()));
    expect(sent, [[]]);
  });

  testWidgets('no display size: the window is measured', (tester) async {
    final sent = recording(tester, TargetPlatform.android);
    tester.view.display.size = Size.zero;
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(780, 1688);
    await tester.pumpWidget(const PhonePortraitLock(child: SizedBox()));
    expect(sent, [up]);
  });

  testWidgets('size unknown before the first frame: nothing asked', (
    tester,
  ) async {
    final sent = recording(tester, TargetPlatform.iOS);
    tester.view.display.size = Size.zero;
    tester.view.physicalSize = Size.zero;
    await tester.pumpWidget(const PhonePortraitLock(child: SizedBox()));
    expect(sent, isEmpty);
  });

  testWidgets('tablets: upright everywhere, and asked again when it changes', (
    tester,
  ) async {
    final sent = recording(tester, TargetPlatform.android);
    await screen(tester, 1180, 820, ratio: 2);
    await tester.pumpWidget(
      const PhonePortraitLock(tablets: true, child: SizedBox()),
    );
    expect(sent, [up]);
    await tester.pumpWidget(const PhonePortraitLock(child: SizedBox()));
    expect(sent, [up, []]);
  });

  testWidgets('on a computer nothing is asked', (tester) async {
    final sent = recording(tester, TargetPlatform.macOS);
    await tester.pumpWidget(const PhonePortraitLock(child: SizedBox()));
    expect(sent, isEmpty);
  });
}
