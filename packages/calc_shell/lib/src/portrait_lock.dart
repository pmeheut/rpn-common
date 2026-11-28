import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Below this shortest side (logical pixels) a screen is a phone's: any
/// phone, a foldable folded.
const phoneShortestSide = 600.0;

/// The orientations [PhonePortraitLock] asks for on a screen of [size]:
/// upright only on a phone-sized screen (and on every screen when
/// [tablets]), else every orientation (the empty list).
List<DeviceOrientation> portraitLockFor(Size size, {bool tablets = false}) =>
    tablets || size.shortestSide < phoneShortestSide
    ? const [DeviceOrientation.portraitUp]
    : const [];

/// The size of the device's screen in logical pixels, null while unknown.
/// The screen, not the window: in iPad split view, Slide Over or Android
/// multi-window the app's window can be phone-sized on a tablet. On a
/// foldable it is the display in use, so it follows fold and unfold. Read
/// from the first view (the app's implicit view; these apps have one); the
/// view's own size when the platform gives no display size.
Size? screenSizeOf(PlatformDispatcher dispatcher) {
  final views = dispatcher.views;
  if (views.isEmpty) return null;
  final v = views.first;
  final d = v.display;
  final size = d.size.isEmpty || d.devicePixelRatio <= 0
      ? (v.devicePixelRatio <= 0
            ? Size.zero
            : v.physicalSize / v.devicePixelRatio)
      : d.size / d.devicePixelRatio;
  return size.isEmpty ? null : size;
}

/// Keeps phone-sized screens upright: the screen always
/// above the keys, since sideways they are too small. Checked at startup and
/// whenever the window's size changes, so a foldable that opens (a folding
/// phone of 466 x 678 folded, 626 x 890 open) is asked again; only a change of
/// class is sent. On iOS and Android only; elsewhere [child] as is. The
/// lock is not undone at dispose: the widget is meant to wrap the whole app.
///
/// [tablets]: upright on large screens too, for an app whose keyboard is too
/// small sideways even on a tablet. The app's Info.plist (iPhone and iPad
/// lists) and AndroidManifest must allow what this asks for.
class PhonePortraitLock extends StatefulWidget {
  const PhonePortraitLock({
    super.key,
    required this.child,
    this.tablets = false,
  });

  final Widget child;
  final bool tablets;

  @override
  State<PhonePortraitLock> createState() => _PhonePortraitLockState();
}

class _PhonePortraitLockState extends State<PhonePortraitLock>
    with WidgetsBindingObserver {
  List<DeviceOrientation>? _sent;

  bool get _mobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void didUpdateWidget(PhonePortraitLock old) {
    super.didUpdateWidget(old);
    if (old.tablets != widget.tablets) _check();
  }

  @override
  void didChangeMetrics() => _check();

  void _check() {
    if (!_mobile) return;
    final size = screenSizeOf(WidgetsBinding.instance.platformDispatcher);
    // Before the first frame the size may be unknown: ask nothing yet.
    if (size == null) return;
    final want = portraitLockFor(size, tablets: widget.tablets);
    if (_sent != null && listEquals(_sent, want)) return;
    _sent = want;
    SystemChrome.setPreferredOrientations(want);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
