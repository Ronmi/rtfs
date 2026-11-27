# OSD

- `shell/Osd.qml` (`Osd` singleton): the one on-screen display: icon/glyph, text, value bar, 9 positions, click-through. Shell features call `Osd.show(spec)` directly; rtfs-ui's `osd` container goes through `Dialogs` ([dialogs.md](dialogs.md)). Style in `Theme.osd`: horizontal official gradient, from-end 0.7 / to-end 0.8 opacity, dark ink. Position and per-kind toggles are settings (`notifications.osd`).
- `shell/SystemOsd.qml`: shows an OSD on volume / mute / mic-mute / brightness *value* changes, not key presses, so any source of the change shows it (keys, `wpctl`, the menu sliders, a route switch on plug/unplug). Ignores the first second after the default device changes. A muted volume still shows the bar (`wpctl` changes volume without unmuting).
- `shell/Backlight.qml` (`Backlight` singleton): first device in `/sys/class/backlight`, read with `FileView` (inotify); `adjusted` signal.
