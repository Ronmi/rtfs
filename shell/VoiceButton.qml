// 輸入框上的麥克風：按一下直接開始錄（Voice.record），再按一下停止；辨識結果交給 insert(text)。
// 目的地就是這個按鈕所在的輸入框，不猜焦點（INTENT.md「語音輸入」→「入口與目的地」）。
// 出錯或沒聽到內容：OSD 告知，按鈕變成錯誤色，hover 時用 tooltip 顯示完整訊息，下次按下時清掉。
// 別的地方正在錄音（或面板開著）時按鈕停用；按鈕被銷毀（例如對話框關了）就取消自己的錄音。
import QtQuick

Rectangle {
    id: root

    // 配色（Theme.dialogDark／dialogLight），由使用的地方傳入。
    property var theme: Theme.dialogDark
    property string intent: ""
    // function(text)：把辨識結果寫進輸入框。
    required property var insert

    property string error: ""
    // 這次錄音交給 Voice 的 sink；Voice.owner 跟它比對，看是不是自己的錄音。
    property var sink: null

    readonly property bool mine: sink !== null && Voice.owner === sink
    readonly property bool blocked: Voice.owner !== null && !mine
    readonly property bool recording: mine && (Voice.phase === "preparing" || Voice.phase === "recording")
    readonly property bool transcribing: mine && Voice.phase === "transcribing"

    function fail(message) {
        error = message;
        Osd.show({ glyph: "", text: message }); // microphone-slash
    }

    function activate() {
        if (mine) {
            if (recording)
                Voice.stop();
            return; // 辨識中不做事
        }
        if (blocked)
            return;
        error = "";
        sink = { intent: root.intent, insert: text => root.insert(text), failed: message => root.fail(message) };
        if (!Voice.record(sink))
            sink = null;
    }

    Component.onDestruction: if (sink !== null)
        Voice.cancelFor(sink)

    implicitWidth: 32
    implicitHeight: 32
    radius: width / 2
    opacity: blocked ? 0.4 : 1
    color: recording ? theme.danger
         : error !== "" ? theme.err
         : area.containsMouse && !blocked ? Qt.lighter(theme.surface, 1.3) : "transparent"

    // 錄音中慢慢閃，看得出麥克風開著。
    SequentialAnimation on opacity {
        running: root.recording
        loops: Animation.Infinite
        onRunningChanged: if (!running)
            root.opacity = Qt.binding(() => root.blocked ? 0.4 : 1)
        NumberAnimation { to: 0.55; duration: 600; easing.type: Easing.InOutQuad }
        NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutQuad }
    }

    Text {
        id: icon
        anchors.centerIn: parent
        text: root.transcribing ? "" : "" // spinner / microphone
        color: root.recording ? theme.dangerFg : root.error !== "" ? theme.dangerFg : theme.dim
        font.family: "FontAwesome"
        font.pixelSize: Theme.fontPx(16)

        RotationAnimation on rotation {
            running: root.transcribing
            loops: Animation.Infinite
            from: 0
            to: 360
            duration: 1000
        }
    }
    // 動畫停下時會停在當下的角度，要自己轉回來（動畫物件裡的 parent 不是 icon，所以寫在外面）。
    onTranscribingChanged: if (!transcribing)
        icon.rotation = 0

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.blocked ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: root.activate()
    }

    Tooltip {
        anchorItem: root
        shown: area.containsMouse && root.error !== ""

        Text {
            text: root.error
            color: Colors.shellFg
            font.family: Theme.uiFontFamily
            font.pixelSize: Theme.fontPx(14)
        }
    }
}
