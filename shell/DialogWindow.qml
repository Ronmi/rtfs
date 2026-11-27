// 一般視窗容器（zenity 等工具的預設）：由 niri 管理，不搶整個桌面，可以同時開好幾個。
// 裡面放 DialogBody；用視窗的關閉鈕或 niri 的關閉視窗動作關掉，等同按 Esc。由 Dialogs 動態建立。
import QtQuick
import Quickshell

FloatingWindow {
    id: root

    property var spec: ({})
    readonly property alias body: body

    signal finished(var payload)
    signal event(var payload)

    function show() {
        fittedHeight = implicitHeight;
        visible = true;
        if (spec.maximized)
            maximized = true;
        if (spec.fullscreen)
            fullscreen = true;
        body.focusFirst();
    }

    visible: false
    // 標題也給 niri 的 window rule 比對用。
    title: spec.title || "rtfs-ui"
    implicitWidth: spec.width ?? Math.max(440, Math.min(body.implicitWidth + 48, spec.wrap === false ? 1600 : 640))
    implicitHeight: spec.height ?? fitHeight
    minimumSize: Qt.size(240, 120)

    // 內容改變（update 顯示／隱藏 field 等）時跟著調整高度，長高縮小都做。
    // spec 指定了 height、使用者拖過大小、最大化／全螢幕時不動。
    // QuickShell 0.3.2 的 FloatingWindow 顯示之後就不理 implicitHeight（設 height 也沒用），
    // 只有 minimumSize／maximumSize 會讓 Qt 真的調整視窗：先夾在目標高度，調完再放開，使用者之後還能自己拖。
    readonly property int fitHeight: Math.min(body.implicitHeight + 48, (screen?.height ?? 100000) - 96)
    property int fittedHeight: 0
    property bool userSized: false
    onFitHeightChanged: if (visible) Qt.callLater(refit)
    // 不是自己調的高度改變 = 使用者拖過（或 niri 改的），之後就不再自動調整。
    onHeightChanged: if (visible && !releaseTimer.running && height !== fittedHeight) userSized = true

    function refit() {
        if (spec.height !== undefined || userSized || maximized || fullscreen || fitHeight === height)
            return;
        fittedHeight = fitHeight;
        minimumSize = Qt.size(240, fitHeight);
        maximumSize = Qt.size(16777215, fitHeight);
        releaseTimer.restart();
    }
    Timer {
        id: releaseTimer
        interval: 300
        onTriggered: {
            root.minimumSize = Qt.size(240, 120);
            // Qt 的「沒有上限」（QWINDOWSIZE_MAX）；設成 0×0 不算放開，使用者會拖不動。
            root.maximumSize = Qt.size(16777215, 16777215);
            // 大小限制要等下一次 surface commit 才送給 niri；視窗沒重畫就一直卡在剛才的高度，使用者拖不動。
            nudge.flip = !nudge.flip;
        }
    }
    // 一般視窗跟其他程式一樣用淺色（TWICE 配色原則：程式淺色、shell 深色）。
    color: Theme.dialogLight.bg

    onClosed: body.finish(null, "dismiss")

    // 只用來觸發重畫（見 releaseTimer），幾乎看不到。
    Rectangle {
        id: nudge
        property bool flip: false
        width: 1
        height: 1
        color: flip ? "#01000000" : "transparent"
    }

    DialogBody {
        id: body
        anchors.fill: parent
        anchors.margins: 24
        theme: Theme.dialogLight
        spec: root.spec
        fieldSpecs: root.spec.fields ?? []
        onFinished: payload => root.finished(payload)
        onEvent: payload => root.event(payload)
    }
}
