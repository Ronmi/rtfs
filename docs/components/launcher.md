# Launcher

`shell/Launcher.qml` (replaced fuzzel's app launching): full-screen app grid, GNOME style. IPC target `launcher` (`toggle` for niri binds, author: `Mod+D`; idempotent `open`/`close`, opening on the focused screen). Also opened by the [overview button](bar.md#shared-bar-parts).

- Apps sorted by name (Chinese in Taiwan collation), paged. Touch: swipe to change page, tap to launch. Keyboard: type to search (name, generic name, keywords, id; case-insensitive), arrows to move, Enter to launch. A mic button at the right of the search box records straight into it ([voice.md](voice.md)).
- Right click / long press: menu with desktop actions and an app info panel.
- **Every screen** gets a launcher sharing query, selection and page. All screens have the same cells per page (set by the bar screen at base cell size); each screen picks its own columns × rows with the largest cell scale (e.g. 5×9 on a portrait screen). Screens that would need scale < 0.8, or are listed in `launcher.excludeOutputs`, get a click-to-close mask instead. Cells are sized from `screen.width`/`height`, not the window ([research/quickshell.md](../research/quickshell.md)). First frame ~90 ms with one screen, ~200–250 ms with two (accepted).
- Any press calls `Niri.focusMonitor`, so the keyboard follows the screen being used ([layer focus](../research/niri.md#layer-surfaces-and-focus)).
- OSK: the launcher counts in `Osk.modals` like a modal; every launcher/mask window has a `DialogOskButton`, and the launcher draws its own `OskKeyboard` (`viewControls: false`) only on the niri-focused screen (where rtfs-vkbd keys land); that screen re-lays its grid above the keyboard. See [osk.md](osk.md).

## Calculator

`shell/Calc.js` (like GNOME search): when the query is an expression, the result shows under the search box. Own recursive-descent parser, **never `eval`** (the query is arbitrary user text). A lone number or constant is not an expression, so typing app names never shows a result. Enter/click copies the result via `Quickshell.clipboardText` (set before closing: Wayland only lets the focused surface set the clipboard) and closes.
