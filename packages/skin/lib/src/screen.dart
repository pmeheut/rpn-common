import 'geometry.dart';

enum FormFactor { phone, tablet, desktop }

enum Posture { flat, folded, unfolded }

/// Everything a skin variant can depend on about the screen it is shown on.
class ScreenInfo {
  const ScreenInfo({
    required this.width,
    required this.height,
    this.safeArea = SInsets.zero,
    this.platform = 'ios',
    this.formFactor = FormFactor.phone,
    this.posture = Posture.flat,
    this.hinge,
    this.name = '',
  });

  /// Logical size of the area the calculator may use (the window).
  final double width, height;

  /// Notch, camera hole, status bar, home indicator, rounded corners.
  final SInsets safeArea;

  /// ios, android, macos, windows, linux, web.
  final String platform;
  final FormFactor formFactor;
  final Posture posture;

  /// The hinge or fold of a foldable, in window coordinates.
  final SRect? hinge;

  /// For previews and tests ("iPhone 17 Pro portrait").
  final String name;

  /// Height divided by width: > 1 is portrait.
  double get aspect => height / width;

  ScreenInfo rotated() => ScreenInfo(
    width: height,
    height: width,
    safeArea: SInsets(
      safeArea.top,
      safeArea.right,
      safeArea.bottom,
      safeArea.left,
    ),
    platform: platform,
    formFactor: formFactor,
    posture: posture,
    name: '$name (rotated)',
  );
}
