import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:skin/skin.dart';

/// A skin's slide switch (PRGM–RUN, DEG–RAD, PRGM–TIMER–RUN), drawn at
/// [position]. It holds no state: [onChanged] is asked for a new position
/// and returns whether the app took it (Classic refuses while a program
/// runs); a refused move gives a short haptic and the slider stays.
///
/// A tap on a label goes to that position; a tap on the track to the next
/// one (wrapping around); a drag moves one stop in its direction (by its
/// distance or its speed). With the keyboard (Tab to it): ← and → move one
/// stop, Space and Enter go to the next. Tapping does not take the focus,
/// so the calculator keeps the keyboard.
class SkinSwitch extends StatefulWidget {
  const SkinSwitch({
    super.key,
    required this.def,
    required this.skin,
    required this.position,
    required this.onChanged,
    this.maxScale = 1.5,
  });

  final SwitchDef def;
  final Skin skin;
  final int position;
  final bool Function(int position) onChanged;

  /// Largest size, as a multiple of the natural one.
  final double maxScale;

  /// The natural size of the track, a stop being [stop] wide.
  static const height = 20.0, stop = 22.0, labelSize = 13.0, gap = 6.0;

  /// A stop of a switch of three or more positions: its label's width.
  static const wideStop = 52.0;

  @override
  State<SkinSwitch> createState() => _SkinSwitchState();
}

class _SkinSwitchState extends State<SkinSwitch> {
  final _focus = FocusNode(skipTraversal: false);
  var _focused = false;
  double _drag = 0;

  SwitchDef get def => widget.def;
  Skin get skin => widget.skin;
  int get position => widget.position;
  double get maxScale => widget.maxScale;
  static const height = SkinSwitch.height,
      stop = SkinSwitch.stop,
      labelSize = SkinSwitch.labelSize,
      gap = SkinSwitch.gap,
      wideStop = SkinSwitch.wideStop;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _go(int to) {
    if (to == position) return;
    if (!widget.onChanged(to)) HapticFeedback.heavyImpact();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final n = def.positions.length;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowLeft) {
      if (position > 0) _go(position - 1);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      if (position < n - 1) _go(position + 1);
    } else if (k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter) {
      _go(def.next(position));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final ink = Color(def.inkIn(skin));
    final track = Color(def.trackIn(skin));
    final thumb = Color(def.thumbIn(skin));
    final n = def.positions.length;
    final label = TextStyle(
      color: ink,
      fontSize: labelSize,
      fontWeight: FontWeight.w600,
    );
    Widget text(int i) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _go(i),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: gap / 2),
        child: Text(def.positions[i], style: label, maxLines: 1),
      ),
    );
    Widget slider({required double width, required int stops}) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _go(def.next(position)),
          onHorizontalDragStart: (_) => _drag = 0,
          onHorizontalDragUpdate: (d) => _drag += d.primaryDelta ?? 0,
          onHorizontalDragEnd: (d) {
            // A third of a stop, or a flick.
            final v = d.primaryVelocity ?? 0;
            final dir = _drag.abs() >= width / stops / 3 ? _drag.sign : v.sign;
            if (dir < 0 && position > 0) _go(position - 1);
            if (dir > 0 && position < n - 1) _go(position + 1);
          },
          child: Container(
            width: width,
            height: height,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: track,
              borderRadius: BorderRadius.circular(3),
              // The keyboard focus: a ring in the ink colour.
              border: _focused ? Border.all(color: ink, width: 1.5) : null,
            ),
            alignment: Alignment(n == 1 ? 0 : -1 + 2 * position / (n - 1), 0),
            child: Container(
              width: (width - 4) / stops,
              decoration: BoxDecoration(
                color: thumb,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        );

    // Two positions: LEFT [==  ] RIGHT. More (the HP-55's PRGM–TIMER–RUN):
    // the labels on one line, each over its stop of the track.
    final natural = n == 2 ? height : height + labelSize * 1.5;
    final Widget row = n == 2
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              text(0),
              slider(width: stop * 2, stops: 2),
              text(1),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < n; i++)
                    SizedBox(
                      width: wideStop,
                      child: FittedBox(fit: BoxFit.scaleDown, child: text(i)),
                    ),
                ],
              ),
              slider(width: wideStop * n, stops: n),
            ],
          );

    return Semantics(
      label: '${def.positions.join('–')} switch',
      value: def.positions[position],
      increasedValue: position < n - 1 ? def.positions[position + 1] : null,
      decreasedValue: position > 0 ? def.positions[position - 1] : null,
      onIncrease: position < n - 1 ? () => _go(position + 1) : null,
      onDecrease: position > 0 ? () => _go(position - 1) : null,
      onTap: () => _go(def.next(position)),
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _key,
        onFocusChange: (f) => setState(() => _focused = f),
        child: LayoutBuilder(
          builder: (context, box) {
            // Natural size, up to maxScale, smaller when the place is.
            var h = natural * maxScale;
            if (box.maxHeight.isFinite) h = math.min(h, box.maxHeight);
            return Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                height: h,
                child: FittedBox(
                  alignment: Alignment.centerRight,
                  child: ExcludeSemantics(child: row),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
