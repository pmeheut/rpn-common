# mcp_server

A small local MCP server (Streamable HTTP, JSON replies, loopback only, web origins refused) so
an AI on the same computer can use an app's operations. `mcp_server.dart` is generic.
`family_tools.dart` holds the tools every calculator app of the family shares.

## The family contract (agreed 2026-11-26)

Every app (Voyager RPN, Pioneer RPN, Classic RPN) offers the **core tools** below, with these
names, required arguments and meanings, so an AI that knows one app knows them all. An app may
add **optional** arguments and fields to a result, and **extra tools** after the core ones
(Pioneer: `get_variables`, `find_command`, equations). Tools are never renamed or removed,
only added, so the users' `claude mcp add` lines and prompts keep working. Errors are
`McpToolError` refusals in plain words that say what to do next. A refused call changes
nothing.

| App | Server name | Port |
|---|---|---|
| Voyager RPN | `voyager-rpn` | 47615 |
| Pioneer RPN | `pioneer-rpn` | 47616 |
| Classic RPN | `classic-rpn` | 47617 |

The port falls back to a free one if its own is taken; MENU → AI link shows the address and
the `claude mcp add` line.

### Calculator tools (each app writes them, to this contract)

| Tool | Arguments | Does / returns |
|---|---|---|
| `get_state` | — | `calculator`, `display`, `mode` (`run`, `program`, `running`), `stack` {X, Y, Z, T, LASTX} with every stored digit, `format`, `angle` (when the model has one), `annunciators`, `error`, `programLines`, `line` (the current one) |
| `select_calculator` | `calculator` (enum of model ids) | shows that model (each keeps its memory); returns `get_state`. Apps with one model still offer it, with a one-value enum |
| `press_keys` | `keys` (list of strings), `timeout` (s, default 30) | presses in order as a user would: key names, step names (`STO 1`, `f FIX 4`), numbers (`-3e4`), `#<code>`, `SST`, `BST`, `P/R`, `R/S`, `ON`. Checks every entry before pressing any. Waits for a program a key starts (up to timeout); returns `get_state`, with `note` if still running |
| `get_program` | — | `lines` [{line, codes, step}], `current`, `breakpoints`, `listing` (the text `load_program` reads) |
| `load_program` | `listing` (text) | replaces the program: one step per line, by name or key codes, optional line numbers and `; comments`. Refused whole if a line is wrong or memory is short. Returns `lines` and `replaced` (the old listing, to put it back) |
| `debug` | `action`: `step`, `back`, `goto`, `run`, `stop`, `breakpoint`, `clear_breakpoints`; `line`, `on`, `timeout` | the debugger. Returns `get_state` plus `line` (the next to run), `lineStep`, `atBreakpoint`, `breakpoints`, `note` |
| `get_registers` | — | `registers` {name: value}, the index register when the model has one (`I`), `flagsSet` |

Models that lack a feature still answer, in the same shape:

- **No program memory** (HP-21): `get_program` returns an empty program (`lines: []`,
  `listing: ""`), and `load_program` and `debug` refuse in plain words.
- **No LAST X**: `stack.LASTX` is present and null.
- **No index register or flags**: `get_registers` leaves out `I`, and `flagsSet` is `[]`.

### Shared tools (`family_tools.dart`, take them as they are)

- `skinTools(SkinTarget, author:)`: `get_skin`, `change_skin`, `undo_skin_change`,
  `redo_skin_change`. AI changes are marked with `author` and undoable. Key positions and key
  actions are locked (`lockedSkinPath`).
- `settingsTools({name: McpSetting})`: `get_settings` and `change_setting`. These are the MENU
  settings the AI may change, and forgiving about `"true"` and `"34"`. Never the AI link
  itself.
- Helpers: `toolSeconds`, `settleWhile` (wait for a run to stop), `skinPath`, `settingValue`.

### Checking an app against it

`package:mcp_server/contract.dart`: `familyContractProblems(server, name: 'voyager-rpn',
models: [...ids])` returns the problems in plain words, and is empty when the server conforms.
Call it from one test per model: `expect(await familyContractProblems(...), isEmpty)`. It talks
to the server as a client would (`handle`, no port opened). It checks:

- the server name;
- the 13 core tools, each with its arguments, the ones it requires, and its read-only hint;
- the debug actions and the select_calculator models;
- the fields of get_state, get_program, get_registers and get_skin;
- nine calls every app must refuse: an unknown calculator, key, step, action, line, setting,
  and a locked skin path, also one reached through a value sent as JSON text, a parent path
  (`keys`), null or a key's replacement that drops its action. change_skin compares the
  locked facts of the skin (every grid, key action, model key and layout field, where a layout or skin is used, and what
  each slide switch drives: its state, positions, models; its colours stay free) before and
  after the change, so no route changes them. When the skin has slide switches, it also tries to
  change what one drives; it also reverses the variants (their order picks the layout) and
  sends a path with an empty part. Each must be a plain refusal (not a crash) that leaves state, program,
  registers, skin changes and settings as they were.

The on-device assistant (package `assistant`) uses the same skin and settings tools.
