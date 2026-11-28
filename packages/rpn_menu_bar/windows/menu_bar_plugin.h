#ifndef FLUTTER_PLUGIN_MENU_BAR_PLUGIN_H_
#define FLUTTER_PLUGIN_MENU_BAR_PLUGIN_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <windows.h>

#include <cstdint>
#include <memory>
#include <optional>

namespace menu_bar {

// The window's native menu bar (a Win32 HMENU), described by Dart on the
// "rpn_menu_bar" channel: "setMenu" gives the menus and their generation,
// "select" comes back with the generation and id of the item chosen.
// Keyboard shortcuts stay with Flutter: the menu only shows their text.
// Alt and F10 open the menu as in any Windows app.
class MenuBarPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* registrar);

  explicit MenuBarPlugin(flutter::PluginRegistrarWindows* registrar);
  virtual ~MenuBarPlugin();

  MenuBarPlugin(const MenuBarPlugin&) = delete;
  MenuBarPlugin& operator=(const MenuBarPlugin&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  std::optional<LRESULT> HandleWindowProc(HWND hwnd, UINT message,
                                          WPARAM wparam, LPARAM lparam);
  // Puts [bar] (made for [generation]) on the window, or keeps it for the
  // end of the menu loop when a menu is open.
  void Show(HMENU bar, UINT block, int64_t generation);
  void Apply(HMENU bar, UINT block, int64_t generation);
  // The nudges that have the Flutter view drawn after a bar change.
  void StartNudges(HWND hwnd);
  // One half of a nudge: kNudge (a pixel taller) or kNudgeBack.
  void Nudge(HWND hwnd, WPARAM half);
  // apply_message_'s wparam: apply the pending bar, or a nudge half.
  static constexpr WPARAM kApplyBar = 0;
  static constexpr WPARAM kNudge = 1;
  static constexpr WPARAM kNudgeBack = 2;
  static constexpr UINT_PTR kNudgeTimer = 0x5242;
  static constexpr UINT_PTR kNudgeAgainTimer = 0x5243;
  bool nudge_when_shown_ = false;
  WPARAM deferred_nudge_ = 0;  // a nudge half held while a menu is open
  int nudged_height_ = 0;      // the height the first half set, until back
  // Grows the window by the bar's height, once, in the normal state.
  void Grow(HWND hwnd);
  HWND Window() const;

  flutter::PluginRegistrarWindows* registrar_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  int proc_id_ = -1;
  HMENU menu_ = nullptr;
  // Ids alternate between two blocks, one bar shown after another, so a
  // command chosen in the bar just replaced still names its generation.
  UINT shown_block_ = 1;
  int64_t block_generation_[2] = {-1, -1};
  bool in_menu_loop_ = false;
  // The newest bar made while a menu was open (in the block the shown bar
  // does not use), applied by a posted message after the menu closed.
  HMENU pending_ = nullptr;
  UINT pending_block_ = 0;
  int64_t pending_generation_ = 0;
  bool has_pending_ = false;
  UINT apply_message_ = 0;
  bool grown_ = false;
  bool grow_on_restore_ = false;
};

}  // namespace menu_bar

#endif  // FLUTTER_PLUGIN_MENU_BAR_PLUGIN_H_
