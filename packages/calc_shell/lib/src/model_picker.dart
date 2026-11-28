import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

/// One calculator of an app, as the model pickers show it.
typedef ModelChoice = ({String id, String name});

/// The quick model switch (family rule, 2026-11-26): tapping the
/// calculator's name on the readable display opens this popup at [at] (a
/// global position, e.g. `TapUpDetails.globalPosition`), with the models
/// listed and [current] checked. Completes with the chosen id, or null.
Future<String?> showModelPicker(
  BuildContext context, {
  required Offset at,
  required List<ModelChoice> models,
  required String current,
}) {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final local = overlay.globalToLocal(at);
  return showMenu<String>(
    context: context,
    position: RelativeRect.fromRect(
      local & const Size(1, 1),
      Offset.zero & overlay.size,
    ),
    items: [
      for (final m in models)
        CheckedPopupMenuItem(
          key: Key('pick-model-${m.id}'),
          value: m.id,
          checked: m.id == current,
          child: Text(m.name),
        ),
    ],
  );
}

/// MENU → Calculator's model choice (family rule, 2026-11-26): wrapping
/// chips, so every name reads in full on any width (a segmented button
/// cuts them). Chip keys are `model-<id>`.
class ModelChips extends StatelessWidget {
  const ModelChips({
    super.key,
    required this.models,
    required this.current,
    required this.onSelected,
  });

  final List<ModelChoice> models;
  final String current;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final m in models)
          ChoiceChip(
            key: Key('model-${m.id}'),
            label: Text(m.name),
            selected: m.id == current,
            onSelected: (_) {
              if (m.id != current) onSelected(m.id);
            },
          ),
      ],
    ),
  );
}

/// The calculator's name on the readable display, with a ▾ (family rule,
/// 2026-11-26): tapping it, or Enter or Space when it has the keyboard
/// focus, opens [showModelPicker]; [onSelected] gets the chosen id. A
/// screen reader reads it as a button. Drawn in the surrounding text
/// style; [arrowColor] tints the ▾. Without [models] it is the plain name.
class ModelNameButton extends StatefulWidget {
  const ModelNameButton({
    super.key,
    required this.name,
    required this.models,
    required this.current,
    required this.onSelected,
    this.arrowColor,
  });

  final String name;
  final List<ModelChoice> models;
  final String current;
  final ValueChanged<String>? onSelected;
  final Color? arrowColor;

  @override
  State<ModelNameButton> createState() => _ModelNameButtonState();
}

class _ModelNameButtonState extends State<ModelNameButton> {
  bool _focused = false;
  final _node = FocusNode(debugLabel: 'model-name');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  Future<void> _open([Offset? at]) async {
    // From the keyboard or a screen reader: under the name.
    final box = context.findRenderObject() as RenderBox?;
    final where =
        at ??
        (box == null
            ? Offset.zero
            : box.localToGlobal(Offset(0, box.size.height)));
    final id = await showModelPicker(
      context,
      at: where,
      models: widget.models,
      current: widget.current,
    );
    // Opened from the keyboard: the keys go back to what holds them (the
    // calculator), not to the name.
    if (mounted && _node.hasFocus) _returnFocus();
    if (id != null && id != widget.current) widget.onSelected?.call(id);
  }

  /// Focus to the nearest focusable ancestor that is not a scope; else let go.
  void _returnFocus() {
    for (var n = _node.parent; n != null; n = n.parent) {
      if (n is! FocusScopeNode && n.canRequestFocus && !n.skipTraversal) {
        n.requestFocus();
        return;
      }
    }
    _node.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final name = Text(
      widget.name,
      softWrap: false,
      overflow: TextOverflow.clip,
    );
    // Nothing to switch to: the name alone, without the arrow.
    if (widget.onSelected == null || widget.models.length < 2) return name;
    final ink = DefaultTextStyle.of(context).style.color;
    return Semantics(
      button: true,
      label: '${widget.name}, change calculator',
      excludeSemantics: true,
      onTap: _open,
      child: FocusableActionDetector(
        focusNode: _node,
        mouseCursor: SystemMouseCursors.click,
        // Here, not only in the app's shortcuts: the app's own key handler
        // above (a calculator's Enter key) would take them first.
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => _open(),
          ),
        },
        child: GestureDetector(
          key: const Key('model-name'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _open(d.globalPosition),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              border: Border.all(
                color: _focused
                    ? (ink ?? const Color(0xFF000000))
                    : const Color(0x00000000),
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: name),
                Icon(
                  Icons.arrow_drop_down,
                  // The height of a line of the name: never taller than the row.
                  size:
                      (DefaultTextStyle.of(context).style.fontSize ?? 14) * 1.2,
                  color: widget.arrowColor ?? ink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
