// 螢幕鍵盤的視窗：狀態列所在螢幕底部（可切到頂部）的完整筆電版面（狀態與送鍵在 Osk.qml）。
// 不拿鍵盤焦點，點按鍵時打字的目標仍是原本的視窗；保留區讓視窗縮開，不會被蓋住。
// 鍵盤畫面在 OskKeyboard.qml。有 modal 對話框開著時隱藏，改由 DialogFrame 畫在遮罩上面。
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root

    screen: ShellState.barScreen
    visible: Osk.shown && Osk.modals === 0

    anchors {
        top: Osk.atTop
        bottom: !Osk.atTop
        left: true
        right: true
    }
    // 不透明：佔保留區，視窗縮開。半透明（在頂部時一律半透明）：避開 bar 但自己不佔保留區（exclusiveZone 0），
    // 浮在上面什麼都不推，透過鍵盤看得到下面的內容。
    exclusionMode: Osk.reserves ? ExclusionMode.Auto : ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "rtfs-osk"

    implicitHeight: keyboard.implicitHeight
    onHeightChanged: Osk.windowHeight = height
    Component.onCompleted: Osk.windowHeight = height
    color: "transparent"

    OskKeyboard {
        id: keyboard
        anchors.fill: parent
    }
}
