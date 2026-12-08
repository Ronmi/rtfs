// 語音輸入面板（狀態與動作都在 Voice.qml）：目的地、後端狀態、情境、開始／停止按鈕、狀態與即時辨識結果。
// 用共用的 DialogFrame：modal，開在 niri 聚焦的螢幕，開著時點不到其他視窗，目的地就不會在背後變掉。
// 語言：設定有多個可選時才出現一排語言（只能用點的），預設選設定的 voice.language。
// 鍵盤：Enter 開始／停止，Tab 換情境，Esc 取消並關閉（右上角的 × 相同）；點變暗的區域不做事（誤觸不該丟掉錄音）。
import QtQuick

DialogFrame {
    id: root

    readonly property var theme: Theme.dialogDark
    // 選了「自訂…」：情境是輸入框裡的文字。
    property bool customMode: false

    // 情境的選項：一般（不傳 --intent）、啟動器，加上設定裡的其他情境。
    readonly property var intentOptions: [
        { label: I18n.tr("一般"), value: "" },
        { label: I18n.tr("啟動器"), value: "launcher" }
    ].concat(Config.voice.intents.filter(s => s !== "" && s !== "launcher").map(s => ({ label: s, value: s })))

    // 語言的選項：設定的「說的語言」（空白時是「不指定」，不傳 --language），加上 voice.languages。
    // 只有一個選項時不顯示那一排。
    readonly property var languageOptions: {
        const main = Config.voice.language.trim();
        const opts = [{ label: main !== "" ? main : I18n.tr("不指定"), value: main }];
        for (const l of Config.voice.languages.map(s => s.trim())) {
            if (l !== "" && !opts.some(o => o.value === l))
                opts.push({ label: l, value: l });
        }
        return opts;
    }

    cardWidth: 460
    dismissOnClick: false
    onDismissed: Voice.close()

    Connections {
        target: Voice
        function onShownChanged() {
            if (Voice.shown) {
                root.customMode = false;
                customInput.text = "";
                root.open();
                main.forceActiveFocus();
            } else {
                root.close();
            }
        }
    }

    function selectIntent(value) {
        customMode = false;
        Voice.intent = value;
    }
    function selectCustom() {
        customMode = true;
        Voice.intent = customInput.text.trim();
        customInput.input.forceActiveFocus();
    }
    // Tab：依序換到下一個情境（最後是「自訂…」，然後回到第一個）。
    function nextIntent() {
        if (customMode) {
            selectIntent(intentOptions[0].value);
            return;
        }
        const i = intentOptions.findIndex(o => o.value === Voice.intent);
        if (i >= 0 && i + 1 < intentOptions.length)
            selectIntent(intentOptions[i + 1].value);
        else
            selectCustom();
    }

    readonly property string destinationText: {
        const d = Voice.destination;
        if (d.kind === "launcher")
            return I18n.tr("啟動器的搜尋框");
        if (d.kind === "window")
            return d.title !== "" ? d.appId + " · " + d.title : d.appId;
        if (d.kind === "layer")
            return d.namespace;
        return I18n.tr("剪貼簿（沒有聚焦的視窗）");
    }

    readonly property string backendText: {
        const s = Voice.status;
        if (!s)
            return I18n.tr("查詢中…");
        if (!s.ok)
            return s.error ?? I18n.tr("無法使用");
        const vad = s.vad === "always" ? I18n.tr("講完會自動停止")
            : s.vad === "optional" ? I18n.tr("可要求自動停止（尚未支援）")
            : I18n.tr("要按停止才會結束");
        return [s.name ?? "", vad].concat(s.streaming ? [I18n.tr("會即時顯示辨識結果")] : []).join(" · ");
    }

    readonly property string phaseText: {
        switch (Voice.phase) {
        case "preparing":
            return I18n.tr("準備中…");
        case "recording":
            return Voice.autostop ? I18n.tr("錄音中（講完會自動停止）") : I18n.tr("錄音中");
        case "transcribing":
            return I18n.tr("辨識中…");
        case "empty":
            return I18n.tr("沒有聽到內容");
        case "error":
            return I18n.tr("失敗");
        default:
            return I18n.tr("按開始或 Enter 說話");
        }
    }

    Item {
        id: main
        width: parent.width
        height: column.implicitHeight
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                Voice.primary();
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab && !Voice.busy) {
                root.nextIntent();
                event.accepted = true;
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: 14

            Item {
                width: parent.width
                height: Math.max(title.implicitHeight, closeButton.height)

                Text {
                    id: title
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("語音輸入")
                    color: root.theme.fg
                    font.family: Theme.uiFontFamily
                    font.pixelSize: Theme.fontPx(20)
                    font.bold: true
                }

                // 觸控／滑鼠用的 Esc（取消並關閉）：點變暗的區域不做事，平板上很容易誤觸，所以離開要靠這顆按鈕。
                Rectangle {
                    id: closeButton
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    height: 40
                    radius: width / 2
                    color: closeArea.containsMouse ? Qt.lighter(root.theme.surface, 1.15) : root.theme.surface

                    Text {
                        anchors.centerIn: parent
                        text: "" // times
                        color: root.theme.fg
                        font.family: "FontAwesome"
                        font.pixelSize: Theme.fontPx(18)
                    }
                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Voice.close()
                    }
                }
            }

            InfoRow {
                glyph: "" // arrow-right
                text: root.destinationText
            }
            InfoRow {
                glyph: "" // server
                text: root.backendText
                textColor: Voice.status && !Voice.status.ok ? root.theme.err : root.theme.dim
            }

            Flow {
                width: parent.width
                spacing: 8
                enabled: !Voice.busy
                opacity: enabled ? 1 : 0.5

                Repeater {
                    model: root.intentOptions
                    Chip {
                        required property var modelData
                        text: modelData.label
                        selected: !root.customMode && Voice.intent === modelData.value
                        onClicked: root.selectIntent(modelData.value)
                    }
                }
                Chip {
                    text: I18n.tr("自訂…")
                    selected: root.customMode
                    onClicked: root.selectCustom()
                }
            }

            DialogInput {
                id: customInput
                visible: root.customMode
                enabled: !Voice.busy
                width: parent.width
                theme: root.theme
                placeholder: I18n.tr("情境（原樣傳給 rtfs-voice-input）")
                onTextChanged: if (root.customMode) Voice.intent = text.trim()
                // Enter 只確認欄位，焦點回到面板（下一個 Enter 才開始錄音）。
                keyHandler: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Tab) {
                        main.forceActiveFocus();
                        event.accepted = true;
                    }
                }
            }

            Flow {
                visible: root.languageOptions.length > 1
                width: parent.width
                spacing: 8
                enabled: !Voice.busy
                opacity: enabled ? 1 : 0.5

                Text {
                    height: 34
                    verticalAlignment: Text.AlignVCenter
                    text: "" // language
                    color: root.theme.dim
                    font.family: "FontAwesome"
                    font.pixelSize: Theme.fontPx(16)
                }
                Repeater {
                    model: root.languageOptions
                    Chip {
                        required property var modelData
                        text: modelData.label
                        selected: Voice.language === modelData.value
                        onClicked: Voice.language = modelData.value
                    }
                }
            }

            Row {
                spacing: 18

                Rectangle {
                    id: button
                    readonly property bool active: Voice.phase === "preparing" || Voice.phase === "recording"
                    width: 72
                    height: 72
                    radius: width / 2
                    color: active ? root.theme.danger : Voice.phase === "transcribing" ? root.theme.surface : root.theme.accent
                    opacity: area.containsMouse && Voice.phase !== "transcribing" ? 0.85 : 1

                    Text {
                        anchors.centerIn: parent
                        // stop / spinner / microphone
                        text: button.active ? "" : Voice.phase === "transcribing" ? "" : ""
                        color: button.active ? root.theme.dangerFg : Voice.phase === "transcribing" ? root.theme.fg : root.theme.accentFg
                        font.family: "FontAwesome"
                        font.pixelSize: Theme.fontPx(28)
                        // 只有辨識中才轉；其他狀態一律 0 度，不會停在動畫轉到一半的角度。
                        property real spin: 0
                        rotation: Voice.phase === "transcribing" ? spin : 0
                        NumberAnimation on spin {
                            running: Voice.phase === "transcribing"
                            from: 0
                            to: 360
                            duration: 1200
                            loops: Animation.Infinite
                        }
                    }

                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Voice.primary();
                            main.forceActiveFocus();
                        }
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Text {
                        text: root.phaseText
                        color: Voice.phase === "error" ? root.theme.err : root.theme.fg
                        font.family: Theme.uiFontFamily
                        font.pixelSize: Theme.fontPx(17)
                    }
                    Text {
                        visible: Voice.phase === "recording"
                        text: Math.floor(Voice.elapsed / 60) + ":" + String(Voice.elapsed % 60).padStart(2, "0")
                        color: root.theme.dim
                        font.family: Theme.uiFontFamily
                        font.pixelSize: Theme.fontPx(14)
                    }
                }
            }

            // 錯誤訊息（rtfs-voice-input 的 stderr 最後一行）。
            Text {
                visible: Voice.phase === "error" && Voice.message !== ""
                width: parent.width
                wrapMode: Text.Wrap
                text: Voice.message
                color: root.theme.err
                font.family: Theme.uiFontFamily
                font.pixelSize: Theme.fontPx(14)
            }

            // 串流後端的中間結果，每次取代上一次。
            Text {
                visible: Voice.partial !== "" && Voice.busy
                width: parent.width
                wrapMode: Text.Wrap
                text: Voice.partial
                color: root.theme.dim
                font.family: Theme.uiFontFamily
                font.pixelSize: Theme.fontPx(16)
            }
        }
    }

    component InfoRow: Row {
        property alias glyph: icon.text
        property alias text: label.text
        property color textColor: root.theme.dim
        width: parent.width
        spacing: 10

        Text {
            id: icon
            width: 18
            horizontalAlignment: Text.AlignHCenter
            color: root.theme.dim
            font.family: "FontAwesome"
            font.pixelSize: Theme.fontPx(14)
        }
        Text {
            id: label
            width: parent.width - icon.width - parent.spacing
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            color: parent.textColor
            font.family: Theme.uiFontFamily
            font.pixelSize: Theme.fontPx(14)
        }
    }

    component Chip: Rectangle {
        id: chip
        property alias text: chipLabel.text
        property bool selected: false
        signal clicked

        implicitWidth: chipLabel.implicitWidth + 28
        implicitHeight: 34
        radius: height / 2
        color: selected ? root.theme.accent : chipArea.containsMouse ? Qt.lighter(root.theme.surface, 1.15) : root.theme.surface

        Text {
            id: chipLabel
            anchors.centerIn: parent
            color: chip.selected ? root.theme.accentFg : root.theme.fg
            font.family: Theme.uiFontFamily
            font.pixelSize: Theme.fontPx(14)
        }
        MouseArea {
            id: chipArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }
}
