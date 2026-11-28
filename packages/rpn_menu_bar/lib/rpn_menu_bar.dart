/// A native Win32 menu bar for the app's window (Windows only): the menus
/// are described from Dart ([NativeMenu]) and [NativeMenuBar.set] puts
/// them in the window's own bar; the item the user chooses comes back to
/// its `onSelect`. Keyboard shortcuts are not bound here: an item's
/// `shortcut` is only the text shown at its right ("Ctrl+Z"); the app
/// handles the keys. Alt and F10 open the bar as in any Windows program,
/// and `&` in a title marks its Alt letter ("&Edit").
///
/// Generic: nothing here knows an app. MIT, like the rest of Common.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One item of a [NativeMenu].
@immutable
sealed class NativeItem {
  const NativeItem();
}

/// A command: [onSelect] runs when chosen; greyed when not [enabled].
class NativeAction extends NativeItem {
  const NativeAction(
    this.title,
    this.onSelect, {
    this.shortcut,
    this.enabled = true,
  });
  final String title;
  final VoidCallback onSelect;
  final String? shortcut;
  final bool enabled;
}

/// A value shown checked or not: one of several ([radio], the round
/// bullet), or a setting turned on and off (a plain tick).
class NativeChoice extends NativeItem {
  const NativeChoice(
    this.title,
    this.onSelect, {
    this.checked = false,
    this.radio = true,
  });
  final String title;
  final VoidCallback onSelect;
  final bool checked;
  final bool radio;
}

/// A submenu.
class NativeSubmenu extends NativeItem {
  const NativeSubmenu(this.title, this.items, {this.enabled = true});
  final String title;
  final List<NativeItem> items;
  final bool enabled;
}

/// Closes the window, as Alt+F4 does (File → Exit).
class NativeClose extends NativeItem {
  const NativeClose(this.title, {this.shortcut = 'Alt+F4'});
  final String title;
  final String? shortcut;
}

/// A line between two groups of items.
class NativeDivider extends NativeItem {
  const NativeDivider();
}

/// One menu of the bar.
@immutable
class NativeMenu {
  const NativeMenu(this.title, this.items);
  final String title;
  final List<NativeItem> items;
}

/// The window's bar. Several widgets may each want one (when a screen
/// replaces another, the new one is made before the old one is gone): each
/// is an owner, the newest owner's menus are shown, and the bar goes only
/// when the last owner releases it.
class NativeMenuBar {
  NativeMenuBar._();

  static const _channel = MethodChannel('rpn_menu_bar');
  static final _owners = <Object, List<NativeMenu>>{};
  static var _listening = false;

  // The callbacks of each generation sent, by item id. A few old ones are
  // kept: while a menu is open the window keeps it (newer menus wait for
  // it to close), and a choice made there names its own generation.
  static var _generation = 0;
  static final _callbacks = <int, List<VoidCallback>>{};
  static const _kept = 8;
  static Object? _sent;

  /// Whether this platform has the bar (Windows, not the web).
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  /// [owner]'s menus are now [menus] (none: an empty bar). Sent only when
  /// what the window shows changes; the callbacks are always the new ones.
  static Future<void> set(Object owner, List<NativeMenu> menus) {
    _owners[owner] = menus; // an owner keeps its place
    return _show();
  }

  /// [owner] no longer wants the bar; the bar is removed with the last one.
  static Future<void> release(Object owner) =>
      _owners.remove(owner) == null ? Future.value() : _show();

  static Future<void> _show() async {
    if (!_listening) {
      _listening = true;
      _channel.setMethodCallHandler(_handle);
    }
    final callbacks = <VoidCallback>[];
    final encoded = encode(
      _owners.isEmpty ? const [] : _owners.values.last,
      callbacks,
    );
    if (_same(encoded, _sent)) {
      _callbacks[_generation] = callbacks; // the same items: the same ids
      return;
    }
    _sent = encoded;
    final generation = ++_generation;
    _callbacks[generation] = callbacks;
    _callbacks.remove(generation - _kept);
    try {
      await _channel.invokeMethod<void>('setMenu', {
        'generation': generation,
        'menus': encoded,
      });
    } catch (_) {
      // Not shown: the same menus must be sent again next time.
      if (identical(_sent, encoded)) _sent = null;
      rethrow;
    }
  }

  static Future<Object?> _handle(MethodCall call) async {
    if (call.method == 'lost') {
      _sent = null; // the window was gone: send the menus again next time
      return null;
    }
    if (call.method != 'select' || call.arguments is! Map) return null;
    final args = call.arguments as Map;
    final (generation, id) = (args['generation'], args['id']);
    if (generation is! int || id is! int) return null;
    final callbacks = _callbacks[generation] ?? const []; // too old: dropped
    if (id >= 0 && id < callbacks.length) callbacks[id]();
    return null;
  }

  /// Forgets every owner and what was sent (tests).
  @visibleForTesting
  static void reset() {
    _owners.clear();
    _sent = null;
    _callbacks.clear();
  }

  /// The menus as `setMenu` sends them: lists and maps of the standard
  /// codec; each command's id is its index in [callbacks].
  @visibleForTesting
  static List<Object?> encode(
    List<NativeMenu> menus,
    List<VoidCallback> callbacks,
  ) {
    Map<String, Object?> item(NativeItem i) => switch (i) {
      NativeAction(:final title, :final shortcut, :final enabled) => {
        'kind': 'action',
        'title': title,
        'shortcut': ?shortcut,
        'enabled': enabled,
        'id': (callbacks..add(i.onSelect)).length - 1,
      },
      NativeChoice(:final title, :final checked, :final radio) => {
        'kind': 'choice',
        'title': title,
        'checked': checked,
        'radio': radio,
        'id': (callbacks..add(i.onSelect)).length - 1,
      },
      NativeSubmenu(:final title, :final items, :final enabled) => {
        'kind': 'submenu',
        'title': title,
        'enabled': enabled,
        'items': [for (final x in items) item(x)],
      },
      NativeClose(:final title, :final shortcut) => {
        'kind': 'close',
        'title': title,
        'shortcut': ?shortcut,
      },
      NativeDivider() => {'kind': 'divider'},
    };
    return [
      for (final m in menus)
        {
          'title': m.title,
          'items': [for (final i in m.items) item(i)],
        },
    ];
  }

  static bool _same(Object? a, Object? b) => switch ((a, b)) {
    (List a, List b) =>
      a.length == b.length &&
          [for (var i = 0; i < a.length; i++) _same(a[i], b[i])]
              .every((x) => x),
    (Map a, Map b) =>
      a.length == b.length &&
          a.keys.every((k) => b.containsKey(k) && _same(a[k], b[k])),
    _ => a == b,
  };
}
