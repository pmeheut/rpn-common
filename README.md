# rpn-common

Shared Flutter packages of the RPN Classic calculator apps (rpnclassic.xyz): the parts that
C47 RPN uses, published so that its source is complete. MIT licence (see LICENSE).

| Package | What it is |
|---|---|
| assistant | The optional on-device AI assistant: a small model that changes the look and settings when asked in words. |
| calc_shell | The app frame: themes, MENU, page header, About, feedback, saved states, undo. |
| mcp_server | The AI link: a local MCP server (127.0.0.1 only) and the tools every app shares. Pure Dart. |
| rpn_menu_bar | The native menu bar on macOS and Windows. |
| skin | The declarative skin format (parsing, validation, layout) and the display state. Pure Dart. |
| skin_renderer | The Flutter renderer for skins and segment displays; keyboard hints. |
| shortcuts | The computer-keyboard shortcut table, one entry per function. Pure Dart. |

To build C47 RPN, clone this repository as `Common` next to the C47 RPN repository:

    git clone https://github.com/pmeheut/rpn-common Common
    git clone --recurse-submodules https://github.com/pmeheut/c47-rpn C47

## Third-party material

`packages/skin_renderer/fonts/` holds subsets of DejaVu Sans, under the licence in
`packages/skin_renderer/fonts/LICENSE-DejaVu.txt`. Everything else is original work.
