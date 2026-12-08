# Lock screen and auto lock

**Security-critical.** Read this before touching `LockScreen.qml`, `LockContent.qml` or `AutoLock.qml`; test only as described in [development.md](../development.md#testing-the-lock-screen-safely). Re-check the QuickShell and niri facts it relies on when upgrading either ([research/quickshell.md](../research/quickshell.md), [research/niri.md](../research/niri.md#session-lock)).

Replaced swaylock. Entry points: niri bind → `qs ipc call lock lock || swaylock` *(author: Super+Alt+L; the `||` works because `qs ipc call` exits 255 without an instance)*; system menu 「鎖定」 → `LockScreen.lock()`.

## LockScreen

- `shell/LockScreen.qml` (`LockScreen` singleton, IPC target `lock`: lock/preview/status). **No unlock IPC**: password only.
- `WlSessionLock` + `PamContext` with config `login`. `locked` is bound to a `PersistentProperties` bool, so the lock survives hot reload.
- **Unlock cleanup happens in our own code paths** (`authenticated()` → `finishUnlock()`), never in `onLockedChanged`: QuickShell 0.3.2 does not emit it on unlock. A failed lock is detected by a 1 s `lockCheck` timer (`persist.locked && !session.locked`).
- **Crash relock**: a flag file `$XDG_RUNTIME_DIR/rtfs-locked` exists while locked. If qs crashes, QuickShell's crash handler restarts it, `LockScreen` sees the flag and locks again within ~2 s (verified with SIGSEGV). niri keeps the session locked meanwhile and accepts the new lock. A clean `qs kill` is not restarted.
- Logs `LockScreen: authenticated, unlocking` so unlocks can be audited.
- `lock preview` toggles a full-screen Overlay `PanelWindow` (namespace `rtfs-lock-preview`, Exclusive keyboard) with the same content and real PAM, for screenshots and safe PAM testing. Notification banners appear above the preview, not above the real lock.
- Wrong password: 「密碼錯誤」 after ~3 s (`pam_faildelay` of `login`).

## LockContent (per screen)

- Background = that screen's current wallpaper (`Wallpaper.images`; the old image stays until the new one is loaded, so the base color never flashes), dimmed, or blurred with `lock.background: blur`. `LockBlur.qml` is loaded by a `Loader`, so a missing `QtQuick.Effects` (package `qml6-module-qtquick-effects`) only falls back to dim with a log warning.
- **Shared password buffer**: `LockScreen.typed` holds the text being typed, synced both ways with every screen's field; a new surface starts with it. Needed because niri gives the keyboard to the lock surface under the cursor, and an output that reconnects (the author's DP-1 after power-off) gets a new surface; before this the typed text vanished. Keys pressed while that output has no lock surface yet are still dropped by niri.
- **On-screen keyboard**: its own `OskKeyboard` with `direct: true`. Keys become `typed`/`command` signals that edit the password field in-process; they never go through rtfs-vkbd or leave qs. Local one-shot Shift and Caps (Shift xor Caps for letters); keys useless for a password (F-keys, Ctrl/Alt/Super, Tab, Del, arrows, Fn) are dimmed and inert; no input while PAM is busy. Key press highlight stays on (same exposure as a physical keyboard). Toggle state `LockScreen.oskShown`, copied from `Osk.shown` on lock/preview. US layout labels assumed.
- Password fields re-send the input-method hint on every focus (`DialogInput`), so fcitx5 does not compose on the lock screen ([research/qt.md](../research/qt.md#input-focus-and-text)). Re-test Chinese-mode typing on the lock screen after any Qt upgrade.

## AutoLock

`shell/AutoLock.qml`. Settings `lock.idleLock` / `lock.screenOff` / `lock.beforeSleep` (defaults 300 s / 30 s / on).

- Idle lock: `IdleMonitor` (respects idle inhibitors, e.g. the menu's keep-awake). Changing `timeout` while enabled has no effect in 0.3.2, so AutoLock disables the monitor and re-enables it via `Qt.callLater` on every timeout change.
- Screen off while locked and idle: niri `PowerOffMonitors`; sets `ShellState.screensOff`.
- Lock before sleep/hibernate: `scripts/rtfs-sleep-lock` holds a logind `delay` sleep inhibitor (JSON-lines protocol in its docstring) and answers `ready` once `LockScreen.secure` or the lock failed. logind waits at most 5 s.

## Status

- Not verified: hotplug while locked, the lock-failure path (another locker active), a caps-lock indicator (none).
- Crash dumps: QuickShell's own crash report holds no memory, but a system core dump of qs can contain a typed password ([research](../research/quickshell.md#running-instances-reload-and-crashes)); accepted, see `INTENT.md`.
