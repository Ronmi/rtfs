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

## Inserting text into other programs (researched 2026-11-29)

Options for sending dictated text (any Unicode, CJK included) into whichever program has focus. Unverified points are marked.

- **Clipboard + simulated paste** (current voice behavior): works wherever paste works. Costs: overwrites the clipboard, terminals need Ctrl+Shift+V, and the timing depends on focus returning. Restoring the old clipboard is racy because the target reads the selection asynchronously after the key. Existing Linux dictation tools fall back to this for non-ASCII (hyprwhspr: ydotool for ASCII on US layouts, clipboard otherwise; voxtype: dotool → ydotool → clipboard) ([itsfoss](https://itsfoss.com/voice-typing-tools-linux/), [voxtype](https://github.com/crmne/voxtype)).
- **uinput (ydotool, dotool)**: kernel-level keys, interpreted through the seat layout, so only characters the layout can type. Not a route to CJK.
- **Virtual keyboard with an uploaded keymap (wtype style)**: the client uploads an xkb keymap that maps spare keycodes to the needed keysyms, then sends those keycodes. Smithay (`src/wayland/virtual_keyboard/mod.rs`, master, read 2026-11-29) compiles and stores the keymap per device with no size or keycode limit and leaves routing to the compositor. Its documented pattern sends virtual-keyboard keys through the normal keyboard path, so through an input method's keyboard grab, unless the grabbing client is the virtual keyboard itself. So with fcitx5 active, the IM sees these keysyms first (see the tests below). No report of wtype + fcitx5 + CJK was found. KWin and COSMIC don't implement the protocol; that doesn't matter on niri. Related: Omarchy deactivates fcitx5 with `fcitx5-remote -c` (and `-o` afterwards) around its lock screen ([qt.md](qt.md)).
  - Tested 2026-11-29 (niri 26.04, fcitx5 5.1.12, target kitty): a client uploads an xkb_v1 keymap with `U<hex>` keysyms on evdev codes 2…, then sends press/release 20 ms apart. With fcitx5 deactivated (keyboard-us), `1測試ab ` arrived exactly. With fcitx5 active (tboshiamy), `2測試ab ` arrived as `2測試鎮`: the CJK keysyms and the digit passed through fcitx5 with the right keysyms (so the uploaded keymap survives the IM grab), but `a`, `b` and space were composed like typed keys. To insert ASCII letters, the IM has to be deactivated first. Mid-composition (user typed tboshiamy roots, then `fcitx5-remote -c`, the same keymap typing, `fcitx5-remote -o`): the pending roots were committed as their raw letters, in order, before the inserted text (`aosidhasoidh3測試ab`). Nothing was lost, and fcitx5 was active again afterwards.
  - Other programs (2026-11-29, same method, fcitx5 active, read back through the program's own output or select-all + copy): GTK4 (zenity 4.1.90 entry), Qt (QuickShell window), Firefox 161 (textarea) and Chrome 158 flatpak (Wayland, textarea) all received mixed CJK/ASCII/punctuation, newlines and 300 distinct CJK characters exactly, **once the keycodes were limited to the main typing block** (evdev 2–13, 16–27, 30–41, 43–53).
  - **Chrome interprets some evdev positions as their physical key, whatever keysym the uploaded keymap gives them**: a character on evdev 29 (left Ctrl) produced nothing, one on 14 (Backspace) deleted the previous character, and one landed on F1 and opened Chrome's help page. GTK, Qt, Firefox and kitty followed the keysym on every position tried.
  - **Chrome drops keysyms beyond U+FFFF** (emoji such as 😀 never arrived; é, ü, ñ did). Firefox, GTK, Qt and kitty typed the emoji.
- **Input method commit (input-method-v2 / text-input-v3)**: the clean path, and the one phone keyboards use: text lands in the focused text field, and works exactly where IME typing already works. Only one input method per seat, though, and fcitx5 holds it. fcitx5's session DBus (`org.fcitx.Fcitx5`, probed 2026-11-29 on 5.1.12) has `/controller` (IM switching, config) and `/virtualkeyboard` (show/hide only). Neither can commit text. fcitx5-lua has `commitString(str)` but no timer, IPC, DBus or file watch; it runs only from fcitx event callbacks ([fcitx5-lua docs](https://fcitx.github.io/fcitx5-lua/modules/fcitx.html), dated 2021). A commit-from-outside bridge would need a C++ fcitx5 addon that exposes DBus, which is IM-specific.
- **AT-SPI `EditableText.InsertText`**: IM-independent, and GTK4 implements it for GtkText/GtkTextView ([GTK commit 2020-10](https://lists.gnome.org/archives/commits-list/2020-October/msg04081.html); an early version replaced the whole buffer, so check the current behavior). On this machine (2026-11-29) the a11y bus runs, but `org.a11y.Status IsEnabled` is false and only xdg-desktop-portal-gtk was registered. Qt and Chromium build their trees only when accessibility is enabled, which costs performance. kitty has no AT-SPI support (none found). `gir1.2-atspi-2.0` is not installed. The caller must also find the focused accessible itself. niri exposes `org.freedesktop.a11y.Manager` (keyboard monitoring for screen readers), not text insertion.

## Desktop portal, GnuPG, polkit

- xdg-desktop-portal closes a file chooser itself when the requesting client disconnects (SIGKILL, process destroyed, qs reload; 2026-11-06). The GNOME portal backend draws the chooser.
- `pinentry-curses` 1.3.1 error codes (probed 2026-11-07): timeout 83886142, cancel 83886179, not confirmed 83886194, unknown command 536871187.
- gpg-agent is per user and shared by every session (also GNOME). The systemd-started agent passes `--display :0`, and `WAYLAND_DISPLAY` reaches pinentry. Killing the gpg client tears down pinentry and its children.
- MATE's polkit agent is started by xdg autostart and holds the session's agent registration if it starts first.
- GUI programs that re-run themselves as root through pkexec (gdebi-gtk: its policy has `org.freedesktop.policykit.exec.allow_gui`) keep only `DISPLAY`/`XAUTHORITY`, not `WAYLAND_DISPLAY`, so they must use X11. Under niri, xwayland-satellite (v0.8.3) has no `XAUTHORITY` cookie and its access list holds only `SI:localuser:<user>`, so root is refused ("Authorization required, but no authorization protocol specified", then GTK "Can't create a GtkStyleContext without a display connection") after the polkit dialog succeeds. `xhost +si:localuser:root` fixes it (verified with gdebi-gtk, 2026-12-08); the author's niri config runs it at startup. GNOME doesn't hit this because it sets `XAUTHORITY` to a cookie file.

## Python helpers

- `select()` on `sys.stdin` misses lines that `sys.stdin`'s buffer already read; `os.read` on the fd avoids it.
- `/proc/*/cmdline` is readable by any same-uid process, so command-line arguments are not secret.
