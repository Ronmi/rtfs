# Core: theme, i18n, settings, shared state, niri

The singletons and generated files every other component builds on. Why things are this way (user choices and their premises): `INTENT.md`. Platform facts: [research/](../research/).

## Colors and theme

- `theme/palette.sh` is the single color source. `scripts/theme-gen` generates `shell/Colors.qml` (every role, camelCase: `SHELL_BG` → `Colors.shellBg`) and `theme/gtk3.css`/`gtk4.css` (GTK named colors), `theme/qt6ct/twice.conf`, `theme/niri-colors.kdl` (window border). Never edit generated files; commit them after regenerating. `theme-gen` refuses role names that would become `on[A-Z]…` properties ([research/qt.md](../research/qt.md)).
- Never hard-code palette colors in QML. The palette's design rules (member colors as fills, attention-level scale, contrast ≥ 4.5) are in the niri project's `memories/twice-theme.md` *(author)*.
- `shell/Theme.qml` (hand-written `Theme` singleton): shared non-color style. Fonts: `barFontFamily` for bar block text, `uiFontFamily` for tooltips, panels, menus and dialogs; both default to the generic `sans-serif` (`INTENT.md` 設計原則). Also bar block metrics, bar position (`barAtBottom`), `barCompact` (see [bar.md](bar.md#compact-bar)), dialog color roles (`dialogDark`/`dialogLight`), OSD style (`osd`). Fonts and bar position come from `Config`.
- **UI text sizes are always `Theme.fontPx(<px at size 14>)`** so the `appearance.fonts.uiSize` setting scales them; never a bare `font.pixelSize: 15`. Panel widths do not scale.
- Icons come from two fonts, picked per icon by taste: `Material Icons` (mostly the system menu and wireless panel; codepoints from `/usr/share/fonts-material-design-icons-iconfont/scss/_variables.scss`) and FontAwesome 4.7. Either is fine for new icons.

## Interface text (I18n)

- `shell/I18n.qml` (`I18n` singleton): every UI string is `I18n.tr("繁中原文", ...args)` with `%1`/`%2` placeholders. Never concatenate translatable text; the source string must be a literal so `scripts/i18n-update` finds it.
- Tables `shell/i18n/<lang>.json` (source → translation, empty = source), built by `scripts/i18n-update <lang> [--check]`. Language from `LANGUAGE`/`LC_ALL`/`LC_MESSAGES`/`LANG` like gettext. `I18n.locale` for date formatting; date format strings are translatable too. `qsTr` is not used (QuickShell loads no `.qm`).
- `ConfigSchema.js` labels/descriptions are translated in `Config.qml`, so schema text stays plain strings.
- Python scripts use `scripts/rtfs_i18n.py` (`tr()`, same tables). They add their own real dir to `sys.path` because they run with `python3 -I` and through `/usr/bin` symlinks.
- No translation ships; `shell/i18n/README.md` explains how to add one.

## Settings

- `shell/ConfigSchema.js` is the single source for settings: keys, types (bool/int/number/string/enum/list/output), defaults, ranges, labels/descriptions. The part after `var schema =` must stay strict JSON.
- `shell/Config.qml` (`Config` singleton) reads `~/.config/rtfs/config.yaml` (per machine, outside the project; converted with python3-yaml, reloaded on save). Bad values fall back to defaults with a notification (`Config.notify`). String settings containing a line break are rejected. `Config.save(values)` writes only non-default keys; comments are not kept.
- **Adding a setting**: add it to the schema; a new top-level group also needs `readonly property var <group>: data.<group>` in `Config.qml` (else `Config.<group>` is undefined and only a runtime warning shows it); use `Config.<group>.<key>`; run `scripts/gen-config-example` (regenerates `config.example.yaml`; never edit that file by hand). The settings window picks it up automatically.
- Top-level groups are the settings pages, organized by function like GNOME Settings: appearance (wallpaper + fonts), bar, notifications (timeout + OSD), lock, launcher, terminal (drop-down terminal), osk, voice, user. An option of a bar block itself (refresh interval, battery thresholds shown by the menu) goes under `bar`. Nested groups render as sections inside a page. The YAML structure follows the pages, so moving a key is a config-file migration.
- `shell/Settings.qml` + `shell/SettingsWindow.qml`: settings window (IPC target `settings`: open/close; system menu entry 「設定」). A light `FloatingWindow`, one page per top-level group; fields are the dialog `Field*.qml` laid out by `DialogBody` (descriptions use the field `hint`). Tab moves between fields and the page scrolls to the focused one; buttons are not in the Tab chain (Enter = default, Esc = cancel).
- The backlight device is auto-detected, not a setting.

## Shared state

- `shell/ShellState.qml` (IPC target `shell`):
  - `tabletMode`: niri's switch-events write `$XDG_RUNTIME_DIR/rtfs-tablet-mode` and call `qs ipc call shell setTabletMode true|false`; the file lets a qs started later (or restarted) know the current state.
  - `screensOff`: set by `AutoLock` while it has powered the monitors off (manual niri power-off is not tracked). Pause polling with it.
  - `restart()` (IPC `shell restart`, public; the system menu's 「其他 → 重新啟動 shell…」 too): refuses while locked (a qs killed while locked can only be restarted from a terminal or TTY), otherwise `niri msg action spawn -- scripts/rtfs-restart`, so the helper outlives the shell and the new shell gets niri's environment. `rtfs-restart` finds this shell's instances in `qs list --all` (config path realpath = its own `../shell/shell.qml`), remembers the first one's argv from `/proc/<pid>/cmdline`, `qs kill --pid`s them and waits until none is listed (QuickShell sometimes restarts a killed instance under a new id), spawns the same argv through niri (default `qs -n -p <shell dir>`), waits for it and kills any extra instance. Needed after package upgrades: hot reload misses new QML types and cannot replace qs itself. Tested 2026-11-29 through `rtfsctl shell restart`: one new instance, same argv, niri's environment.
  - `barScreen`: the `bar.output` screen, else the first screen (the default; also when the configured screen is not connected). Use it instead of looking up `Config.bar.output`. Notifications and the OSK go there; OSD and dialogs fall back to it. `shell.qml` creates the bar, the notification banners and the OSK window in a `Variants` over `[barScreen]`, so all three are re-created when it changes: a window left on a removed output stays hidden ([research/quickshell.md](../research/quickshell.md)). Verified 2026-12-08 with `niri msg output eDP-1 off`/`on` (the bar moved to DP-1 and back). Side effect: the re-created `SystemBlock` registers IPC target `menu` while the old one still exists, which logs "Handler was registered but will not be used"; the registry switches to the new handler when the old one is destroyed (`menu open` checked).
- `shell/shell.qml` touches singletons that must register IPC or act at startup (`ShellState`, `Launcher`, `Dialogs`, `LockScreen`, `Settings`, `AutoRotate`); singletons are otherwise created on first use. Add new ones there when they need the same.

## IPC and rtfsctl

- Every function and signal directly inside an `IpcHandler` has `// @ipc public: <description>` or `// @ipc internal: <why not>` in the comment block right above it (why: `INTENT.md` 給其他程式用的指令). Parameters and return values must be typed (`string`/`int`/`bool`/`real`/`color`, return also `void`); QuickShell does not export untyped ones.
- `scripts/rtfs_ipc.py` parses them from `shell/*.qml` (line based, relies on qmlformat layout). `scripts/rtfsctl` (`/usr/bin/rtfsctl`) reads that list at every run, so there is no generated file: it lists public functions with their descriptions (through `tr()`; `scripts/i18n-update` collects them), checks argument count and types, checks `qs ipc show` for the exact signature (`qs ipc call` exits 0 on an unknown target or function, verified 2026-11-28), then runs `qs ipc call -- …`. Exit 2 = usage, 3 = no instance or the running shell lacks the function. Signals are not exposed by rtfsctl yet.
- `scripts/ipc-lint` fails on a missing or malformed annotation, untyped parameters, missing return type or duplicate target/name; with a running instance it also requires the parsed list to equal `qs ipc show` (catches parser misses). `--index` checks the staged files and skips the live comparison. Runs in the pre-commit hook and the release workflow ([development.md](../development.md#checking-a-change)).
- Internal today: target `ui` (rtfs-ui's protocol) and `shell.setTabletMode`. niri binds keep calling `qs ipc call` directly.
- Anything with a toggle also gets idempotent `open`/`close` or `set<X>`/`get<X>` (why: `INTENT.md`); lint cannot check this.
- While qs reloads, `qs ipc show` exits 0 with no targets (2026-11-28); `live_show()` treats that as no instance.

## niri

- `shell/Niri.qml` (`Niri` singleton): niri IPC over `$NIRI_SOCKET`, one event-stream connection keeping `workspaces` and `windows` state and one request connection, both reconnecting by themselves (QuickShell's `Socket` does not). `focusedWindow` = keyboard focus, null while a layer surface has it. Handles `WindowLayoutsChanged` too (size/position changes arrive only there). Signals `workspaceActivated(id, focused)` and `windowFocusChanged(id)` (-1 = none) fire after the state is updated. Actions by id: `focusWorkspace`, `focusMonitor`, `focusWindow`, `moveWindowToWorkspace(windowId, workspaceId, focus)`, `setWindowSize(id, w, h)` (logical px). Reuse it for anything niri-related instead of spawning `niri msg`. Arrays are replaced on every update (matters for `Repeater`, see [research/qt.md](../research/qt.md)).

## Power profiles

- **Never reference `PowerProfiles` from `Quickshell.Services.UPower` outside `shell/PowerProfileState.qml`**: any binding on it blocks the whole config load until power-profiles-daemon is up, ~20 s at boot ([research/system.md](../research/system.md#boot-gdm-plymouth-and-power-profiles-daemon)). Reading the `PowerProfile.*` enums is fine.
- `PowerProfileState` runs `gdbus wait --system org.freedesktop.UPower.PowerProfiles` and only evaluates `PowerProfiles` after it exits 0. API: `ready`, `profile`, `hasPerformanceProfile`, `set()`. Before `ready` the bar shows a dim question-mark placeholder and the temperature panel hides the profile section.

## Data-source helpers

- `shell/Battery.qml`: UPower battery devices and display helpers.
- `shell/Sensors.qml`: hwmon temperatures and fans, every `bar.interval.sensors` seconds (default 3), by one `grep` over sysfs (hwmonN numbers change and `FileView` cannot list directories; one grep is a consistent snapshot). Sensors are found by hwmon `name`: Intel `coretemp` (Package + cores), AMD `k10temp`/`zenpower` (Tdie, else Tctl, as Package; Tccd as per-CCD device sensors; AMD tested only with fake sysfs data), Framework `cros_ec` (its `_max` values are bogus and ignored). System batteries are found by `type`/`scope` (power from `power_now` or `current_now × voltage_now`). Same data as the niri project's `scripts/temp`.
- `shell/Backlight.qml`: see [osd.md](osd.md).
