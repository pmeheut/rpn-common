import 'package:material_ui/material_ui.dart';

// The desktop window's size is set by each app's native runner (macOS
// MainFlutterWindow.swift, Windows main.cpp + win32_window.cpp, Linux
// my_application.cc); see this package's README for the family values:
// tall calculators 420x780 (min 340x600), Voyager 900x560 (min 640x400).

/// On a computer the calculator stays upright whatever the window's shape:
/// in a window wider than the calculator it keeps its proportions, centred,
/// instead of switching to the layout of a phone held sideways.
/// [ratio] is width / height of the calculator.
class Upright extends StatelessWidget {
  const Upright({
    super.key,
    required this.child,
    required this.enabled,
    this.ratio = 0.6,
  });

  final Widget child;
  final bool enabled;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxHeight * ratio;
        if (box.maxWidth <= w) return child;
        return Center(
          child: SizedBox(width: w, height: box.maxHeight, child: child),
        );
      },
    );
  }
}

/// MENU under the display, for apps that put it there (Pioneer, Classic);
/// Voyager has it as a key of its keyboard.
class MenuButton extends StatelessWidget {
  const MenuButton({
    super.key,
    required this.onPressed,
    required this.face,
    required this.ink,
  });

  final VoidCallback onPressed;
  final Color face, ink;

  static const height = 28.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: FilledButton.tonal(
      key: const Key('menu'),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        backgroundColor: face,
        foregroundColor: ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      onPressed: onPressed,
      child: const Text(
        'MENU',
        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
      ),
    ),
  );
}

/// The display region: the display, and MENU below it.
Widget displayWithMenu({
  required Widget display,
  required VoidCallback onMenu,
  required Color face,
  required Color ink,
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Expanded(child: display),
    const SizedBox(height: 6),
    MenuButton(onPressed: onMenu, face: face, ink: ink),
  ],
);
