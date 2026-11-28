#include "menu_bar_plugin.h"

#include <flutter/standard_method_codec.h>

#include <string>

namespace menu_bar {

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

// Menu command ids: Dart's ids in one of two blocks (alternating from one
// bar shown to the next), above the system's.
constexpr UINT kFirstId = 0x1000;
constexpr UINT kBlock = 0x3000;
// File → Exit ("close" items): closes the window, as Alt+F4.
constexpr UINT kCloseId = 0x0FFF;

const EncodableValue* Field(const EncodableMap& m, const char* key) {
  auto it = m.find(EncodableValue(key));
  return it == m.end() ? nullptr : &it->second;
}

std::string Text(const EncodableMap& m, const char* key) {
  auto v = Field(m, key);
  auto s = v ? std::get_if<std::string>(v) : nullptr;
  return s ? *s : std::string();
}

bool Flag(const EncodableMap& m, const char* key, bool otherwise) {
  auto v = Field(m, key);
  auto b = v ? std::get_if<bool>(v) : nullptr;
  return b ? *b : otherwise;
}

int64_t Int(const EncodableMap& m, const char* key) {
  auto v = Field(m, key);
  if (!v) return -1;
  if (auto i = std::get_if<int32_t>(v)) return *i;
  if (auto l = std::get_if<int64_t>(v)) return *l;
  return -1;
}

std::wstring Wide(const std::string& s) {
  if (s.empty()) return std::wstring();
  int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()),
                              nullptr, 0);
  std::wstring w(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()),
                      w.data(), n);
  return w;
}

// Appends [items] to [menu], their ids from [base]; false when one is
// malformed.
bool Fill(HMENU menu, const EncodableList& items, UINT base) {
  for (const auto& v : items) {
    auto item = std::get_if<EncodableMap>(&v);
    if (!item) return false;
    const std::string kind = Text(*item, "kind");
    if (kind == "divider") {
      AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
      continue;
    }
    std::wstring title = Wide(Text(*item, "title"));
    const std::string shortcut = Text(*item, "shortcut");
    if (!shortcut.empty()) title += L"\t" + Wide(shortcut);
    const bool enabled = Flag(*item, "enabled", true);
    UINT flags = MF_STRING | (enabled ? 0 : MF_GRAYED);
    if (kind == "submenu") {
      auto sub = Field(*item, "items");
      auto list = sub ? std::get_if<EncodableList>(sub) : nullptr;
      if (!list) return false;
      HMENU popup = CreatePopupMenu();
      if (!Fill(popup, *list, base)) {
        DestroyMenu(popup);
        return false;
      }
      AppendMenuW(menu, flags | MF_POPUP, reinterpret_cast<UINT_PTR>(popup),
                  title.c_str());
      continue;
    }
    if (kind == "close") {
      AppendMenuW(menu, flags, kCloseId, title.c_str());
      continue;
    }
    const int64_t id = Int(*item, "id");
    if (id < 0 || id >= kBlock) return false;
    if (kind == "choice") {
      // A type flag, which AppendMenu does not take: the round bullet of
      // one value among several, or a plain tick for a setting.
      MENUITEMINFOW info{};
      info.cbSize = sizeof(info);
      info.fMask = MIIM_FTYPE | MIIM_STATE | MIIM_ID | MIIM_STRING;
      info.fType = MFT_STRING | (Flag(*item, "radio", true) ? MFT_RADIOCHECK : 0);
      info.fState = (Flag(*item, "checked", false) ? MFS_CHECKED : 0) |
                    (enabled ? 0 : MFS_GRAYED);
      info.wID = base + static_cast<UINT>(id);
      info.dwTypeData = title.data();
      InsertMenuItemW(menu, GetMenuItemCount(menu), TRUE, &info);
      continue;
    }
    AppendMenuW(menu, flags, base + static_cast<UINT>(id), title.c_str());
  }
  return true;
}

// The bar for [menus] with ids from [base]: null with no menus; false when
// one is malformed.
bool Build(const EncodableList& menus, UINT base, HMENU* out) {
  *out = nullptr;
  if (menus.empty()) return true;
  HMENU bar = CreateMenu();
  for (const auto& v : menus) {
    auto menu = std::get_if<EncodableMap>(&v);
    auto items = menu ? Field(*menu, "items") : nullptr;
    auto list = items ? std::get_if<EncodableList>(items) : nullptr;
    HMENU popup = list ? CreatePopupMenu() : nullptr;
    if (!popup || !Fill(popup, *list, base)) {
      if (popup) DestroyMenu(popup);
      DestroyMenu(bar);
      return false;
    }
    AppendMenuW(bar, MF_STRING | MF_POPUP, reinterpret_cast<UINT_PTR>(popup),
                Wide(Text(*menu, "title")).c_str());
  }
  *out = bar;
  return true;
}

}  // namespace

void MenuBarPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrarWindows* registrar) {
  auto plugin = std::make_unique<MenuBarPlugin>(registrar);
  registrar->AddPlugin(std::move(plugin));
}

