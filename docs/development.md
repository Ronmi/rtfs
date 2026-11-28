# Development

How to run, check and test rtfs while working on it. Parts marked *(author)* describe the author's machine and workflow; forks set up their own. Why QuickShell behaves the way these steps work around: [research/quickshell.md](research/quickshell.md).

## Branches *(author)*

- `master` is always releasable. Fixes and finished features are committed there; release tags are cut from it.
- Experimental work that should not ship yet lives on its own branch and is rebased onto `master` (`git rebase master <branch>`) after every `master` commit. Currently none (`voice` was merged on 2026-11-29).
- The running shell follows the checked-out branch (`~/.config/quickshell` points at this working tree's `shell/`), so switching branches reloads it.

## QuickShell install *(author)*

- From the author's own `quickshell` deb (private Debian registry, `trixie/main`), pinned to the latest release tag (0.3.2 since 2026-11-07), not master. Built by the separate repo `~/raoh/my-quickshell`, which also owns the Qt-private-ABI rebuild rule (it links Qt private APIs; the package depends on `qt6-*-private-abi`) and the gcc-not-clang build note. Debian backports has an older 0.3.0 package; do not mix it in.
- Installed files: `/usr/bin/{quickshell,qs}`, QML type info for tooling in Qt's default import path `/usr/lib/x86_64-linux-gnu/qt6/qml/Quickshell/` (the modules themselves are statically linked), desktop file and icon.
- `libcpptrace1` (a `quickshell` dependency) comes from trixie-backports; enable backports on a new machine first.
- Editor tooling (qmlls; the author uses Emacs `qml-ts-mode` + lsp-mode): `shell/.qmlls.ini` (gitignored) must exist; the running QuickShell replaces it with a symlink to its generated config, whose import paths already include Qt's default path (no `QML_IMPORT_PATH` needed).
- API docs: use the versioned docs for 0.3.2 on quickshell.org; APIs differ between versions.

## Running the shell

- niri spawns `qs -n` at login (niri project config). Restart with `scripts/rtfs-restart` (or `rtfsctl shell restart`): it waits for the old instance to be gone and spawns the same argv through niri, so the instance gets niri's `environment`, not an agent's shell's. By hand: `qs kill`, wait until `qs list` shows nothing, then `niri msg action spawn -- qs -n` (`-n` refuses a duplicate instance; spawning too early silently starts nothing, seen 2026-11-29).
- After any restart, check `qs list` shows exactly one instance: `qs kill` sometimes leaves a restarted instance behind, sometimes nothing. Remove an extra one with `qs kill -i <id>`.
- Wait a few seconds after saving before `qs kill`: killing during a hot reload can crash qs on shutdown.
- To see a Qt logging category, restart with it enabled: `qs kill; niri msg action spawn -- env QT_LOGGING_RULES='<cat>.debug=true' qs -n`, then restart normally. Never leave `qt.qpa.wayland.textinput` on: it logs field contents, passwords included (debug it only with fake text in `lock preview`, then restart without it and delete that instance's `/run/user/$UID/quickshell/by-id/<id>/`).

## Checking a change

- QuickShell hot-reloads on save. Before telling the user to look, check that the count of `Reloading configuration` in `qs log --no-color` went up (take the count *before* the edit; the reload often lands within milliseconds). If it did not, `touch` the file or make a content change; if it still does not, restart qs.
- Then look for `ERROR` or `Configuration Loaded` in `qs log --no-color | tail`.
- **Restart qs after adding a new QML file** (hot reload does not pick up new types), after editing `PolkitDialog.qml` (the agent does not survive reloads), and when a just-added singleton seems dead.
- Temporary probes: use `console.warn`; `console.log` is hidden in `qs log`.
- **Windowless test**: put a `shell.qml` with `import QtQuick` / `import Quickshell` and `ShellRoot { Component.onCompleted: { console.log(...); Qt.quit() } }` (plus copies of the files under test) in a scratch dir, run `timeout 15 qs -p <dir>`, grep the output for `ERROR` and the log line. Use it to check new QML (especially generated files) before asking the user to look at anything. `timeout 5 qs -p shell/` checks the real config reaches "Configuration Loaded", but it starts a second instance with real windows; prefer the hot-reloading running instance.
- Settings without touching the real config: windowless `qs -p` with `XDG_CONFIG_HOME` pointing at a scratch dir.
- Scripts that talk to `qs ipc` reach the live instance and show real dialogs (`QS_CONFIG_PATH` does not isolate them). To test the no-instance path, put a fake `qs` first on `PATH`.

- IPC annotations: `scripts/ipc-lint` (needed for every IpcHandler change; see [core.md](components/core.md#ipc-and-rtfsctl)). The pre-commit hook runs `ipc-lint --index`; enable it once per clone with `git config core.hooksPath .githooks`. The release workflow runs it too.

## Looking at the screen

- No grim. `niri msg action screenshot-screen -p false --path <scratch>/shot.png` captures the *focused* output only and **overwrites the user's clipboard**: say so. Crop with PIL and read the image. eDP-1 screenshots are 1920×1200 physical (logical 1536×960).
- To screenshot a popup, open it after a short `Timer` delay or ask the user to click; forcing it visible at load misplaces it.
- Test notifications (`notify-send` is not installed): `gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications --method org.freedesktop.Notifications.Notify -- APP 0 ICON SUMMARY BODY '[]' '{"urgency": <byte 1>}' -1` (the `--` is required, otherwise `-1` is parsed as an option).
- Simulate a user resize of a window: `niri msg action set-window-height --id N <height>`.
- Avoid recording from the user's Bluetooth mic in tests (it switches the headset profile); `pw-record /dev/null` with the default source is enough to look like a recording app.

## Testing the lock screen safely

The lock screen is security-critical and can lock the user out. Details of how it works: [components/lock-screen.md](components/lock-screen.md).

- Use `qs ipc call lock preview` first: same content and real PAM in a normal overlay window.
- A real lock only with the user present, and with a recovery path ready: a direct `setsid -f qs -n` from an agent's shell (niri refuses `spawn` while locked), or from a TTY `WAYLAND_DISPLAY=wayland-1 swaylock`. Keep swaylock installed.
- Crash tests (`kill -SEGV` the qs process while locked) open a crash-report window per crash that the user sees later: warn them beforehand and close the windows afterwards (`niri msg action close-window --id`). Do not `qs kill` a crash-restarted instance (it crashes again). Afterwards SIGTERM the qs process and `niri msg action spawn -- qs -n` while unlocked, so the final instance's parent is niri, not the agent's shell.
- After `qs kill` while locked, qs can only be restarted from a shell directly or a TTY.
