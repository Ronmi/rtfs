# On-screen keyboard and rtfs-type

Replaced wvkbd *(author: niri `Mod+Shift+O` → `qs ipc call osk toggle`; wvkbd removed from the author's niri package)*. Decisions and reasons: `INTENT.md` (螢幕鍵盤).

Needs a niri with working virtual-keyboard support: built on niri 26.04+git20261107.9955d92 *(author's own deb from `~/raoh/my-niri`, with niri PR #4548 and a smithay dmabuf v5 patch; background and the pre-#4548 failure are in the niri project's `memories/osk.md`)*.

## Parts

- `shell/Osk.qml` (`Osk` singleton, IPC target `osk`: toggle/open/close; no `show`, see [research/quickshell.md](../research/quickshell.md)): state (`shown`, modifiers `mods`, `translucent`, `atTop`, `modals`) and key sending.
- `shell/OskWindow.qml`: the keyboard window on `ShellState.barScreen`, no keyboard focus, exclusive zone at the bottom.
- `shell/OskKeyboard.qml`: the reusable key grid, full laptop layout. Also drawn by `DialogFrame`, the launcher and `LockContent` (below).
- `shell/OskBlock.qml`: the bar button (click toggles, hover label).
- `scripts/rtfs-vkbd`: pure-stdlib Wayland client sending `zwp_virtual_keyboard_v1` keys; stdin `press|release <evdev code>`; runs only while the OSK is shown. The OSK uses the seat keymap (`no_keymap`); `--keymap-fd N` (rtfs-type text only) uploads an xkb keymap instead. On stdin EOF it does a `wl_display.sync` round-trip before exiting.

## Key sending rules

- **rtfs-vkbd never sends the `modifiers` request.** Modifiers are real key press/release of their evdev codes (Ctrl = 29), so niri computes modifier state like hardware. `modifiers` sets absolute masks shared with the real keyboard; that is what desynced wvkbd's Ctrl ([research/system.md](../research/system.md#virtual-keyboard-smithay)). Keep this rule if the helper changes.
- Keymap: format 0 with `/dev/null` (= the seat keymap); keycodes are evdev codes. smithay releases held keys when the helper exits.
- Modifiers: tap = latched, double tap (400 ms) = locked (official-gradient LED), hold while typing = real hold.
- **Fn layer**: Fn at the left edge of the Caps row (Fn 1 + Caps 0.75 units). Fn reuses the modifier states in `Osk.mods` under evdev KEY_FN 464 but is never sent (`Osk.sendMod` skips it). Keys with `f`/`fl` send the alternate code (arrows → Home/PgUp/PgDn/End, Del → Insert); the code is fixed at press so the release matches. Fn legends print on top like shifted characters and become the main label while Fn is on.
- Translucency and top/bottom flip keys sit right of the right Shift; Del stays 2 units wide.

## Placement

- **Opaque = pushes, translucent = floats.** Opaque, the window uses `ExclusionMode.Auto` and windows shrink via its exclusive zone (including maximize-to-edges). Translucent, it uses `ExclusionMode.Normal` + `exclusiveZone: 0`: it stays clear of the bar but pushes nothing, and what is under it shows through (setting `osk.opacity`, default 80 %).
- `Osk.translucent` is the ◐ key's state at the bottom; `Osk.atTop` (flip key) forces translucency: `Osk.translucentShown = atTop || translucent`, and the ◐ key is dimmed and ignored at the top. Flipping back restores the bottom state.
- `Osk.reserves` (= not translucent) and `Osk.reservedHeight` (the window height while shown, not replaced by a modal's keyboard and pushing; else 0): the drop-down terminal sizes itself from it ([terminal.md](terminal.md)).

## Modals, launcher and lock screen

- A modal's mask (Overlay, mapped later) would cover the OSK window. So `OskWindow` hides while `Osk.modals > 0` (kept by `DialogFrame` and the launcher), and `DialogFrame` draws its own `OskKeyboard` above the mask with `viewControls: false`: fixed at the bottom, always opaque, no translucency/flip keys (right Shift widened); the card moves above the keyboard.
- `DialogOskButton`: the toggle button in modals and launcher windows, bottom-right. Setting `osk.modalButton`: always / tablet (default) / never, on every screen.
- Launcher: same pattern ([launcher.md](launcher.md)).
- Lock screen: session lock hides all layer surfaces, so `LockContent` has its own keyboard in `direct` mode ([lock-screen.md](lock-screen.md#lockcontent-per-screen)).
- Conditional anchors broke the top/bottom switch inside `DialogFrame`; bind `y` instead ([research/qt.md](../research/qt.md)).

## rtfs-type

`scripts/rtfs-type`: macro-style CLI for niri binds (and the planned voice output). Types text or `--key` combos into the focused window by piping to rtfs-vkbd. No backslash-escape parsing.

- **Text** (any Unicode except control characters other than newline and Tab; independent of the layout): each text argument gets its own rtfs-vkbd started with `--keymap-fd`. That keymap maps one evdev code from the main typing block (47 codes: 2–13, 16–27, 30–41, 43–53; Chrome treats other positions such as Ctrl, Backspace and F1 as those keys) to each distinct character as a `U<hex>` keysym (`Return`/`Tab`/`space` for those); text with more distinct characters is split into batches, one keymap and one rtfs-vkbd each. 20 ms between events (the tested value).
- **Input method**: around each text argument, an active fcitx5 (`fcitx5-remote` prints 2) is deactivated with `-c` and reactivated with `-o` 50 ms after rtfs-vkbd exits (rtfs-vkbd round-trips before exiting). Otherwise fcitx5 composes the ASCII letters; CJK keysyms pass through it unchanged. Roots typed mid-composition are committed as raw letters first. `im_pause`/`im_resume` are the only IM-specific code, and they do nothing without fcitx5. Facts: [research/system.md](../research/system.md#inserting-text-into-other-programs-researched-2026-11-29).
- **`--key`** stays on the seat keymap (`no_keymap`, US-layout evdev codes), so shortcuts are matched exactly as before; the IM is not paused for it. Consecutive `--key` combos share one rtfs-vkbd.
- Default 300 ms delay before typing, so the hotkey's own modifiers are released first (verified enough by the user).
- Each rtfs-vkbd gets ≥ 50 ms after spawning before the first event (the first one's wait overlaps the delay): writing all events right after spawning dropped keys near the start.
- `--key`: 5 ms between events, but 30 ms after modifier press/release: with 5 ms, shifted symbols typed into a text-input-v3 field through fcitx5 came out wrong (20 ms already passed 5/5). Keep both delays if the helper changes.
- Verified 2026-11-29 in kitty (with fcitx5 active, tboshiamy): mixed CJK, ASCII, full-width punctuation and emoji in 4 batches (limit lowered to 3 for the test), then `--key left` and `shift+9`, came out exactly; fcitx5 was active again afterwards. Also verified in a normal kitty window running `cat > file` (fcitx5 active): mixed text, Tab, newline and 300 distinct CJK characters (2 batches) matched the file byte for byte, and `--key ctrl+d` ended `cat`. Verified the same day in GTK4 (zenity), Qt (rtfs-ui window), Firefox and Chrome (flatpak, Wayland) with mixed text, newlines and 300 distinct CJK characters ([research](../research/system.md#inserting-text-into-other-programs-researched-2026-11-29)). Known limitation: Chrome drops characters beyond U+FFFF (emoji).
