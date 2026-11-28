// 直接錄音時的提示條（只給沒有自己畫面的呼叫者，例如 rtfs-ui voice；sink.indicator 為 true 時出現）。
// 開在聚焦的螢幕、靠狀態列那一邊的中間；不拿鍵盤焦點，呼叫者的視窗一直保有焦點。
// 不放在 OSD 的位置：錯誤、「已複製」等訊息用 OSD，兩個會疊在一起。
// 內容：麥克風（錄音中閃）或轉圈（辨識中）、錄音時間、即時辨識結果、停止／取消按鈕。
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    readonly property bool wanted: Voice.direct && Voice.owner?.indicator === true
    readonly property bool recording: Voice.phase === "preparing" || Voice.phase === "recording"
    readonly property var theme: Theme.dialogDark

    // 出現的那一刻決定螢幕，錄音中不跟著焦點換。
    onWantedChanged: if (wanted)
        screen = Quickshell.screens.find(s => s.name === Niri.focusedOutput) ?? ShellState.barScreen

    visible: wanted
    anchors.top: !Theme.barAtBottom
    anchors.bottom: Theme.barAtBottom
    margins.top: 12
    margins.bottom: 12
    implicitWidth: card.width
    implicitHeight: card.height
    color: "transparent"
    // Normal：自己不佔空間，但會避開狀態列的保留區，所以貼在狀態列旁邊。
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "rtfs-voice-indicator"

    Rectangle {
        id: card
        width: row.implicitWidth + 28
        height: row.implicitHeight + 16
        radius: height / 2
        color: win.theme.bg

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 12

            Text {
                id: icon
                text: Voice.phase === "transcribing" ? "" : "" // spinner / microphone
                color: win.recording ? win.theme.danger : win.theme.fg
                font.family: "FontAwesome"
                font.pixelSize: Theme.fontPx(18)
                Layout.alignment: Qt.AlignVCenter

                SequentialAnimation on opacity {
                    running: win.visible && win.recording
                    loops: Animation.Infinite
                    onRunningChanged: if (!running)
                        icon.opacity = 1
                    NumberAnimation { to: 0.4; duration: 600; easing.type: Easing.InOutQuad }
                    NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutQuad }
                }
                RotationAnimation on rotation {
                    running: win.visible && Voice.phase === "transcribing"
                    loops: Animation.Infinite
                    from: 0
                    to: 360
                    duration: 1000
                    // 停下時會停在當下的角度（見 VoiceButton）；這裡的 icon 有 id，可以直接轉回來。
                    onRunningChanged: if (!running)
                        icon.rotation = 0
                }
            }

            Text {
                text: Voice.phase === "recording"
                    ? Math.floor(Voice.elapsed / 60) + ":" + String(Voice.elapsed % 60).padStart(2, "0")
                    : ""
                visible: text !== ""
                color: win.theme.dim
                font.family: Theme.uiFontFamily
                font.pixelSize: Theme.fontPx(15)
                font.features: { "tnum": 1 }
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: Voice.partial !== "" ? Voice.partial
                    : Voice.phase === "transcribing" ? I18n.tr("辨識中…")
                    : Voice.phase === "recording" ? I18n.tr("錄音中，說完按停止")
                    : I18n.tr("準備中…")
                color: win.theme.fg
                elide: Text.ElideLeft // 即時結果太長時留最後面的字
                font.family: Theme.uiFontFamily
                font.pixelSize: Theme.fontPx(15)
                Layout.maximumWidth: 420
                Layout.alignment: Qt.AlignVCenter
            }

            Repeater {
                // 辨識中只能取消。
                model: win.recording ? [
                    { label: I18n.tr("停止"), action: () => Voice.stop(), accent: true },
                    { label: I18n.tr("取消"), action: () => Voice.close(), accent: false }
                ] : [
                    { label: I18n.tr("取消"), action: () => Voice.close(), accent: false }
                ]

                delegate: Rectangle {
                    required property var modelData
                    implicitWidth: label.implicitWidth + 24
                    implicitHeight: 30
                    radius: 15
                    readonly property color fill: modelData.accent ? win.theme.accent : win.theme.surface
                    color: area.containsMouse ? Qt.lighter(fill, 1.15) : fill
                    Layout.alignment: Qt.AlignVCenter

                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: parent.modelData.label
                        color: parent.modelData.accent ? win.theme.accentFg : win.theme.fg
                        font.family: Theme.uiFontFamily
                        font.pixelSize: Theme.fontPx(14)
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: parent.modelData.action()
                    }
                }
            }
        }
    }
}
