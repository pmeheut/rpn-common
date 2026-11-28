import 'package:material_ui/material_ui.dart';

/// Every MENU page: an arrow at the top left goes back
/// one page; an × at the top right closes MENU and its pages altogether.

/// Back one page: by default the page or sheet is closed, uncovering the one
/// under it.
class BackArrow extends StatelessWidget {
  const BackArrow({this.onPressed, super.key});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.arrow_back),
    tooltip: 'Back',
    onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
  );
}

/// Straight back to the calculator: by default every page and sheet above
/// it is closed.
class CloseAll extends StatelessWidget {
  const CloseAll({this.onPressed, super.key});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.close),
    tooltip: 'Close',
    onPressed: onPressed ?? () => closeAll(context),
  );
}

/// Closes every page and sheet over the calculator.
void closeAll(BuildContext context) =>
    Navigator.of(context).popUntil((r) => r.isFirst);

/// The top row of a MENU page drawn in a sheet: the back arrow (unless
/// [back] is false), the title (with an optional line under it), [actions],
/// then the × when [onClose] is given.
class PageHeader extends StatelessWidget {
  const PageHeader(
    this.title, {
    this.subtitle,
    this.back = true,
    this.onBack,
    this.onClose,
    this.actions = const [],
    super.key,
  });

  final String title;
  final String? subtitle;
  final bool back;
  final VoidCallback? onBack, onClose;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(back ? 4 : 20, 4, 8, 4),
      child: Row(
        children: [
          if (back) ...[BackArrow(onPressed: onBack), const SizedBox(width: 4)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: t.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle case final s?)
                  Text(
                    s,
                    style: t.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          ...actions,
          if (onClose != null) CloseAll(onPressed: onClose),
        ],
      ),
    );
  }
}
