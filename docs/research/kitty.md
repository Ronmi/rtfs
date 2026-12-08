# Research: kitty

Facts about kitty that the drop-down terminal ([components/terminal.md](../components/terminal.md)) relies on. kitty 0.51.1 on niri 9955d92, tested 2026-11-30 and 2026-12-01 unless noted. Re-check when kitty is upgraded.

## Hiding a normal OS window

- `kitten @ resize-os-window --action hide|show|toggle-visibility` hides an ordinary kitty OS window. On Wayland kitty attaches a null buffer, so the toplevel is unmapped; the process, tabs and scrollback stay. niri removes the window from its list (`WindowClosed`) and treats the re-shown one as a new window (new id, window rules applied again, focus given, opens on the focused workspace).
- `resize-os-window --width W --height H --unit pixels` also works **while hidden**; the next show maps at that size. On eDP-1 (scale 1.25) the numbers were logical pixels (1536 × 600 came back from niri as 1536 × 600).
- `--start-as=hidden` starts without mapping a window.
- `-o initial_window_width=W -o initial_window_height=H` (with `remember_window_size=no`) sets the first size in logical pixels on the same output. A niri `default-window-height` / `default-column-width` rule overrides both the initial size and every re-show, so the rtfs rule sets neither.

## Remote control limited to one command

- `allow_remote_control=password` plus `remote_control_password="" resize-os-window` lets connections without a password run only `resize-os-window`. `kitten @ ls` and `get-text` on that socket answer "Remote control is disabled"; `send-text` returns without an answer and typed nothing (checked with a window screenshot, 2026-11-30).
- `--listen-on unix:<path>` uses the path as given (no pid suffix) and kitty removes the socket file on exit. Unix socket paths are limited to about 108 bytes; a long scratch path failed with `connect: invalid argument`.
- A filesystem socket under `$XDG_RUNTIME_DIR` (mode 0700 directory) keeps other users out; an abstract `unix:@…` socket has no permission check.

## Config files

- `kitty -c A -c B` loads both files in order; with `-c` the default `kitty.conf` is not loaded unless named. `-o` options apply after all files.

## quick-access-terminal (layer-shell panel)

- `kitten quick-access-terminal` only toggles; it has no show/hide. The panel stays on the output it was first created on, its height is a fixed `lines` value (layer-shell never resizes it for exclusive zones), and it handles the layer surface's `closed` event (lid close) like a close request, which leaves it stuck on a confirmation. Why rtfs moved away from it: `INTENT.md` 下拉式終端機.
