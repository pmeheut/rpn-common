#include "include/rpn_menu_bar/menu_bar_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "menu_bar_plugin.h"

void MenuBarPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  menu_bar::MenuBarPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
