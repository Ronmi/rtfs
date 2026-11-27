# Wallpaper

Replaced swaybg and the niri project's wallpaper daemon (the niri project's `scripts/wallpaper` is now a `qs ipc` client).

- `shell/Wallpaper.qml` (`Wallpaper` singleton, IPC target `wallpaper`: next/pause/resume/status): rotation over `appearance.wallpaper.dirs`. `images` maps connector → current image (the lock screen uses it too). Runtime pause is not persisted across logout; the `rotate` setting is the persistent switch. State that must survive hot reload is kept as JSON strings in `PersistentProperties` ([research/quickshell.md](../research/quickshell.md)).
- `shell/WallpaperWindow.qml`: one per screen (a `Variants` in `shell.qml`), Background layer, namespace `wallpaper`, transitions fade/slide/wipe.
- **Orientation-aware**: `scripts/rtfs-wallpaper-scan` reads image sizes from file headers (JPEG EXIF orientation applied, so `Image.autoTransform` must stay on). Aspect > 1.25 = landscape, < 0.8 = portrait, in between = both. Each screen orientation has its own pool and shuffle queue, falling back to all images when an orientation has none. A screen whose image no longer fits (after rotation) gets a new one at once. `perOutput: same` shares one image per orientation.
- `fill`: `crop`, `fit`, `stretch`, plus `blur` (fit + a blurred cropped copy behind, via `LockBlur.qml` in a `Loader`) and the default `auto` (crop when orientations match, blur otherwise). The lock screen maps both `blur` and `auto` to crop.
- Not visually checked by the user: fade and slide transitions.
