# Bar

`shell/Bar.qml`: the status bar (replaced waybar), on `ShellState.barScreen`, at the top or bottom (`bar.position`). Shown only after settings are loaded. A faint dark mask behind it (like waybar) keeps light blocks visible on white wallpapers; the official gradient line is drawn on the side facing the windows.

The per-block decisions (colors, left-click only, always shown) and their reasons are in `INTENT.md` (狀態列). The system menu and wireless blocks have their own docs: [system-menu.md](system-menu.md), [wireless.md](wireless.md).

## Blocks and colors

From the right edge leftwards, member colors in TWICE age order:

| Block | File | Color | Click |
|---|---|---|---|
| System menu | `SystemBlock.qml` | nayeon | [system menu](system-menu.md) |
| Wireless | `WirelessBlock.qml` | jeongyeon | [wireless panel](wireless.md) |
| On-screen keyboard + voice | `OskBlock.qml` | momo | split by a divider: left toggles the [OSK](osk.md) (hover label), right toggles the [voice panel](voice.md); without the voice command (`Voice.available`) only the keyboard half and no divider |
| Tray | `TrayBlock.qml` | sana | SNI conventions, below |
| Clock | `ClockBlock.qml` | jihyo | clock panel (notification center + calendar) |
| Network | `NetworkBlock.qml` | mina | `NetworkPopup` |
| Temperature | `TemperatureBlock.qml` | dahyun | `TemperaturePopup` |
| Workspaces | `WorkspacesBlock.qml` | tzuyu | niri overview |

- Ink by contrast: dark on every fill except tzuyu (light).
- All eight blocks are always shown, with no per-block settings; an empty tray still shows a square sana block. **Keep this order when adding or moving blocks, and ask the user before changing it.**
- Every block reacts to left click only. Exceptions kept on purpose: OSK (click toggle + hover label) and tray (below).

## Block details

- **Clock**: format from `bar.clockFormat`; seconds are refreshed only when the format contains them. DND shows a crossed bell before the time; unread notifications a chaeyoung dot after it. Click or IPC `notifications toggleCenter` opens `ClockPopup` (notification center on the left, `CalendarView`/`MonthView` on the right).
- **Network**: connection icon + ↓/↑ rates. State from `Quickshell.Networking` (NetworkManager); rates from `/proc/net/dev` every `bar.interval.network` seconds (Networking has none). `NetworkPopup` shows connection, interface, IP and gateway from one `ip -j` call per open. Block width changes with the rates (accepted, `INTENT.md` 不是問題).
- **Temperature**: CPU Package temperature · fan rpm · power profile icon (leaf / balance-scale / rocket). Fan rpm is always shown (0 when stopped) at a fixed 4-digit width. The whole block turns jihyo (warning) or chaeyoung (critical) when hot. `TemperaturePopup`: CPU (cores 4 per row), fans and chassis (Framework EC), other devices, power profile buttons (hidden until `PowerProfileState.ready`). Data from `Sensors` ([core.md](core.md#data-source-helpers)).
- **Workspaces**: only the bar screen's workspaces. Active = chaeyoung pill with the number, urgent = jihyo, others = small translucent light dots (45 % light ink). `model: Niri.workspaces.length` so dots animate ([research/qt.md](../research/qt.md)). Click toggles the niri overview.
- **Tray**: StatusNotifierItem icons; `Passive` items hidden. Left = activate (menu-only items open the menu), middle = secondary, right or long press (500 ms) = menu, wheel = to the app, app tooltips (not while a menu is open). Menus are drawn by `TrayMenu.qml` (submenus switch inside one panel with a 「返回」 entry; `_` mnemonics stripped; theme icons checked with `Quickshell.hasThemeIcon` first). Icon order is not managed.

## Compact bar

`Theme.barCompact` is true when the bar screen is narrower than 1200 logical px (e.g. the panel rotated to portrait); keyed on width, not on tablet mode. Blocks then drop the SSID, the year, network/temperature icons and separators, use short rate units, and the tray shows one icon plus an overflow list: the most recently changed NeedsAttention item, else the most recently changed item ("changed" = appeared, icon or status; not tooltip — switching input methods changes the icon, so the IM tends to show).

## Shared bar parts

- `shell/PanelPopup.qml`: frame for every panel opened from a block. Not an xdg_popup (niri does not dismiss those when another window is clicked, [research/niri.md](../research/niri.md)): a full-screen transparent `PanelWindow` per screen, Overlay layer, Exclusive keyboard (so it beats kitty's Exclusive Top panel), panel drawn inside; clicking outside or Esc closes it.
- `shell/Tooltip.qml`: hover tooltip as an xdg_popup (no grab needed), short show delay, `SHELL_RAISED` background.
- `shell/OverviewButton.qml`: while the niri overview is open, a 「所有程式」 button over the clock on every screen opens the [launcher](launcher.md) on that screen. Setting `launcher.overviewButton`: never / tablet / always.
- Naming: bar modules `*Block.qml`, panels `*Popup.qml`.
