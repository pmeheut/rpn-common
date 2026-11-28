import 'package:calc_shell/calc_shell.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<List<Object?>> tapOn(TargetPlatform p) async {
    final sent = <Object?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') sent.add(call.arguments);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    debugDefaultTargetPlatformOverride = p;
    try {
      keyTap();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    await Future<void>.delayed(Duration.zero);
    return sent;
  }

  test('Android gets the keyboard-key tap', () async {
    expect(await tapOn(TargetPlatform.android), [
      'HapticFeedbackType.lightImpact',
    ]);
  });

  test('the iPhone keeps its selection tick', () async {
    expect(await tapOn(TargetPlatform.iOS), [
      'HapticFeedbackType.selectionClick',
    ]);
  });
}
