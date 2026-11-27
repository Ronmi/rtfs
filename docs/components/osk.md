# On-screen keyboard and rtfs-type

Replaced wvkbd *(author: niri `Mod+Shift+O` → `qs ipc call osk toggle`; wvkbd removed from the author's niri package)*. Decisions and reasons: `INTENT.md` (螢幕鍵盤).

Needs a niri with working virtual-keyboard support: built on niri 26.04+git20261107.9955d92 *(author's own deb from `~/raoh/my-niri`, with niri PR #4548 and a smithay dmabuf v5 patch; background and the pre-#4548 failure are in the niri project's `memories/osk.md`)*.

## Parts

- `shell/Osk.qml` (`Osk` singleton, IPC target `osk`: toggle/open/close; no `show`, see [research/quickshell.md](../research/quickshell.md)): state (`shown`, modifiers `mods`, `translucent`, `atTop`, `modals`) and key sending.
- `shell/OskWindow.qml`: the keyboard window on `ShellState.barScreen`, no keyboard focus, exclusive zone at the bottom.
- `shell/OskKeyboard.qml`: the reusable key grid, full laptop layout. Also drawn by `DialogFrame`, the launcher and `LockContent` (below).
- `shell/OskBlock.qml`: the bar button (click toggles, hover label).
- `scripts/rtfs-vkbd`: pure-stdlib Wayland client sending `zwp_virtual_keyboard_v1` keys; stdin `press|release <evdev code>`; runs only while the OSK is shown.

## Key sending rules

- **rtfs-vkbd never sends the `modifiers` request.** Modifiers are real key press/release of their evdev codes (Ctrl = 29), so niri computes modifier state like hardware. `modifiers` sets absolute masks shared with the real keyboard; that is what desynced wvkbd's Ctrl ([research/system.md](../research/system.md#virtual-keyboard-smithay)). Keep this rule if the helper changes.
- Keymap: format 0 with `/dev/null` (= the seat keymap); keycodes are evdev codes. smithay releases held keys when the helper exits.
- Modifiers: tap = latched, double tap (400 ms) = locked (official-gradient LED), hold while typing = real hold.
- **Fn layer**: Fn at the left edge of the Caps row (Fn 1 + Caps 0.75 units). Fn reuses the modifier states in `Osk.mods` under evdev KEY_FN 464 but is never sent (`Osk.sendMod` skips it). Keys with `f`/`fl` send the alternate code (arrows → Home/PgUp/PgDn/End, Del → Insert); the code is fixed at press so the release matches. Fn legends print on top like shifted characters and become the main label while Fn is on.
- Translucency and top/bottom flip keys sit right of the right Shift; Del stays 2 units wide.

## Placement and kitty

- Windows shrink via the OSK's exclusive zone, including maximize-to-edges. kitty's quick-access-terminal cannot (top-anchored with fixed `lines`; layer-shell never resizes it), so instead there are:
  - translucency (`Osk.translucent`, setting `osk.opacity`, default 80 %);
  - a top/bottom flip (`Osk.atTop`). Top mode uses `ExclusionMode.Normal` + `exclusiveZone: 0` (below the bar, pushes nothing; a reserved zone at the top pushed kitty's panel off-screen), setting `osk.topReserve` (default off). Switching to top turns translucency on (`osk.topTranslucent`, default on).

## Modals, launcher and lock screen

- A modal's mask (Overlay, mapped later) would cover the OSK window. So `OskWindow` hides while `Osk.modals > 0` (kept by `DialogFrame` and the launcher), and `DialogFrame` draws its own `OskKeyboard` above the mask with `viewControls: false`: fixed at the bottom, always opaque, no translucency/flip keys (right Shift widened); the card moves above the keyboard.
- `DialogOskButton`: the toggle button in modals and launcher windows, bottom-right. Setting `osk.modalButton`: always / tablet (default) / never, on every screen.
- Launcher: same pattern ([launcher.md](launcher.md)).
- Lock screen: session lock hides all layer surfaces, so `LockContent` has its own keyboard in `direct` mode ([lock-screen.md](lock-screen.md#lockcontent-per-screen)).
- Conditional anchors broke the top/bottom switch inside `DialogFrame`; bind `y` instead ([research/qt.md](../research/qt.md)).

## rtfs-type

`scripts/rtfs-type`: macro-style CLI for niri binds. Types US-layout ASCII text or `--key` combos into the focused window by piping to rtfs-vkbd. No backslash-escape parsing.

- Default 300 ms delay before typing, so the hotkey's own modifiers are released first (verified enough by the user).
- It spawns rtfs-vkbd first and waits ≥ 50 ms (overlapping the 300 ms delay): writing all events right after spawning dropped keys near the start.
- 5 ms between events, but 30 ms after modifier press/release: with 5 ms, shifted symbols typed into a text-input-v3 field through fcitx5 came out wrong (20 ms already passed 5/5). Keep both delays if the helper changes.
