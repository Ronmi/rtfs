# Research: system components

Facts about the rest of the system (boot, Wayland protocols, audio, hardware, GnuPG, Python) found while building rtfs on the author's Framework Laptop 12 with Debian trixie. Dated; re-check when the component changes.

## Boot: gdm, plymouth and power-profiles-daemon

Found 2026-11-07 (the bar appeared ~20 s after the wallpaper):

1. gdm 48 hard-codes a 20 s timer before `plymouth quit` in the login path used on this machine (`daemon/gdm-manager.c` `on_user_session_started`), independent of session registration. Calling `RegisterSession` early from niri was tried and did not help.
2. `multi-user.target` waits for `plymouth-quit-wait`, and `power-profiles-daemon.service` has `After=multi-user.target`, so ppd starts ~20 s after login.
3. Combined with QuickShell's synchronous `PowerProfiles` introspection ([quickshell.md](quickshell.md#services-and-types)), the whole shell waited for ppd.

`gdbus wait --system org.freedesktop.UPower.PowerProfiles` waits for the name without activating it and without a timeout. Debugging a similar delay: `qs log --log-times` shows the gap; `systemctl show -p ActiveEnterTimestamp <unit>` shows when a service came up.

## logind and PAM

- logind `InhibitDelayMaxUSec` is 5 s here. Power key = hibernate, lid = suspend; both go through `PrepareForSleep`.
- PAM service `login` always exists (a locker's own service, e.g. `/etc/pam.d/swaylock`, disappears with the locker) and has `pam_faildelay` 3 s, so a wrong password is reported after ~3 s.
- niri supports ext-idle-notify (QuickShell `IdleMonitor` reported idle in a windowless test, 2026-11-07).

## Virtual keyboard (smithay)

- `zwp_virtual_keyboard_v1.modifiers` sets *absolute* modifier masks shared with the seat's real keyboard state (smithay 65aa86f, `src/wayland/virtual_keyboard/mod.rs`). wvkbd uses it for its sticky Ctrl, which is why its Ctrl state desynced on niri (UI shows Ctrl off but Space still switches fcitx5 IMs, or the toggle does nothing).
- Real key press/release of modifier keycodes (Ctrl = 29) makes niri compute modifier state like hardware.
- Keymap format 0 (`no_keymap`, fd `/dev/null`, size 0) means the seat keymap; keycodes are evdev codes.
- smithay releases held keys when the virtual keyboard is destroyed (helper exit).
- smithay sends every key to the input method while it holds the keyboard grab; fcitx5 grabs only between activate and deactivate.
- Keys written all at once right after the client connects dropped near the start; with modifier events only 5 ms apart, shifted symbols typed into a text-input-v3 field through fcitx5 came out wrong (modifier state and keys reach the app out of step). Measurements and the delays chosen: [components/osk.md](../components/osk.md#rtfs-type).

## Audio (FW12 combo jack, PipeWire, WirePlumber)

Measured 2026-11-20 with 3-pole headphones:

- The FW12 has only `Headphone Jack` detection; `Headset Mic Phantom Jack` is phantom, and the PipeWire route `analog-input-headset-mic` turns available together with the headphone jack.
- ALSA sends one `Headphone Jack` event per plug/unplug, then a burst of volume/switch events. `pw-dump --monitor` is far chattier.
- On plug, WirePlumber switches the same sink from route `analog-output-speaker` to `analog-output-headphones` with that route's own remembered volume/mute; unplug restores the speaker route.
- Input stays `analog-input-internal-mic` (higher priority than the headset mic) although `analog-input-headset-mic` turns available. WirePlumber does not remember a manual headset-mic choice across replugs.
- `pw-cli set-param <device> Route` switches the route.
- Not tested: a real 4-pole headset (does the headset mic actually capture after switching).
- `wpctl` changes volume without unmuting.
- Recording with `pw-record` from a Bluetooth headset's mic switches it to the headset profile for a few seconds.

## Hardware (Framework Laptop 12)

- The hardware mic switch is readable through the EC host command `0x3E14` on `/dev/cros_ec`; access needs a uaccess udev rule (yafi ships one).
- The camera switch is not readable: the EC does not report it, and the webcam's UVC `Privacy` control only sends events while streaming (2026-11-19).
- Camera in use = some process has `/dev/video*` open; a full `/proc` scan for that costs ~20 ms.
- `monitor-sensor` (iio-sensor-proxy) block-buffers its output into a pipe; `stdbuf -oL` fixes it.
- Backlight: the first device in `/sys/class/backlight`; `brightnessctl -d <dev>` reads and sets it.

## Desktop portal, GnuPG, polkit

- xdg-desktop-portal closes a file chooser itself when the requesting client disconnects (SIGKILL, process destroyed, qs reload; 2026-11-06). The GNOME portal backend draws the chooser.
- `pinentry-curses` 1.3.1 error codes (probed 2026-11-07): timeout 83886142, cancel 83886179, not confirmed 83886194, unknown command 536871187.
- gpg-agent is per user and shared by every session (also GNOME). The systemd-started agent passes `--display :0`, and `WAYLAND_DISPLAY` reaches pinentry. Killing the gpg client tears down pinentry and its children.
- MATE's polkit agent is started by xdg autostart and holds the session's agent registration if it starts first.

## Python helpers

- `select()` on `sys.stdin` misses lines that `sys.stdin`'s buffer already read; `os.read` on the fd avoids it.
- `/proc/*/cmdline` is readable by any same-uid process, so command-line arguments are not secret.
