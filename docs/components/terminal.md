# Drop-down terminal

A dedicated kitty OS window that drops down from the top edge, toggled by a hotkey. Why it is a normal window and not a layer-shell panel: `INTENT.md` 下拉式終端機. kitty and niri facts: [research/kitty.md](../research/kitty.md), [research/niri.md](../research/niri.md#floating-windows).

## Parts

- `shell/Terminal.qml` (`Terminal` singleton, touched in `shell.qml` so its IPC and workspace following start with the shell). IPC target `terminal`: `toggle`, `open`, `close` (public; `rtfsctl terminal …`).
- `terminal/niri.kdl` (installed to `/usr/share/rtfs/terminal/`): the niri window rule for app id `rtfs-terminal` (floating, focused, top of the working area, no border/focus ring/shadow). It sets no size; users `include` it. The hotkey bind is the user's (example in `INSTALL`).
- `terminal/rtfs-terminal.conf`: example for `~/.config/kitty/rtfs-terminal.conf`, kitty options for this window only.
- Settings `terminal.output` (pinned output, empty = focused output; also used when the pinned output is not connected) and `terminal.height` (percent).

## Requirements

- kitty with `kitten`, tested with 0.51.1 (no minimum version checked). Used features: `resize-os-window --action hide|show` and `--width/--height --unit pixels` on a normal OS window, `remote_control_password` with a command list, `initial_window_width/height` ([research/kitty.md](../research/kitty.md)). Not a package dependency (deliberately; documented in `INSTALL.*.md` and `README.Debian`).
- Both must be on the `PATH` qs inherits from niri. `open` checks `command -v kitty` and `kitten` first; if either is missing it gives focus back and shows an error OSD, nothing else.

## How it works

- **Show/hide** is kitty's own: `kitten @ --to unix:$XDG_RUNTIME_DIR/rtfs-terminal.sock resize-os-window --action show|hide`. Shown = a window with app id `rtfs-terminal` is in `Niri.windows`; hidden or not running = none.
- **Launch** (show failed: first use, or the user exited the shell inside): `Quickshell.execDetached` of `sh -c` that removes a stale socket and runs `kitty [-c kitty.conf -c rtfs-terminal.conf] --class rtfs-terminal --listen-on unix:<socket> --directory $HOME -o allow_remote_control=password -o 'remote_control_password="" resize-os-window' -o hide_window_decorations=yes -o remember_window_size=no -o initial_window_width=… -o initial_window_height=…`. The `-c` pair is used only when `rtfs-terminal.conf` exists in kitty's config dir (`$KITTY_CONFIG_DIRECTORY`, else `$XDG_CONFIG_HOME/kitty`). kitty outlives qs restarts.
- The socket accepts only `resize-os-window` without a password: other programs can show, hide or resize the window, not type into it or read it.
- **toggle**: not shown → open; shown (on any workspace or output) → close. **open** (IPC) is idempotent: opens it, or focuses it when shown.
- **open**: if the target output (pinned, else focused) is not focused, `FocusMonitor` first (new windows map on the focused output); resizes the hidden window to the computed size, then shows it. When it appears and is not focused (fullscreen window, other output), `FocusWindow`. If kitty is missing, focus goes back to the output it came from.
- **Last window**: every `WindowFocusChanged` to a window other than the terminal is remembered, including the one niri focuses on a workspace switch; focus on no window (layer surface, empty workspace) keeps the previous one. `open` also takes the currently focused window (no focus event may have arrived since a qs restart).
- **close**: hide; only if the terminal had focus, `FocusWindow` the last window, and only if its workspace is active on some output (never switches what an output shows); otherwise niri decides.
- Requests made while a `kitten` command is running are ignored.
- **Size**: width = output width; height = min(`terminal.height` % × base, available), base = output height − `Theme.barHeight` (bar screen only), available = base − `Osk.reservedHeight` (the OSK window's height while it is shown, not covered by a modal and pushing windows; bar screen only). Set on the hidden window before showing (no flash); while shown, recomputed when the OSK, the output size (rotation) or the settings change, coalesced by a 50 ms timer and sent with `SetWindowWidth`/`SetWindowHeight` only when different from the last requested size (niri's reported size arrives late and the OSK height settles in steps). A manual resize is overwritten at the next such change.
- **Workspace following**: on `Niri.workspaceActivated(id, focused)`, if the terminal is shown on that workspace's output and not on it, `MoveWindowToWorkspace` (by id, `focus: false`); then `FocusWindow` if the switch was on the focused output and the terminal had focus. "Had focus" is set when it gets focus and cleared only when focus moves to another window on its own workspace (focus moving away because of the switch does not count). It never changes output; only `open` does.

## Verification

- Tested 2026-12-01 through IPC: first launch at 1536 × 805 under the bar with focus; toggle hides and returns focus; OSK at the bottom shrinks it to 628 and back to 805; opening while the OSK is up opens at 628; at 30 % it stays 276 with the OSK; relaunch after the kitty process exits; `ls`/`get-text` refused on the socket.
- Missing kitty: checked 2026-12-01 by temporarily testing for a nonexistent command name: no window, no launch, error OSD.
- The prototype (same mechanism, script instead of QML) was tried by the user: workspace following, focus rules, no pull-back on close, outputs not changed by switching on DP-1, fullscreen windows.
- The user tried the QML version (2026-12-01): workspace following and its focus rules, pinned output while DP-1 is focused (focus returns to DP-1 on close), fullscreen windows, rotation.
- The user tried the focus return (2026-12-08): unchanged focus returns to the window before; after clicking another window, to that one; closing after a window opened from the terminal took focus leaves it there; switching to an empty or non-empty workspace does not jump back; a window on DP-1 gets focus back across outputs.
- Not yet verified: the follow-output mode (`terminal.output` empty) with the QML version.

## Other terminals

Only kitty. Another terminal needs: a fixed app id (match it in the niri rule) and a way to hide and re-show its own window from outside without exiting (then replace the `kitten` commands). Without the second, the options are closing and relaunching (state kept only with a multiplexer like tmux) or parking the window on a hidden workspace (shows in the overview and the workspace bar). As of 2026-12-01 ghostty's `toggle_visibility` was documented as macOS-only.
