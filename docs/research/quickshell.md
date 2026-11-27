# Research: QuickShell 0.3.2

Facts about QuickShell found while building rtfs, by reading its source or by live tests on the dev machine (QuickShell 0.3.2, Qt 6.8.2, Debian trixie). No decisions here: what rtfs does about them is in the component docs and `INTENT.md`. Re-check the marked items when upgrading QuickShell.

## Services and types

- **`WlSessionLock` never emits `lockedChanged` on unlock or on a failed lock** (re-check on upgrade). `WlSessionLock::unlock()` (`src/wayland/session_lock.cpp` ~181) unlocks the manager *before* checking `isLocked()`, so `lockStateChanged` is never emitted. Found 2026-11-07 when the first lock screen relied on `onLockedChanged` and left its flag file behind.
- `WlSessionLock` (`locked`, `secure`, default property = surface component → `WlSessionLockSurface` per screen) survives hot reload (`onReload` hands the manager over). `WlSessionLock::updateSurfaces` only creates/destroys surfaces for added/removed screens; existing ones are kept (read 2026-11-25).
- `PamContext`: password is handed over in `onResponseRequiredChanged` after `start()`.
- **`IdleMonitor`: changing `timeout` while enabled has no effect**, and toggling `enabled` off/on in the same handler doesn't help either; disabling and re-enabling via `Qt.callLater` works (tested 2026-11-07). Re-check on upgrade.
- **`PowerProfiles` blocks the whole config load until power-profiles-daemon is up**: its constructor builds a `QDBusInterface`, which introspects synchronously and triggers D-Bus activation. Any binding on `PowerProfiles` (even in a hidden popup) instantiates it. Reading the `PowerProfile.*` enums does not. Why ppd starts late on this machine: [system.md](system.md#boot-gdm-plymouth-and-power-profiles-daemon).
- `PersistentProperties`: `var` properties holding JS objects/arrays come back `undefined` after a hot reload (the objects belong to the old engine); strings and bools survive (2026-11-07).
- **`IpcHandler` signals emitted during load are not delivered to `qs ipc listen`**: not from `Component.onCompleted`, not from `Quickshell.onReloadCompleted`, not even with `Qt.callLater` there (the forwarding is connected in `IpcHandler::onPostReload`, apparently later). A 500 ms `Timer` worked (2026-11-06). Listeners survive reloads (matched by target name).
- `qs ipc listen`/`call` fail and exit while the target is not registered yet (startup/reload). `qs ipc call` exits 255 when no instance runs.
- `qs ipc call <target> show` does not call a function named `show`: it prints the target listing instead.
- The IPC server logs only connections: `qs log` contains no call arguments or return values (2026-11-07).
- **`Socket` does not reconnect** after a disconnect or a failed connect (`targetConnected` is cleared once connected). Its change signal is `connectionStateChanged` (handler `onConnectionStateChanged`, not `onConnectedChanged`).
- **Pipewire `PwNode.properties` is empty until the node is bound by a `PwObjectTracker`** (2026-11-17: only the tracked default sink/source had `media.class`). Node `type` (`PwNodeType.AudioSource`, `AudioInStream`, …) is available without tracking.
- `PolkitAgent` does not survive hot reloads cleanly: after a reload it still reported `isRegistered: true`, but `pkexec` requests hung with no dialog (they went to a stale agent). The first registration also fails if another agent (MATE's, from xdg autostart) holds the session, and reloads don't retry.
- **`FloatingWindow` cannot be resized by changing `implicitHeight`** (or the deprecated `height`) after it is shown (verified 2026-11-27). Clamping `minimumSize`/`maximumSize` to the target makes Qt resize it (niri follows). Releasing: max must go back to `Qt.size(16777215, 16777215)` (QWINDOWSIZE_MAX; `0×0` is *not* "unset"), and the release only reaches niri on the next surface commit, so something must redraw or the user cannot drag the window larger. `niri msg action set-window-height --id N` simulates a user resize.
- A hidden `PanelWindow` has width/height 0, so anything sized from the window is rebuilt on every open (0 → 500 → real size; 2026-11-10). Sizing from `screen.width`/`height` avoids it.
- Forcing a `PopupWindow` visible in `Component.onCompleted` places it wrongly (sized before layout; logs "popup is not an xdg_popup"). Opening it after a short `Timer` or by a real click is fine.
- Per-screen `Variants` delegates get `modelData` null briefly during output rotation or unplug.
- Platform menus (`QsMenuAnchor`) need QApplication mode: `//@ pragma UseQApplication` as the first line of `shell.qml` and a restart (hot reload is not enough). Without it `open()` only logs an ERROR.
- Theme icons that don't exist render as a magenta/black checkerboard, not as an empty image (e.g. fcitx5's tray menu `view-refresh`/`application-exit`). `Quickshell.hasThemeIcon(name)` tells beforehand.
- No `.qm` translation files are loaded, so `qsTr` is a no-op.
- Not available in 0.3.2: an AccountsService service, a BlueZ pairing agent, PipeWire route switching, a generic D-Bus client.
- `Process.signal(int)` exists; rtfs has never used it, behavior not verified.

## Running instances, reload and crashes

- **Adding a new QML type file is not picked up by hot reload**: other files fail with "X is not a type" even after `touch shell.qml` (2026-11-17); sometimes it works after one more reload that happens *after* the file exists (2026-11-06). A restart always fixes it.
- A singleton in the config dir that fails to compile makes the *whole* config fail to load, even if `shell.qml` never references it.
- Hot reload does not always fire after an edit: `touch` alone did not trigger one (2026-11-06); a `sed -i` and an editor save did not but a following `touch` did (2026-11-07); a file rewritten by a script did not (2026-11-18). Replace-by-rename (inode change) is fine.
- **`qs kill` does not reliably stop the shell for good** (2026-11-18): the long-lived `/usr/bin/quickshell` process restarts the instance under a new id, so a `qs -n` started right after can become a second instance. The opposite also happened (2026-11-19): after `qs kill; niri msg action spawn -- qs -n` nothing was running. A reload can leave a child `Process` from the old config running (seen with `monitor-sensor`).
- QuickShell's crash handler restarts a crashed instance (SIGSEGV tested 2026-11-07); a clean `qs kill` is not restarted. Each crash opens a crash-report window (app id `org.quickshell`, separate process); reports are in `~/.cache/quickshell/crashes/<run id>/`. `qs kill` on a crash-restarted instance crashed again.
- `qs kill` right after a save, while a hot reload was in progress, crashed qs during shutdown (2026-11-06; exit-time only).
- `SettingsWindow.qml[181]: Unable to assign QQuickWindowAttached to QQuickItem` (one per settings page) appears only when a hot reload happens while the settings window is open (measured 2026-11-08).
- `qs log` of the running instance hides `console.log` (debug level; 2026-11-17); `console.warn` shows.
- Qt logging categories are filtered at startup: `qs log -r 'cat.debug=true'` only shows what the instance recorded, and a category disabled at startup is never recorded (e.g. `qt.qpa.wayland.textinput`).
- `QS_CONFIG_PATH=/nonexistent` does not isolate `qs ipc` clients from the running instance.
- `qs list` text output shows each instance's display; its JSON output does not.
