# Research: Qt 6.8 and QML

Facts about Qt and the QML language hit while building rtfs (Qt 6.8.2 on Debian trixie, through QuickShell 0.3.2), from live tests or Qt source. QuickShell-specific facts are in [quickshell.md](quickshell.md). Re-check the marked items after a Qt upgrade.

## QML language and engine

- Property names matching `on[A-Z]...` are parsed as signal handlers ("Cannot assign a value to a signal"). Generated `Colors.qml` hit this with `onAccent`.
- `color` (and `Component.onCompleted`) need `import QtQuick`; `import Quickshell` alone gives "color is not a type" / "Non-existent attached object".
- Qt 6.8's JS engine rejects `??=` ("Unexpected token `='"); `??` and `?.` work.
- A JS `const`/`let` in a binding or function with the same name as an element `id` in the file shadows the id for the whole block, so earlier uses of the id hit the temporal dead zone: `ReferenceError:  is not defined` (empty name) at the binding's line (2026-11-20).
- A `Repeater` whose model is a JS array recreates *all* delegates whenever the array is reassigned, so `Behavior` animations never run (new delegates start in their final state). With `model: arr.length` and `arr[index]` in the delegate, delegates persist until the count changes.
- Objects passed through `Loader.setSource(url, {prop: obj})` (and `createObject`) arrive with nested arrays as Qt sequence types: `Array.isArray` is false, `String(row)` gives "a,b,c". `JSON.parse(JSON.stringify(x))` normalizes them.
- `visible` is the *effective* visibility: a child's `visible` reads false while its parent is hidden, so `parent.visible: childA.visible || childB.visible` stays hidden forever (2026-11-07).
- Conditional anchors (`anchors.top: c ? parent.top : undefined` / `anchors.bottom: c ? undefined : parent.bottom`) do not reliably release the old anchor first: the item got stretched to full height or stuck (2026-11-08). Binding `y` (or `AnchorChanges` in states) works. `PanelWindow.anchors` (layer-shell edges) is a different thing and switches fine.
- A RowLayout's max height follows its children, so `Layout.fillHeight` on it does nothing unless it also has `Layout.maximumHeight: Number.POSITIVE_INFINITY`.
- `Image.autoTransform` is off by default: JPEG EXIF orientation is ignored unless it is turned on.

## Input, focus and text

- A mouse click on a `MouseArea` button does not take focus from a `TextInput`, so `editingFinished` never fires when the user types and then clicks a button (2026-11-07).
- `TextInput` accepts pasted line breaks in single-line mode but cannot display them, so a value can hold invisible characters (2026-11-27).
- `Text.fontInfo.family` reports the default font, not the resolved one, when the Text has no text. `Qt.fontFamilies()` lists localized names (「芫荽」, 「文泉驛微米黑」), so an English family name only matches through such a probe.
- Wayland lets only the focused surface set the clipboard: set `Quickshell.clipboardText` before closing the window that has focus.
- **text-input-v3** (qtwayland `qwaylandtextinputv3.cpp`, Qt 6.8.2; re-check after a Qt upgrade): `zwp_text_input_v3_enter` enables text input unconditionally (also for a `readOnly` item that does not accept IM, so read-only does not keep fcitx5 away; it only drops fcitx5's commits), and `set_content_type` is sent only when the hint differs from the last one sent, while the protocol resets it on every enable. So the second time a password field gets focus, fcitx5 sees a normal field and composes (seen on the lock screen in Chinese mode, 2026-11-25). Flipping `inputMethodHints` and calling `Qt.inputMethod.update(Qt.ImQueryAll)` twice re-sends it (ImHints alone is dropped by an early return in `updateState`). `AllowInputMethodForPassword=False` in fcitx5 only works when the hint arrives.
- Reportedly Qt 6.11+ no longer puts `ImhHiddenText` in a password `TextInput`'s effective hints (even when set explicitly), so fcitx5 would not see a password field at all. Debian trixie stays on 6.8.2. Omarchy's workaround for the same symptom was `fcitx5-remote -c` while locked and `-o` after unlock.
- `TextInput { readOnly: true }` (Qt 6.8.2 source): no cursor is drawn and a press does not give it focus, but `insert()`/`remove()` still edit the text.
- **A Qt password `TextInput` reports the real text as `ImSurroundingText`**, so it is sent to the input method, and `QT_LOGGING_RULES=qt.qpa.wayland.textinput.debug=true` writes it into the log. Long-standing Qt behavior, not QuickShell's: same in Qt 6.8.2–dev `TextInput` (`Password` and `NoEcho`; only `PasswordEchoOnEdit` while not editing returns the masked text) and in Qt Widgets `QLineEdit` (`surroundingText()` = real text). GTK's `GtkText` sends the masked display text instead. No Qt bug report found (2026-11-25); kscreenlocker does not disable IMs either; Omarchy (QuickShell + fcitx5) only noticed the visible preedit symptom.
