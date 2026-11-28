// 狀態列的 MOMO 色塊，用分隔線分成左右兩半，兩邊都是「點了會跑出要互動的東西」：
// 左邊切換 shell 自己的螢幕鍵盤（Osk.qml），右邊開關語音輸入面板（Voice.qml）。
// 分隔線在窄螢幕（Theme.barCompact）也保留：少了它就看不出是兩顆按鈕。
// 找不到語音指令（沒裝 rtfs-voice-input）時只剩螢幕鍵盤，見 Voice.available。
import QtQuick
import Quickshell

Rectangle {
    id: root

    implicitWidth: row.implicitWidth
    implicitHeight: Theme.blockHeight
    radius: Theme.blockRadius
    color: Colors.momo

    Row {
        id: row
        anchors.fill: parent

        Half {
            glyph: "" // keyboard-o
            tip: I18n.tr("螢幕鍵盤")
            onClicked: Osk.toggle()
        }
        Rectangle {
            visible: Voice.available
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: parent.height * 0.6
            color: Colors.inkDark
            opacity: 0.4
        }
        Half {
            visible: Voice.available
            glyph: "" // microphone
            tip: I18n.tr("語音輸入")
            onClicked: Voice.toggle()
        }
    }

    component Half: Item {
        id: half
        property string glyph
        property string tip
        signal clicked

        implicitWidth: icon.implicitWidth + 2 * Theme.blockPadding
        height: parent.height

        Text {
            id: icon
            anchors.centerIn: parent
            text: half.glyph
            color: Colors.inkDark
            font.family: "FontAwesome"
            font.pixelSize: Theme.blockFont.pixelSize
        }

        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: half.clicked()
        }

        Tooltip {
            anchorItem: half
            shown: hover.containsMouse

            Text {
                text: half.tip
                color: Colors.shellFg
                font.family: Theme.uiFontFamily
                font.pixelSize: Theme.fontPx(14)
            }
        }
    }
}
