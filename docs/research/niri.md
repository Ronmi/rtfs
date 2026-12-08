# Research: niri

Facts about niri that rtfs depends on, from reading its source or live tests. Versions: niri v26.04 (until 2026-11-08), then the author's own build 26.04+git20261107.9955d92 (includes PR #4548). Items marked *(v26.04)* were observed on v26.04 and not re-checked on 9955d92; re-check any item before relying on a change in behavior, and when upgrading niri.

## Layer surfaces and focus

- **Keyboard focus for layer surfaces** *(v26.04)* (`update_keyboard_focus`, `src/niri.rs`): only the *active output* is checked, Overlay before Top; within a layer an Exclusive surface beats an on-demand one, and among Exclusive surfaces the first found wins. So a panel on a non-active output gets no keyboard focus.
- *(v26.04)* **niri hands focus to newly mapped OnDemand layer surfaces** (`src/handlers/layer_shell.rs`): a notification banner with OnDemand stole the keyboard on every notification (2026-11-06).
- Surfaces in the same layer stack by map order: a surface mapped later is on top (2026-11-08).
- **An xdg_popup from a layer surface is not dismissed by clicking another window** (`PopupWindow` with `grabFocus`, also waybar's GTK menus), only by clicking the desktop or the bar *(v26.04)*. Root cause not found (the grab handler looked fine on reading).
- *(v26.04)* During the overview and workspace-switch animations niri draws Top/Overlay layers above everything (`render_above_top_layer` is false then); `place-within-backdrop` only works for Background-layer surfaces. So a Top-layer panel covers the overview.
- `niri msg -j layers` lists layer surfaces with layer and keyboard interactivity. kitty's hidden quick-access-terminal: v26.04 reported it as `Background` + keyboard `None` when hidden and `Top` + `Exclusive` when shown; on 9955d92 (same kitty 0.50.0) the layer stays `Top` in both states and only keyboard interactivity flips (2026-11-10).
- A window opened by QuickShell's `FloatingWindow` (app id `org.quickshell`) is tiled unless a window rule makes it floating.

## Floating windows

Tested 2026-11-30 / 2026-12-01 on 9955d92 with a floating kitty window (rule: `open-floating`, `default-floating-position x=0 y=0 relative-to="top"`).

- `default-floating-position … relative-to="top"` is relative to the working area: y = 0 lands right under the bar's exclusive zone.
- A window that unmaps and maps again is a new window to niri (new id, `open-*` rules and default sizes applied again; `handlers/compositor.rs`).
- **A new window does not take focus from a fullscreen window** (`workspace.rs`: "Don't steal focus from an active fullscreen window"); `FocusWindow` afterwards works.
- `MoveWindowToWorkspace` with `focus: false` keeps the floating position and size and leaves focus and the view where they are. The CLI's index reference means the index **on the window's current output**; the IPC action also takes `{ Id: n }`.
- `move-window-to-monitor` keeps the size (a 1536-wide window stayed 1536 wide on a 1920-wide output) and puts it at y = 0 of that output.
- niri does not move or shrink a floating window when the working area shrinks (the OSK's exclusive zone appearing); `set-window-height --id N <px>` (logical pixels) keeps the top edge in place, even past the working area.
- Size and position changes come as `WindowLayoutsChanged { changes: [[id, layout], …] }`, not `WindowOpenedOrChanged`.
- A newly mapped window that takes focus arrives only as `WindowOpenedOrChanged` with `is_focused: true`; no `WindowFocusChanged` follows, and the previously focused window gets no event. The client must clear the others itself (seen in the event stream 2026-12-08: gdebi-gtk opened from the drop-down terminal, and the re-shown terminal itself).
- No animation settings per window rule; open/close animations are global.

## Session lock

- If the lock client dies while locked, the session stays locked (solid red). `Niri::lock()` accepts a new lock when the old client is dead (log: "locking session (replacing existing dead lock)").
- While locked, niri ignores `niri msg action spawn` and every other action that is not allow-when-locked (`do_action` in `src/input/mod.rs`).
- `lock_surface_focus` (9955d92) gives the keyboard to the lock surface of the output *under the cursor*, else the active output. Keys pressed while that output has no lock surface yet are dropped.
- On resume with the lid opened right away, niri processed the lid event and the queued keys in one burst (unlock 0.26 s after "lid opened", 2026-11-25).

## Outputs, actions and IPC

- `Output` `Transform` takes `"Normal"`, `"90"`, `"180"`, `"270"`; `"_90"` is rejected. On the FW12, the display accelerometer, touch and pen all follow the transform (2026-11-18).
- *(v26.04)* No native output mirroring.
- `ScreenshotScreen` only captures the focused output. Screenshot actions also overwrite the clipboard.
- `Windows` reports `layout.tile_pos_in_workspace_view`, `tile_size` and `focus_timestamp`; it does not report the stacking order of floating windows.
- `niri msg action focus-workspace` cannot target a workspace by id (the IPC action can).
- niri IPC cannot tell which output a touch device is mapped to.
- `PowerOffMonitors`: the author's external monitor (DP-1) drops its DP link when woken and reconnects ~1.2 s later, so its outputs (and lock surfaces) are recreated (2026-11-25).
