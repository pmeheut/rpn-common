# rpn_menu_bar

A native Win32 menu bar for a Flutter window (Windows only), the family's
first native code. Dart describes the menus (`NativeMenuBar.set`); the plugin
builds an `HMENU`, puts it on the top-level window (`SetMenu`, the window
grows by the bar's height the first time so the content keeps its size) and
sends back the id of the item chosen (`WM_COMMAND`, through the registrar's
top-level window-proc delegate). Every other message goes on to the window,
so Alt and F10 open the bar natively.

Shortcuts are not bound here: an item's shortcut is only the text at its
right. calc_shell's `WindowsMenuBar` binds them in Flutter.

Builds for x64 and ARM64 (plain Win32, no extra library). MIT.
