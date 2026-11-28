# System menu and hardware features

`shell/SystemBlock.qml` + `shell/SystemPopup.qml`: the main menu, GNOME quick-settings style. Also the hardware-facing singletons it shows: `Battery`, `Mirror`, `Screenshot`, `AutoRotate`, `Privacy`, `HeadsetPrompt`. Decisions and reasons: `INTENT.md` (系統選單).

## Bar block (nayeon)

Shows, left to right as present: 4-level volume icon; laptop battery icon + % (hidden without a laptop battery; low = chaeyoung text); music note while any MPRIS player is playing; monitor icon while keep-awake is on; mic icon while the mic is on (chaeyoung while recording); chaeyoung camera icon while the camera is in use; power icon. Left click opens the menu; IPC target `menu` (toggle/open/close, ignored while locked) for a hotkey (author: niri `Mod+Escape`).

## Menu

Top to bottom:

- **Header**: avatar and name (name: setting `user.*` → passwd GECOS via `getent` → `$USER`; avatar: `user.avatar` → `/var/lib/AccountsService/icons/$USER` → `~/.face`; QuickShell 0.3.2 has no AccountsService service). Reboot…/poweroff… as large, widely spaced icon buttons at the top right.
- **Volume slider** + expandable sound section: output devices (`Pipewire.preferredDefaultAudioSink`), input devices (`preferredDefaultAudioSource`) with mic mute/slider, 「音效設定…」 → `pavucontrol`. While an app records (a non-monitor `AudioInStream` node), the mic slider moves up under the volume slider, like GNOME. Dragging the sliders also shows the [OSD](osd.md).
- **Brightness slider** (`brightnessctl`, changes coalesced).
- **Media card** (`Quickshell.Services.Mpris`), only while a player exists: cover from `trackArtUrl` (music-note fallback), title, artist · position (refreshed by calling `positionChanged()` every second while open and playing; MPRIS does not push it), prev/play/next. Shows the playing player by default; a swap button with several players; the choice resets on close.
- **Toggle tiles** (`MenuTile`, two-column `Flow`): keep-awake (`IdleInhibitor` on the bar window, not persisted), auto-rotate (when a sensor exists), mirror (only with an external screen), wallpaper rotation (only with `appearance.wallpaper.dirs`; toggle = `Wallpaper.setPaused`, disabled when the `rotate` setting is off; side button = `Wallpaper.next()`).
- **Battery lines** (peripherals collapsed).
- **Option list**: screenshot (expands region/screen/window), settings, 「其他」 collapsed with lock/suspend/hibernate/restart shell…/logout…. Entries ending in … ask with `ConfirmDialog`.

Shared parts for the dark quick-settings menus (system menu, wireless panel): `shell/Menu{Label,Icon,Separator,Entry,Tile,SectionTitle}.qml`. `MenuTile` has an optional one-shot side button (`action`/`actionClicked`) and `toggleEnabled`. Widths are set by the user of the component. `ConfirmDialog.qml`: GNOME-style confirm (Cancel + chaeyoung confirm button); Esc or clicking the dimmed area cancels; no Enter shortcut.

## Mirror

`shell/Mirror.qml`: presentation mirroring of the built-in panel (first `eDP`/`LVDS`/`DSI` screen) to an external screen with a detached `wl-mirror --fullscreen-output` (niri 26.04 has no native mirroring; same approach as the niri project's `scripts/mirror-toggle`). `active` = a niri window with app_id `at.yrlf.wl_mirror` exists, so mirroring started elsewhere counts and survives qs reloads; stop = `pkill -x wl-mirror`. Two or more external screens → the menu expands a target list (not verified with real screens, nor with a real projector).

## Screenshot

`shell/Screenshot.qml` over niri's screenshot actions:

- region = niri's own UI;
- screen = direct with one screen, else a click-to-pick overlay (official-gradient frame) on every screen, then `FocusMonitor` + `ScreenshotScreen` (which only captures the focused output);
- window = an overlay hit-testing a `Windows` snapshot (`layout.tile_pos_in_workspace_view`/`tile_size` on active workspaces; floating above tiled, floating order guessed by `focus_timestamp`), then `ScreenshotWindow` by id.

The pickers exist because clicking the bar moves focus to the bar's screen. Actions are sent 200 ms after the menu/overlay hides.

## Auto-rotate

`shell/AutoRotate.qml`: built-in panel auto-rotation, GNOME-like. Entering tablet mode turns it on; leaving turns it off and rotates back to normal. The menu tile toggles it in either mode; manual off keeps the current orientation (the corner case "manual on in laptop mode, then off while sideways" is left unhandled on purpose). Runs `stdbuf -oL monitor-sensor --accel` (iio-sensor-proxy) only while on, plus a one-shot probe at startup (`available`). Maps left-up/bottom-up/right-up → niri `Transform` `"90"`/`"180"`/`"270"` (and `"Normal"`). Per-screen `Variants` delegates must guard `modelData` with `?.` because rotation briefly nulls it. Works while locked.

## Privacy indicators

`shell/Privacy.qml`, fed by `scripts/rtfs-privacy`:

- `micSwitch`: Framework hardware mic switch via EC host command `0x3E14`, null without one. EC polled every second, paused via stdin `pause`/`resume` while `ShellState.screensOff`. `/dev/cros_ec` needs a uaccess udev rule; the package deliberately does not ship one (`README.Debian`).
- `micOn`: the switch, else whether any `AudioSource` node exists (a mic is connected).
- `recording`: a non-monitor `AudioInStream` exists.
- `camera`: some process has `/dev/video*` open; inotify on the device nodes, `/proc` scanned only on events (~20 ms per scan).
- No menu tiles: hardware switches cannot be toggled. The FW12 camera switch cannot be read ([research/system.md](../research/system.md#hardware-framework-laptop-12)).

## Headset prompt

`shell/HeadsetPrompt.qml` + `scripts/rtfs-jack`: GNOME's "what did you plug in" for combo jacks, as a notification with 耳機/耳麥 buttons. The QML only runs the helper. The helper watches `alsactl monitor` jack events, waits 800 ms, reads `pw-dump`, and asks when an output route and a `port.type` headset input route in the same `port.availability-group` both turn available (the state at startup is not asked). Buttons set the input Route with `pw-cli set-param` (耳機 = highest-priority available input outside the group). Ignoring the prompt keeps WirePlumber's pick (the internal mic). Every plug asks again because WirePlumber does not remember the choice. Tested with 3-pole headphones only ([research/system.md](../research/system.md#audio-fw12-combo-jack-pipewire-wireplumber)).

## Battery

`shell/Battery.qml`: UPower battery devices and display helpers for the menu and block. Thresholds `bar.battery.warning`/`critical`.

## Status

Not verified by real use: output-device switching, dragging the sliders, keep-awake actually blocking the idle lock, clicking in the screenshot pickers, hibernate, the mirror target list with 2+ external screens, a real projector, a 4-pole headset.
