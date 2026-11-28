# calc_shell

What every app of the family shares around the calculator: About, Send feedback, page
headers, the family themes, the MENU sheet (`showMenuSheet`, `MenuEntry`, `MenuSlot`), and
desktop layout pieces (`Upright`, `MenuButton`, `displayWithMenu`).

## Desktop window

The window's size is set by each app's native runner, before Flutter starts:
`macos/Runner/MainFlutterWindow.swift` (`WindowShape`), `windows/runner/main.cpp` (opening
size, the client area) and `win32_window.cpp` (`WM_GETMINMAXINFO`, the minimum, frame added
with `AdjustWindowRectExForDpi`), `linux/runner/my_application.cc` (default size and geometry
hints). Family values (2026-11-26), in logical pixels of the calculator itself:

| Calculators | Opens at | Never under |
|---|---|---|
| Tall ones (Pioneer, Classic) | 420 × 780 | 340 × 600 |
| Landscape ones (Voyager) | 900 × 560 | 640 × 400 |

## Choosing the model (family rule, 2026-11-26)

- `showModelPicker(context, at:, models:, current:)`: the quick switch. Tapping the calculator's
  name on the readable display opens a popup at the tap, with the current model checked. It
  returns the chosen id or null. Item keys are `pick-model-<id>`.
- `ModelChips(models:, current:, onSelected:)`: MENU → Calculator's model choice. Wrapping
  chips, so every name reads in full (a segmented button cuts them to "HP-"). Chip keys are
  `model-<id>`.
- Both take `List<ModelChoice>`, i.e. `({String id, String name})`.
