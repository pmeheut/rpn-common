/// Flutter renderer for resolved skins: draws the body and keys, hosts the
/// display region, maps touches to key ids.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show DisplayFeatureType;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shortcuts/shortcuts.dart';
import 'package:skin/skin.dart';

import 'src/label_layout.dart';
import 'src/label_sizes.dart';
import 'src/slide_switch.dart';
import 'src/symbol_font.dart';

export 'src/label_layout.dart';
export 'src/label_sizes.dart';
export 'src/segment_lcd.dart';
export 'src/slide_switch.dart';
export 'src/symbol_font.dart';

export 'package:shortcuts/shortcuts.dart';

final _numpad = <LogicalKeyboardKey, String>{
  LogicalKeyboardKey.numpad0: '0',
  LogicalKeyboardKey.numpad1: '1',
  LogicalKeyboardKey.numpad2: '2',
  LogicalKeyboardKey.numpad3: '3',
  LogicalKeyboardKey.numpad4: '4',
  LogicalKeyboardKey.numpad5: '5',
  LogicalKeyboardKey.numpad6: '6',
  LogicalKeyboardKey.numpad7: '7',
  LogicalKeyboardKey.numpad8: '8',
  LogicalKeyboardKey.numpad9: '9',
  LogicalKeyboardKey.numpadDecimal: '.',
  LogicalKeyboardKey.numpadComma: ',',
  LogicalKeyboardKey.numpadAdd: '+',
  LogicalKeyboardKey.numpadSubtract: '-',
  LogicalKeyboardKey.numpadMultiply: '*',
  LogicalKeyboardKey.numpadDivide: '/',
};

/// The [Chord] of a key event, for [ShortcutMap.pressesFor]; null for a bare
/// modifier.
Chord? chordOf(KeyEvent e) {
  final kb = HardwareKeyboard.instance;
  final lk = e.logicalKey;
  if (<LogicalKeyboardKey>{
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
  }.contains(lk)) {
    return null;
  }
  final ctrl = kb.isControlPressed || kb.isMetaPressed, alt = kb.isAltPressed;
  final ch = e.character;
  // Typed characters (Shift is in the character). Option on a Mac and AltGr
  // elsewhere (reported as Ctrl+Alt on Windows) type characters too: "\" is
  // ⌥⇧/ on a French Mac and AltGr-8 on a French PC. With Cmd, or Ctrl
  // without Alt, the character is unreliable, so use the key label.
  final altGr = kb.isControlPressed && alt && !kb.isMetaPressed;
  if (ch != null &&
      ch.length == 1 &&
      ch.codeUnitAt(0) > 32 &&
      ch.codeUnitAt(0) != 127 &&
      (!ctrl || altGr)) {
    return Chord(ch);
  }
  // Numpad keys by name, when no character comes with them.
  final pad = ctrl || alt ? null : _numpad[lk];
  if (pad != null) return Chord(pad);
  final name = lk == LogicalKeyboardKey.numpadEnter ? 'Enter' : lk.keyLabel;
  if (name.isEmpty) return null;
  return Chord(
    name.length == 1 ? name.toLowerCase() : name,
    shift: name.length > 1 && kb.isShiftPressed,
    ctrl: ctrl,
    alt: alt,
  );
}

/// The three legends of a key, supplied by the calculator model.
class KeyLegend {
  const KeyLegend(this.primary, [this.f = '', this.g = '', this.front = '']);
  final String primary, f, g;

  /// A legend printed on the key's front (the HP-67's black h functions, on
  /// the slanted face): drawn in a band across the bottom of the face, in
  /// the skin's `frontBand` and `frontInk` colours. Without a `frontBand`
  /// colour it goes under the primary legend, in its colour.
  final String front;
}

Color skinColor(int argb) => Color(argb);

Rect toRect(SRect r) => Rect.fromLTWH(r.left, r.top, r.width, r.height);

