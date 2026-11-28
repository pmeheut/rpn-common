import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'menu.dart';

/// Undo and redo for a calculator app: the calculator's state as it was
/// before each change, newest last, at most [depth] of them. What a state
/// is belongs to the app: [snapshot] gives it as text (its saved JSON, say)
/// and [restore] puts one back. Nothing here knows the calculator.
///
/// Wrap each change (a key, a menu item, a paste) in [record]. A change
/// that leaves the state as it was (a shift key, a prompt opened) is not
/// kept, nor one that throws. The change that makes [busy] true (R/S or
/// XEQ starting a program) is kept; nothing is while [busy] stays true, so
/// undo then goes back to before the program was started.
///
/// Call [clear] whenever the calculator's state is replaced as a whole
/// (a saved state loaded, a backup restored, Reset everything, and a
/// change of model when one history serves several), or undo would bring
/// back a state from before that.
class CalcUndo extends ChangeNotifier {
  CalcUndo({
    required this.snapshot,
    required this.restore,
    this.busy,
    this.depth = 40,
  });

  final String Function() snapshot;
  final void Function(String state) restore;
  final bool Function()? busy;
  final int depth;

  final _past = <String>[], _future = <String>[];

  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;

  /// Runs [change], kept for undo when it changed the state.
  void record(void Function() change) {
    if (busy?.call() ?? false) return change();
    final before = snapshot();
    change();
    // A program started: kept as it is, its state not taken mid-run.
    if (!(busy?.call() ?? false) && snapshot() == before) return;
    if (_past.lastOrNull != before) _past.add(before);
    if (_past.length > depth) _past.removeAt(0);
    if (_future.isNotEmpty) _future.clear();
    notifyListeners();
  }

  /// Back to the state before the last change; false when there is none.
  bool undo() => _move(_past, _future);

  /// The last change undone, done again; false when there is none.
  bool redo() => _move(_future, _past);

  bool _move(List<String> from, List<String> to) {
    if (from.isEmpty) return false;
    to.add(snapshot());
    if (to.length > depth) to.removeAt(0);
    restore(from.removeLast());
    notifyListeners();
    return true;
  }

  /// Forgets everything (another state was loaded).
  void clear() {
    if (_past.isEmpty && _future.isEmpty) return;
    _past.clear();
    _future.clear();
    notifyListeners();
  }

  /// ⌘Z / Ctrl-Z undoes, ⇧⌘Z / Ctrl-Shift-Z / Ctrl-Y redoes, through
  /// [onUndo] and [onRedo] (the app's: they may show a message); true when
  /// [e] was one of them. Always false while [menuBarOwnsKeys]: the menu
  /// bar's Undo and Redo are then the only way, whichever of the two the
  /// system gives the key first.
  static bool handleKey(
    KeyEvent e, {
    required VoidCallback onUndo,
    required VoidCallback onRedo,
  }) {
    if (menuBarOwnsKeys) return false;
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return false;
    final kb = HardwareKeyboard.instance;
    if (!kb.isMetaPressed && !kb.isControlPressed) return false;
    if (e.logicalKey == LogicalKeyboardKey.keyZ) {
      kb.isShiftPressed ? onRedo() : onUndo();
      return true;
    }
    if (e.logicalKey == LogicalKeyboardKey.keyY && kb.isControlPressed) {
      onRedo();
      return true;
    }
    return false;
  }

  /// Whether a native menu bar answers its own chords (the Mac's, while a
  /// FamilyMenuBar with MacMenuBar is shown): set by FamilyMenuBar.
  static bool menuBarOwnsKeys = false;

  /// "⌘" on a Mac, "Ctrl-" elsewhere: how the shortcuts are written.
  static String get commandKey =>
      defaultTargetPlatform == TargetPlatform.macOS ? '⌘' : 'Ctrl-';

  /// MENU's Undo line (in [slot]), greyed when there is nothing to undo,
  /// and its Redo line, only while there is something to redo; [shortcuts]
  /// adds the keyboard's to their summaries. Which lines there are is
  /// decided by this call: call it each time MENU opens (Pioneer, Voyager
  /// and Classic build their entries in the call to showMenuSheet), not
  /// once.
  List<MenuEntry> menuEntries({
    required VoidCallback onUndo,
    required VoidCallback onRedo,
    MenuSlot slot = MenuSlot.tools,
    bool shortcuts = false,
  }) => [
    MenuEntry.action(
      id: 'undo',
      slot: slot,
      icon: Icons.undo,
      title: 'Undo',
      summary: () => !canUndo
          ? 'Nothing to undo'
          : shortcuts
          ? 'Before the last change (also ${commandKey}Z)'
          : 'Before the last change',
      enabled: () => canUndo,
      onTap: onUndo,
    ),
    if (canRedo)
      MenuEntry.action(
        id: 'redo',
        slot: slot,
        icon: Icons.redo,
        title: 'Redo',
        summary: () => !canRedo
            ? 'Nothing to redo'
            : shortcuts
            ? 'The change undone, again (also ⇧${commandKey}Z)'
            : 'The change undone, again',
        enabled: () => canRedo,
        onTap: onRedo,
      ),
  ];
}
