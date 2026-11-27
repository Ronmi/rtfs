# Wireless

`shell/Wireless.qml` + `shell/WirelessBlock.qml` + `shell/WirelessPopup.qml`, jeongyeon block.

- Block: Wi-Fi signal icon + SSID at a fixed width (elided) · Bluetooth icon + connected-device count. Left click only.
- `Wireless` singleton: Wi-Fi via `Quickshell.Networking`, Bluetooth via `Quickshell.Bluetooth`, airplane mode via `rfkill` (`rfkill event` triggers `rfkill -J`; airplane = every rfkill device blocked, like GNOME; toggling runs `rfkill block/unblock all`).
- Panel (system-menu style, shared `Menu*` parts): Wi-Fi / Bluetooth / airplane tiles; Wi-Fi list, scanning only while open (known or open network → connect; WPA/WPA2/WPA3 personal → inline password field; others → `nm-connection-editor`); paired Bluetooth devices (connect/disconnect); links to `nm-connection-editor` and `blueman-manager`. Pairing needs a BlueZ agent, which QuickShell 0.3.2 lacks, so it goes through blueman.
- Not verified by real use: the password field with a new network, airplane mode.
- Cutover *(author)*: nm-applet and blueman-applet no longer start under niri (`~/.config/autostart` overrides; GNOME unchanged). blueman stays installed for pairing.
