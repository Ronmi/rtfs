// 對話框共用的單行輸入框：圓角底、placeholder、可選的左側 FontAwesome 圖示。
// keyHandler(event)：輸入框先把按鍵交給它（例如清單的上下鍵、Enter 觸發預設按鈕），沒接受的才自己處理。
import QtQuick

Rectangle {
    id: root

    // 配色（Theme.dialogDark／dialogLight），由使用的地方傳入；預設深色。
    property var theme: Theme.dialogDark

    property alias text: input.text
    property alias input: input
    property string placeholder
    property string glyph: ""
    property bool password: false
    property bool readOnly: false
    property var keyHandler: null
    // 右邊留給按鈕（下拉箭頭、麥克風）的寬度，文字不會跑到按鈕底下。
    property int rightInset: 0

    implicitWidth: 240
    implicitHeight: 42
    radius: 10
    color: theme.surface
    border.width: input.activeFocus ? 2 : 1
    border.color: input.activeFocus ? theme.accent : theme.line

    Text {
        visible: root.glyph !== ""
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: root.glyph
        color: theme.dim
        font.family: "FontAwesome"
        font.pixelSize: Theme.fontPx(15)
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: root.glyph !== "" ? 40 : 14
        anchors.rightMargin: 14 + root.rightInset
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        readOnly: root.readOnly
        // 讓 Tab／Shift+Tab 能在對話框的欄位之間移動（核取方塊、清單等 field 自己也有設）。
        activeFocusOnTab: true
        echoMode: root.password ? TextInput.Password : TextInput.Normal
        color: theme.fg
        selectionColor: theme.accent
        selectedTextColor: theme.accentFg
        selectByMouse: true
        font.family: Theme.uiFontFamily
        font.pixelSize: Theme.fontPx(16)
        // 單行輸入框不收換行：TextInput 會照收貼上或程式設定的換行，卻畫不出來，值裡就藏著看不見的字元
        // （設定視窗實際遇過）。直接去掉，游標留在原本的相對位置。
        onTextChanged: {
            if (!/[\r\n]/.test(text))
                return;
            const pos = text.slice(0, cursorPosition).replace(/[\r\n]/g, "").length;
            text = text.replace(/[\r\n]/g, "");
            cursorPosition = pos;
        }
        Keys.onPressed: event => {
            if (root.keyHandler)
                root.keyHandler(event);
        }

        // 密碼框每次拿到焦點都重送輸入法提示。Qt 6.8.2 的 text-input-v3 只在提示改變時才送
        // set_content_type，但協定規定每次 enable 都會把提示重設成預設值，所以同一個 qs 第二次用到
        // 密碼框時，輸入法（fcitx5）只看到一般輸入框，會開始組字（鎖定畫面切中文時實測）。
        // 先換成另一個值再換回來，逼它重送；update 要帶 ImQueryAll，只帶 ImHints 會被 Qt 提早略過。
        // 延遲一下：視窗拿到焦點和 text-input 的 enter 誰先到不一定，要在 enter 之後才有用。
        property bool hintFlip: false
        inputMethodHints: hintFlip ? Qt.ImhPreferLatin : Qt.ImhNone
        onActiveFocusChanged: if (activeFocus && root.password)
            hintRefresh.restart()

        Timer {
            id: hintRefresh
            interval: 100
            onTriggered: {
                if (!input.activeFocus)
                    return;
                input.hintFlip = true;
                Qt.inputMethod.update(Qt.ImQueryAll);
                input.hintFlip = false;
                Qt.inputMethod.update(Qt.ImQueryAll);
            }
        }

        Text {
            visible: input.text === "" && !input.inputMethodComposing
            anchors.verticalCenter: parent.verticalCenter
            text: root.placeholder
            color: theme.dim
            font: input.font
        }
    }
}