MenuBarPlugin::MenuBarPlugin(flutter::PluginRegistrarWindows* registrar)
    : registrar_(registrar),
      apply_message_(RegisterWindowMessageW(L"rpn_menu_bar.apply")) {
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      registrar->messenger(), "rpn_menu_bar",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleMethodCall(call, std::move(result));
  });
  proc_id_ = registrar->RegisterTopLevelWindowProcDelegate(
      [this](HWND hwnd, UINT message, WPARAM wparam, LPARAM lparam) {
        return HandleWindowProc(hwnd, message, wparam, lparam);
      });
}

MenuBarPlugin::~MenuBarPlugin() {
  registrar_->UnregisterTopLevelWindowProcDelegate(proc_id_);
  if (pending_) DestroyMenu(pending_);
  HWND hwnd = Window();
  if (hwnd && IsWindow(hwnd)) {
    KillTimer(hwnd, kNudgeTimer);
    KillTimer(hwnd, kNudgeAgainTimer);
  }
  nudge_when_shown_ = false;
}

HWND MenuBarPlugin::Window() const {
  auto view = registrar_->GetView();
  if (!view) return nullptr;
  return GetAncestor(view->GetNativeWindow(), GA_ROOT);
}

void MenuBarPlugin::HandleMethodCall(
    const flutter::MethodCall<EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  if (call.method_name() != "setMenu") {
    result->NotImplemented();
    return;
  }
  auto args = call.arguments() ? std::get_if<EncodableMap>(call.arguments())
                               : nullptr;
  auto menus = args ? Field(*args, "menus") : nullptr;
  auto list = menus ? std::get_if<EncodableList>(menus) : nullptr;
  const int64_t generation = args ? Int(*args, "generation") : -1;
  if (!list || generation < 0) {
    result->Error("bad_arguments", "setMenu takes {generation, menus}");
    return;
  }
  if (!Window()) {
    result->Error("no_window", "the view has no window yet");
    return;
  }
  // The block the bar on screen does not use: nothing else is shown
  // before this one (a newer one would replace it while still pending).
  const UINT block = 1 - shown_block_;
  HMENU bar = nullptr;
  if (!Build(*list, kFirstId + block * kBlock, &bar)) {
    result->Error("bad_menu", "a menu or an item is malformed");
    return;
  }
  Show(bar, block, generation);
  result->Success();
}

void MenuBarPlugin::Show(HMENU bar, UINT block, int64_t generation) {
  if (!in_menu_loop_ && !has_pending_) {
    Apply(bar, block, generation);
    return;
  }
  // A menu is open (or just closed, its command not yet handled):
  // replacing the bar now would destroy it under the user.
  if (pending_) DestroyMenu(pending_);
  pending_ = bar;
  pending_block_ = block;
  pending_generation_ = generation;
  has_pending_ = true;
}

void MenuBarPlugin::Apply(HMENU bar, UINT block, int64_t generation) {
  HWND hwnd = Window();
  if (!hwnd) {
    if (bar) DestroyMenu(bar);
    // Not shown: Dart must send these menus again.
    channel_->InvokeMethod("lost", nullptr);
    return;
  }
  RECT before{};
  GetClientRect(hwnd, &before);
  SetMenu(hwnd, bar);
  RECT after{};
  GetClientRect(hwnd, &after);
  if (menu_) DestroyMenu(menu_);
  menu_ = bar;
  shown_block_ = block;
  block_generation_[block] = generation;
  DrawMenuBar(hwnd);
  if (bar && !grown_) {
    if (IsIconic(hwnd) || IsZoomed(hwnd)) {
      grow_on_restore_ = true;
    } else {
      Grow(hwnd);
    }
  }
  // A client-area change before the window is on screen (the first bar
  // comes before Flutter's first frame) leaves the Flutter view white
  // until a resize after it: nudges follow (see Nudge).
  if (after.bottom != before.bottom && !IsIconic(hwnd) && !IsZoomed(hwnd)) {
    if (IsWindowVisible(hwnd)) {
      StartNudges(hwnd);
    } else {
      nudge_when_shown_ = true;
    }
  }
}

void MenuBarPlugin::StartNudges(HWND hwnd) {
  // At once when shown, then twice more: Windows says nothing of when
  // Flutter's first frame is on screen, and a nudge before it is lost.
  if (IsWindowVisible(hwnd)) PostMessage(hwnd, apply_message_, kNudge, 0);
  SetTimer(hwnd, kNudgeTimer, 150, nullptr);
  SetTimer(hwnd, kNudgeAgainTimer, 750, nullptr);
}

