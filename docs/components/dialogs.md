# Dialogs: rtfs-ui, adapters, polkit, pinentry

A generic UI toolkit over QuickShell IPC, the zenity adapter on top of it, and the password dialogs. Decisions and reasons: `INTENT.md` (對話框工具).

## Layers

1. **Adapters** translate another tool's CLI into a spec and the result back into stdout + exit codes. Only adapters know the tool they imitate.
   - `scripts/rtfs-zenity`: every option in the zenity 4.1.90 manual; behavior the manual doesn't describe follows the 4.1.90 source (`gitlab.gnome.org/GNOME/zenity`, tag 4.1.90). Undocumented corner cases (e.g. options used with the wrong dialog type) are not handled. Deliberate differences are listed in its docstring. Forwards SIGTERM/SIGHUP to rtfs-ui, which closes the dialog. Prints scale partials only with `--print-partial`.
   - `scripts/rtfs-pinentry`: below.
   - Not written: yad and kdialog adapters.
2. **`scripts/rtfs-ui`**: frontend-agnostic client. JSON mode: spec JSON in, result JSON out, `--stream` for updates and events; full protocol in its docstring. Subcommand CLI (argparse, in `cli_parser()`; `rtfs-ui <info|warning|error|question|entry|password|list|text|scale|number|calendar|color|font|progress|file|osd> [opts]`, see `--help`): plain-text stdout, exit codes 0 ok / any custom button, 1 cancel/dismiss, 5 timeout, 2 error; `--json` prints the raw result; the main field id is always `v`; `file` prints one path per line. Dispatch: first argument `-h`/`--help` or starting with a letter = CLI, otherwise JSON mode. Forms, icons, image, drop and button fields are JSON-mode only.
3. **`shell/Dialogs.qml`**: one IPC target `ui` (ping/open/update/close/take + `ready` signal). A spec picks a **container** and lists **fields**. New kinds = new field types or spec keys, never new IPC targets.
4. **Shared QML parts** that every dialog in the shell uses: `DialogFrame` (modal frame), `DialogBody`, `DialogButton`, `DialogInput`, `DialogCheckBox`, `DialogScrollBar`, `MonthView` (also used by the clock panel). **In-shell features use these directly; never call rtfs-ui or IPC from inside qs.**

## Containers and fields

- `window` (default, like zenity): `DialogWindow.qml`, a QuickShell `FloatingWindow`, light theme, never modal. Needs the niri window rule `match app-id="^org\.quickshell$"` → `open-floating true` (see README.Debian), or resizable windows get tiled.
- `modal`: `DialogModal.qml`, dimmed overlay, dark theme, queued one at a time.
- `file`: `DialogFile.qml` runs `scripts/rtfs-portal` (xdg-desktop-portal file chooser; spec title/save/directory/multiple/filename/filters[{name,patterns}]/timeout → `values.paths`). A future own chooser replaces only this file.
- `osd`: goes to the `Osd` singleton ([osd.md](osd.md)); one at a time, a new one replaces the old (old request ends with reason `replaced`); the client waits until it disappears.
- Fields `Field<Type>.qml` (base `DialogField.qml`): entry, number, text, label, check, list, scale, calendar, color, font, progress, image, icons (incl. app picker), drop, button. `FieldLabel` `tone: "error"` = red glyph + bold text (no red text color is readable on dark panels). `entry` and editable `text` fields can carry a mic button (spec `voice`, `voiceIntent`), and container `voice` records directly (`rtfs-ui voice`); both in [voice.md](voice.md).
- Colors: components use only role names from `Theme.dialogDark`/`Theme.dialogLight` (passed as `theme`), never `Colors`. Window = light, modal/ConfirmDialog/PolkitDialog = dark.
- Single-line inputs (`DialogInput`) strip `\r`/`\n` on every change. Tab moves focus between fields (`FieldText` moves focus instead of inserting a tab).

## Protocol facts (verified, not guessed)