/// Describes the current window for skin resolution.
ScreenInfo screenInfoOf(BuildContext context, Size size, {String name = ''}) {
  final mq = MediaQuery.of(context);
  final pad = mq.padding;
  final platform = kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();
  final desktop = {'macos', 'windows', 'linux'}.contains(platform);
  final hinge = mq.displayFeatures
      .where(
        (f) =>
            f.type == DisplayFeatureType.hinge ||
            f.type == DisplayFeatureType.fold,
      )
      .map(
        (f) =>
            SRect(f.bounds.left, f.bounds.top, f.bounds.width, f.bounds.height),
      )
      .firstOrNull;
  return ScreenInfo(
    width: size.width,
    height: size.height,
    safeArea: SInsets(pad.left, pad.top, pad.right, pad.bottom),
    platform: platform,
    formFactor: desktop
        ? FormFactor.desktop
        : (size.shortestSide >= 600 ? FormFactor.tablet : FormFactor.phone),
    posture: hinge == null ? Posture.flat : Posture.unfolded,
    hinge: hinge,
    name: name,
  );
}

/// Draws [skin] for a screen. With [screen] null, the real window is used.
class SkinView extends StatelessWidget {
  const SkinView({
    super.key,
    required this.skin,
    required this.legends,
    required this.regionBuilder,
    required this.onKey,
    this.screen,
    this.selectedKey,
    this.highlightedKeys = const {},
    this.hints = const {},
    this.showAllHints = false,
    this.model,
    this.switchPosition,
    this.onSwitch,
  });

  /// The model in use, for the skin's slide switches: each `switch` node
  /// shows the first switch [model] has ([Skin.switchFor]). The switches are
  /// drawn when [model], [switchPosition] and [onSwitch] are all given.
  final String? model;

  /// A switch's position now, by its id.
  final int Function(String id)? switchPosition;

  /// A move asked for; false refuses it (the slider stays, with a haptic).
  final bool Function(String id, int position)? onSwitch;

  /// Keyboard shortcut per key id, shown after hovering a key for half a
  /// second (desktop), or on every key while [showAllHints]. Empty on touch
  /// screens.
  final Map<String, String> hints;
  final bool showAllHints;

  /// A key shown outlined (the skin editor's selection).
  final String? selectedKey;

  /// Keys shown outlined in another colour (what a change acts on).
  final Set<String> highlightedKeys;

  final Skin skin;
  final Map<String, KeyLegend> legends;

  /// Builds the content of a named region ("display").
  final Widget Function(BuildContext context, String region, Size size)
  regionBuilder;

  /// A key was pressed: its id and the skin action, if any (e.g. "menu").
  final void Function(String id, String? action) onKey;