void MenuBarPlugin::Nudge(HWND hwnd, WPARAM half) {
  // A pixel taller, then back, each in a turn of its own. Never under an
  // open menu (done when it closes), nor minimised or maximised.
  if (in_menu_loop_) {
    // A pending way back wins over a new nudge (which would not start).
    if (deferred_nudge_ != kNudgeBack) deferred_nudge_ = half;
    return;
  }
  RECT window{};
  GetWindowRect(hwnd, &window);
  const int width = window.right - window.left;
  const int height = window.bottom - window.top;
  const UINT flags = SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE;
  if (half == kNudge) {
    if (nudged_height_ != 0 || IsIconic(hwnd) || IsZoomed(hwnd)) return;
    nudged_height_ = height + 1;
    SetWindowPos(hwnd, nullptr, 0, 0, width, nudged_height_, flags);
    PostMessage(hwnd, apply_message_, kNudgeBack, 0);
    return;
  }
  // Back only if nothing else changed the height meanwhile (the user
  // maximising, minimising or dragging the frame).
  const int nudged = nudged_height_;
  nudged_height_ = 0;
  if (nudged != 0 && height == nudged && !IsIconic(hwnd) && !IsZoomed(hwnd)) {
    SetWindowPos(hwnd, nullptr, 0, 0, width, nudged - 1, flags);
  }
}

void MenuBarPlugin::Grow(HWND hwnd) {
  // The bar's height as Windows lays it out now (two lines when it wraps):
  // the window less its frame without a menu, less the client area.
  RECT window{}, client{}, frame{};
  GetWindowRect(hwnd, &window);
  GetClientRect(hwnd, &client);
  const auto style = static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_STYLE));
  const auto ex = static_cast<DWORD>(GetWindowLongPtr(hwnd, GWL_EXSTYLE));
  AdjustWindowRectExForDpi(&frame, style, FALSE, ex, GetDpiForWindow(hwnd));
  const int bar = (window.bottom - window.top) - (frame.bottom - frame.top) -
                  (client.bottom - client.top);
  grown_ = true;
  grow_on_restore_ = false;
  if (bar > 0) {
    SetWindowPos(hwnd, nullptr, 0, 0, window.right - window.left,
                 window.bottom - window.top + bar,
                 SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
  }
}

std::optional<LRESULT> MenuBarPlugin::HandleWindowProc(HWND hwnd, UINT message,
                                                       WPARAM wparam,
                                                       LPARAM lparam) {
  // Only menu commands are answered here: everything else (Alt, F10,
  // WM_SYSCHAR…) goes on to the window and DefWindowProc, which open the
  // menu natively.
  switch (message) {
    case WM_ENTERMENULOOP:
      in_menu_loop_ = true;
      break;
    case WM_EXITMENULOOP:
      in_menu_loop_ = false;
      // Not here: the chosen item's WM_COMMAND may still come, and the
      // menu just used is still being closed.
      if (has_pending_) PostMessage(hwnd, apply_message_, kApplyBar, 0);
      if (deferred_nudge_ != 0) {
        PostMessage(hwnd, apply_message_, deferred_nudge_, 0);
        deferred_nudge_ = 0;
      }
      break;
    case WM_SHOWWINDOW:
      if (wparam && nudge_when_shown_) {
        nudge_when_shown_ = false;
        StartNudges(hwnd);
      }
      break;
    case WM_TIMER:
      if (wparam == kNudgeTimer || wparam == kNudgeAgainTimer) {
        KillTimer(hwnd, wparam);
        // The late one never jolts a click or a drag under way.
        if (wparam == kNudgeTimer || GetKeyState(VK_LBUTTON) >= 0) {
          PostMessage(hwnd, apply_message_, kNudge, 0);
        }
        return 0;
      }
      break;
    case WM_SIZE:
      if (wparam == SIZE_RESTORED && grow_on_restore_ && menu_) Grow(hwnd);
      break;
    default:
      if (message == apply_message_ && apply_message_ != 0) {
        if (wparam == kNudge || wparam == kNudgeBack) {
          Nudge(hwnd, wparam);
          return 0;
        }
        if (has_pending_ && !in_menu_loop_) {
          has_pending_ = false;
          HMENU bar = pending_;
          pending_ = nullptr;
          Apply(bar, pending_block_, pending_generation_);
        }
        return 0;
      }
      break;
    case WM_COMMAND: {
      if (HIWORD(wparam) != 0 || lparam != 0) break;
      const UINT id = LOWORD(wparam);
      if (id == kCloseId) {
        PostMessage(hwnd, WM_CLOSE, 0, 0);
        return 0;
      }
      if (id < kFirstId || id >= kFirstId + 2 * kBlock) break;
      const UINT block = (id - kFirstId) / kBlock;
      const int64_t generation = block_generation_[block];
      if (generation < 0) return 0;
      EncodableMap args{
          {EncodableValue("generation"), EncodableValue(generation)},
          {EncodableValue("id"),
           EncodableValue(static_cast<int32_t>((id - kFirstId) % kBlock))},
      };
      channel_->InvokeMethod("select",
                             std::make_unique<EncodableValue>(std::move(args)));
      return 0;
    }
  }
  return std::nullopt;
}

}  // namespace menu_bar