- **Results are not broadcast.** The `ready` signal carries only `<id>` (or `* <generation>` on reload); the client fetches its messages with `take(id, token)`, whose return value goes only to the caller. Verified with a separate `qs ipc listen` that a password never appears on the signal.
- **Take tokens**: the first `ping(id)` creates the mailbox and returns a token (later pings return ""); each `take` returns `{token: next, messages}` and rotates it; a wrong token gets `{denied: true}` and rtfs-ui errors out loudly. Tokens are issued by qs, never by the client, because `qs ipc call` argv is readable via `/proc/*/cmdline`; argv only ever shows spent tokens. Randomness is `Math.random` (no CSPRNG in QML; outputs are not observable). Verified: an attacker's listen+ping+take gets nothing, replaying a spent token is denied, `qs log` has no args/return values. Mailboxes idle > 2 min are dropped only when the request is no longer shown or queued. These tokens only stop casual races: any same-uid process can read the shell's memory anyway. **Sandboxed apps must not get access to `xdg-run/quickshell`** (the IPC socket).
- The client pings until its own ping arrives on `qs ipc listen`, then opens (listen must be connected before results fire). While qs starts or reloads, `ping`/`listen` fail → retry every 3 s, restarting listen.
- On reload the dialog is lost: the host sends `* <generation>` 500 ms after load (signals during load are lost, [research/quickshell.md](../research/quickshell.md)); the client aborts only if it differs from its ping's generation.
- **Events**: every mid-dialog event carries `values` (all field values, like the final result) except secret fields (password entries only come back in the final result). Every valued field sends `change` on *user* edits by default; entry/text/number debounce 300 ms (each event costs a `qs ipc call` process in the client). Initial values and changes caused by an update never send `change` (no echo loops). Fields nested inside another field (FieldFont's list/number/checks) are not `managed` and stay silent.
- **Updates**: a patch writes `text`/`value`/`checked` whenever the key is present (fields implement `applyPatch(fp)`), even if equal to the previous spec value.
- **Sizing**: a window container without `height` follows its content after updates (grow and shrink) until the user resizes it (resize trick in [research/quickshell.md](../research/quickshell.md); `DialogWindow.qml` forces the redraw by flipping a 1 px near-transparent Rectangle). With extra height and no expanding field, the button row takes it (buttons at the bottom).
- Killing a script that calls `rtfs-zenity` inside `$(...)` does not reach `rtfs-zenity`.
- Not done: tray icon (yad `--notification`/`--appindicator`), yad notebook/paned (XEmbed), print, loading URLs (no web engine).

## Users of the toolkit *(author)*

The niri project's former `fuzzel --dmenu` call sites (`niri-tools menu`, `power-profile`, `wallpaper`, `mirror-toggle`) call `rtfs-zenity --list --modal` (hidden index column for `--index` users). `rtfs-ui`, `rtfs-zenity`, `rtfs-pinentry`, `rtfs-type` are linked into `~/bin` on the dev machine and into `/usr/bin` by the package.

## polkit agent

`shell/PolkitDialog.qml`: QuickShell's `PolkitAgent` with a `DialogFrame` (dark). Lets the user pick an identity when more than one can authenticate (switching restarts the conversation, polkit's behavior). PAM's untranslated "Password:" prompt is replaced with Chinese; other prompts are shown as is. Esc, clicking the dimmed area or 「取消」 cancels. Only runs under niri (QuickShell is only started there); another polkit agent (e.g. MATE's, started by xdg autostart) must be disabled under niri (see README.Debian). Restart qs after editing it ([research/quickshell.md](../research/quickshell.md)).

## pinentry

`scripts/rtfs-pinentry`: Assuan pinentry on top of rtfs-ui, **modal container only** (exclusive keyboard).

- Uses rtfs only if `qs list` (text output; the JSON has no display) shows an instance on the caller's `WAYLAND_DISPLAY`; otherwise execs another pinentry: the package registers rtfs-pinentry itself as the `/usr/bin/pinentry` alternative, so `/usr/bin/pinentry` would loop back; `fallback_pinentry()` picks a manually selected member of the alternative group, else the highest-priority non-rtfs one (usually pinentry-gnome3, which falls back to curses). gpg-agent is shared by every session and by SSH/tty use, hence the check.
- Commands: SETDESC/SETPROMPT/SETTITLE/SETERROR/SETOK/SETCANCEL/SETNOTOK/SETTIMEOUT/GETPIN/CONFIRM/MESSAGE/OPTION/GETINFO; OK/ERR/`D` lines with percent-escaping; error codes copied from `pinentry-curses` 1.3.1 ([research/system.md](../research/system.md#desktop-portal-gnupg-polkit)). SETERROR = label field with `tone: "error"`. SETREPEAT = a second entry in the same dialog (shown again with SETREPEATERROR when they differ). Quality bar, SETGENPIN and SETKEYINFO are accepted but ignored; OPTION always answers OK. Details in its docstring.
- Setup: the package registers the alternative (`debian/postinst`, priority 95, above pinentry-gnome3), so `gpg-agent.conf` needs no change; installs from a clone set `pinentry-program` instead (README.Debian, INSTALL).
- Python cannot mlock the passphrase (QuickShell does not either).