  /// Simulated screen (previews); null for the real window.
  final ScreenInfo? screen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final s = screen ?? screenInfoOf(context, box.biggest);
        final r = resolveSkin(skin, s);
        registerLegendFontLicense();
        final base = DefaultTextStyle.of(context).style
            .merge(const TextStyle(fontFamilyFallback: legendFontFallback));
        final scaler = MediaQuery.maybeTextScalerOf(context);
        final above = layoutAboveLabels(r, skin, legends, (text, size) {
          final p = TextPainter(
            text: TextSpan(
              text: _withoutDrawnMarks(text),
              style: base.merge(
                TextStyle(fontSize: size, fontWeight: FontWeight.w600),
              ),
            ),
            textDirection: TextDirection.ltr,
            textScaler: scaler ?? TextScaler.noScaling,
          )..layout();
          final w = p.width;
          p.dispose();
          return w;
        });
        // Under everything drawn here, the bundled symbols' font.
        return DefaultTextStyle(
          style: base,
          child: ColoredBox(
            color: skinColor(skin.color('body', 0xFF303030)),
            child: Stack(
              children: [
                for (final e in r.regions.entries)
                  Positioned.fromRect(
                    rect: toRect(e.value),
                    child: regionBuilder(
                      context,
                      e.key,
                      Size(e.value.width, e.value.height),
                    ),
                  ),
                for (final k in r.keys)
                  Positioned.fromRect(
                    rect: toRect(k.cell),
                    child: _KeyView(
                      k,
                      skin,
                      legends[k.id] ?? KeyLegend(k.id),
                      () => onKey(k.id, skin.keys[k.id]?.action),
                      above: above.labels[k.id],
                      selected: k.id == selectedKey,
                      highlighted: highlightedKeys.contains(k.id),
                      hint: hints[k.id],
                      showHint: showAllHints,
                    ),
                  ),
                for (final h in above.headings)
                  Positioned.fromRect(
                    rect: h.band,
                    child: IgnorePointer(child: BracketHeadingView(h)),
                  ),
                if ((model, switchPosition, onSwitch) case (
                  final m?,
                  final at?,
                  final moved?,
                ))
                  for (final (node, rect) in r.switches)
                    if (skin.switchFor(node.ids, m) case final def?)
                      Positioned.fromRect(
                        rect: toRect(rect),
                        child: SkinSwitch(
                          key: ValueKey('switch-${def.id}'),
                          def: def,
                          skin: skin,
                          position: at(def.id),
                          onChanged: (p) => moved(def.id, p),
                          maxScale: node.maxScale ?? 1.5,
                        ),
                      ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _KeyView extends StatefulWidget {
  const _KeyView(
    this.k,
    this.skin,
    this.legend,
    this.onTap, {
    this.selected = false,
    this.highlighted = false,
    this.hint,
    this.showHint = false,
    this.above,
  });
  final bool selected, highlighted, showHint;

  /// The label above the key, where [layoutAboveLabels] put it.
  final AboveLabel? above;
  final String? hint;
  final ResolvedKey k;
  final Skin skin;
  final KeyLegend legend;
  final VoidCallback onTap;

  @override
  State<_KeyView> createState() => _KeyViewState();
}

class _KeyViewState extends State<_KeyView> {
  bool pressed = false, hovered = false;
  Timer? _hover;

  @override
  void dispose() {
    _hover?.cancel();
    super.dispose();
  }

  void _enter() {
    _hover?.cancel();
    _hover = Timer(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => hovered = true);
    });
  }

  void _exit() {
    _hover?.cancel();
    if (hovered) setState(() => hovered = false);
  }

  /// The shortcut badge at the face's top right corner.
  Widget _badge(String text, double unit) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: unit * 0.06,
      vertical: unit * 0.01,
    ),
    decoration: BoxDecoration(
      color: const Color(0xEE1E1E1E),
      borderRadius: BorderRadius.circular(unit * 0.08),
      border: Border.all(color: const Color(0xFFE0B665), width: 1),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: const Color(0xFFFFFFFF),
        fontSize: math.max(10, unit * 0.2),
        fontWeight: FontWeight.w600,
        height: 1.1,
      ),
    ),
  );

  /// The front legend's band (see [KeyLegend.front]), or nothing when the
  /// skin has no `frontBand` colour (the legend is then under the primary).
  Widget _front(
    String text,
    ({double f, double g, double primary, double long}) sizes,
  ) {
    final band = widget.skin.colors['frontBand'];
    if (band == null) return const SizedBox.shrink();
    final r = widget.skin.styleOf(widget.k.id).radius;
    return Container(
      width: double.infinity,
      height: widget.k.face.height * 0.4,
      decoration: BoxDecoration(
        color: skinColor(band),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(r)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: legendText(
            text,
            TextStyle(
              color: skinColor(widget.skin.colors['frontInk'] ?? 0xFF111111),
              // About the size the f and g labels are drawn at.
              fontSize: math.max(1, sizes.primary * 0.78),
              fontWeight: FontWeight.w600,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.k, skin = widget.skin, legend = widget.legend;
    final st = skin.styleOf(k.id);
    final primary = skin.keys[k.id]?.primary ?? legend.primary;
    final face = skinColor(st.face);
    final radius = BorderRadius.circular(st.radius);
    final sizes = keyFontSizes(k, st);
    final primarySize = primary.characters.length > 3
        ? sizes.long
        : sizes.primary;
    // Face and label positions relative to the key's cell.
    final fl = k.face.left - k.cell.left, ft = k.face.top - k.cell.top;
    // The label above the key, in [color] (for drawn bars, see legendSpans).
    TextStyle labelStyle(int color, double size) => TextStyle(
      color: skinColor(color),
      fontSize: size,
      fontWeight: FontWeight.w600,
    );
    // Keys act on touch-down, like the hardware; the face darkens while held.
    return MouseRegion(
      onEnter: (_) => _enter(),
      onExit: (_) => _exit(),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          setState(() => pressed = true);
          widget.onTap();
        },
        onPointerUp: (_) => setState(() => pressed = false),
        onPointerCancel: (_) => setState(() => pressed = false),
        child: Stack(
          // A label with a span may reach over its neighbours' strips.
          clipBehavior:
              widget.above != null &&
                  (widget.above!.box.left < k.cell.left - 0.5 ||
                      widget.above!.box.width > k.cell.width + 1)
              ? Clip.none
              : Clip.hardEdge,
          children: [
            if (widget.above case final a?)
              Positioned(
                left: a.box.left - k.cell.left,
                top: a.box.top - k.cell.top,
                width: a.box.width,
                height: a.box.height,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        // The style on the Text too, for a label of only a
                        // barred letter (see legendText).
                        style: TextStyle(
                          fontSize: a.fontSize,
                          fontWeight: FontWeight.w600,
                          height: a.bracketed ? 1.0 : null,
                        ),
                        TextSpan(
                          style: TextStyle(
                            fontSize: a.fontSize,
                            fontWeight: FontWeight.w600,
                            height: a.bracketed ? 1.0 : null,
                          ),
                          children: [
                            if (a.f.isNotEmpty)
                              TextSpan(
                                style: TextStyle(color: skinColor(st.legendF)),
                                children: legendSpans(
                                  a.f,
                                  labelStyle(st.legendF, a.fontSize),
                                ),
                              ),
                            if (a.f.isNotEmpty && a.g.isNotEmpty)
                              const TextSpan(text: '   '),
                            if (a.g.isNotEmpty)
                              TextSpan(
                                style: TextStyle(color: skinColor(st.legendG)),
                                children: legendSpans(
                                  a.g,
                                  labelStyle(st.legendG, a.fontSize),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: fl,
              top: ft,
              width: k.face.width,
              height: k.face.height,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [skinColor(st.faceTop ?? st.face), face],
                  ),
                  boxShadow: pressed
                      ? const []
                      : const [
                          BoxShadow(
                            color: Color(0x73000000),
                            blurRadius: 2,
                            offset: Offset(0, 1.5),
                          ),
                        ],
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  color: pressed ? const Color(0x40000000) : null,
                  border: widget.selected
                      ? Border.all(color: const Color(0xFFFF3B6B), width: 3)
                      : widget.highlighted
                      ? Border.all(color: const Color(0xFFFFD54F), width: 3)
                      : null,
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: legendText(
                              legend.front.isNotEmpty &&
                                      !skin.colors.containsKey('frontBand')
                                  ? '$primary\n${legend.front}'
                                  : primary,
                              TextStyle(
                                color: skinColor(st.legend),
                                fontSize: math.max(1, primarySize),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (legend.front.isNotEmpty) _front(legend.front, sizes),
                    if (legend.g.isNotEmpty && !st.gAbove)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(1, 0, 1, 2),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: legendText(
                            legend.g,
                            TextStyle(
                              color: skinColor(st.legendG),
                              fontSize: math.max(1, sizes.g),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (widget.hint case final h? when widget.showHint || hovered)
              Positioned(
                left: fl,
                top: ft,
                width: k.face.width,
                child: Align(
                  alignment: Alignment.topRight,
                  child: FractionalTranslation(
                    translation: const Offset(0.25, -0.45),
                    child: IgnorePointer(child: _badge(h, k.unitFace)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A legend as text; a letter followed by a combining macron (x̄) gets a
/// bar drawn centred over it, since fonts place that mark unreliably (in
/// the macOS system font it sits off to the right). A combining circumflex
/// (x̂) gets a drawn hat the same way: the bundled symbol font has the mark
/// but not the letter, so the pair showed as a missing-glyph box.
///
/// The Text gets the style too: a line holding only a barred letter (a
/// WidgetSpan, no text run) otherwise takes its height from the default text
/// style (14 px), and on a small key that squeezed the main legend (x̄ under
/// 0 on a small folded phone: the 0 drawn at a third of its size).
Widget legendText(String text, TextStyle style) => _marked(text)
    ? Text.rich(
        TextSpan(style: style, children: legendSpans(text, style)),
        style: style,
      )
    : Text(text, style: style);

/// [text] as spans for a [TextSpan] in [style]; see [legendText].
List<InlineSpan> legendSpans(String text, TextStyle style) {
  if (!_marked(text)) return [TextSpan(text: text)];
  final out = <InlineSpan>[];
  final chars = text.characters.toList();
  final plain = StringBuffer();
  for (final c in chars) {
    final mark = c.length > 1 ? c.substring(c.length - 1) : '';
    if (mark == _macron || mark == _hat) {
      if (plain.isNotEmpty) out.add(TextSpan(text: plain.toString()));
      plain.clear();
      out.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: _Barred(c.substring(0, c.length - 1), style, mark == _hat),
        ),
      );
    } else {
      plain.write(c);
    }
  }
  if (plain.isNotEmpty) out.add(TextSpan(text: plain.toString()));
  return out;
}

const _macron = '\u0304';
const _hat = '\u0302';

bool _marked(String text) => text.contains(_macron) || text.contains(_hat);

/// [text] without the marks drawn apart: the letter alone is as wide.
String _withoutDrawnMarks(String text) =>
    text.replaceAll(_macron, '').replaceAll(_hat, '');

class _Barred extends StatelessWidget {
  const _Barred(this.char, this.style, [this.hat = false]);
  final String char;
  final TextStyle style;
  final bool hat;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _BarPainter(char, style, hat),
    child: Text(char, style: style),
  );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.char, this.style, this.hat);
  final String char;
  final TextStyle style;
  final bool hat;

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(
        text: char,
        style: style.merge(
          const TextStyle(fontFamilyFallback: legendFontFallback),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final em = style.fontSize ?? 14;
    final baseline = tp.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    // Above the x-height for a lower-case letter, the cap height otherwise.
    final lower = char.toLowerCase() == char && char.toUpperCase() != char;
    final y = baseline - em * (lower ? 0.6 : 0.8);
    final t = em * 0.08;
    final paint = Paint()..color = style.color ?? const Color(0xFF000000);
    if (hat) {
      // A circumflex: two strokes meeting above the letter's middle.
      // Its feet just above the letter, as close as a font's ŷ.
      final w = size.width, foot = y + em * 0.06, top = foot - em * 0.15;
      canvas.drawPath(
        Path()
          ..moveTo(w * 0.2, foot)
          ..lineTo(w * 0.5, top)
          ..lineTo(w * 0.8, foot),
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = t
          ..strokeJoin = StrokeJoin.miter,
      );
      return;
    }
    canvas.drawRect(
      Rect.fromLTRB(size.width * 0.1, y - t, size.width * 0.9, y),
      paint,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.char != char || old.style != style || old.hat != hat;
}

/// A bracket heading: its word centred in the band, a line on each side
/// at mid-height, and a tick down at each end towards the keys' labels.
class BracketHeadingView extends StatelessWidget {
  const BracketHeadingView(this.h, {super.key});
  final BracketHeading h;

  @override
  Widget build(BuildContext context) {
    // The app's font, as the keys' labels have.
    final style = DefaultTextStyle.of(context).style.merge(
      TextStyle(
        color: skinColor(h.color),
        fontSize: h.fontSize,
        fontWeight: FontWeight.w600,
        height: 1.0,
      ),
    );
    return CustomPaint(
      painter: _BracketPainter(h, style, MediaQuery.maybeTextScalerOf(context)),
    );
  }
}

class _BracketPainter extends CustomPainter {
  _BracketPainter(this.h, this.style, this.scaler);
  final BracketHeading h;
  final TextStyle style;
  final TextScaler? scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(text: h.text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler ?? TextScaler.noScaling,
    )..layout();
    final pad = size.height * 0.25;
    // The word's room: the band less a pad and a gap on each side. Too
    // narrow, or a text that cannot be measured: no heading (the label
    // check reports it).
    final room = size.width - 4 * pad;
    if (room <= 1 || tp.width <= 0) {
      tp.dispose();
      return;
    }
    final k = tp.width > room ? room / tp.width : 1.0;
    final tw = tp.width * k, th = tp.height * k;
    final x0 = (size.width - tw) / 2, y0 = (size.height - th) / 2;
    canvas.save();
    canvas.translate(x0, y0);
    canvas.scale(k);
    tp.paint(canvas, Offset.zero);
    canvas.restore();
    tp.dispose();
    final paint = Paint()
      ..color = style.color!
      ..strokeWidth = math.max(1, size.height * 0.08)
      ..style = PaintingStyle.stroke;
    final y = size.height / 2, gap = style.fontSize! * 0.3;
    final path = Path()
      ..moveTo(pad, size.height)
      ..lineTo(pad, y)
      ..lineTo(math.max(pad, x0 - gap), y)
      ..moveTo(math.min(size.width - pad, x0 + tw + gap), y)
      ..lineTo(size.width - pad, y)
      ..lineTo(size.width - pad, size.height);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_BracketPainter old) =>
      old.h != h || old.style != style || old.scaler != scaler;
}
