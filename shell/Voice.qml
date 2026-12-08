// 語音輸入：開關面板（VoicePanel.qml）、跑 rtfs-voice-input、把結果送到目的地。
// 介面約定在 rtfs-voice-input 專案的 docs/rtfs-interface.md；UX 的決定見 INTENT.md 的「語音輸入」。
// 兩種用法，同一時間只有一段錄音（owner 記錄是誰的）：
// - 面板（熱鍵、狀態列）：打開時不錄音，按「開始」才跑 listen。目的地在打開時自動決定：
//   面板是 modal，開著時點不到其他視窗，所以打開時看到的就是關閉後焦點回去的地方。
// - 直接錄（record(sink)）：呼叫就開始錄，結果交給 sink。沒有 modal 擋著，焦點可能在錄音中被移走，
//   所以一定要事先綁定目的地，這裡不猜。
// IPC：qs ipc call voice toggle|open|close（niri 快捷鍵用 toggle；面板開著或直接錄的時候按就是取消）。
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool shown: false

    // 目前這段錄音是誰的：null（沒有）、"panel"（面板開著），或 record() 收到的 sink。
    property var owner: null
    readonly property bool direct: owner !== null && owner !== "panel"

    // 目的地：{ kind: "launcher" }、{ kind: "window", appId, title }、
    // { kind: "layer", namespace }（例如 kitty quick-access-terminal）或 { kind: "clipboard" }。
    property var destination: ({ kind: "clipboard" })

    // rtfs-voice-input status 的結果（{ ok, error, name, vad, streaming }）；還沒查過是 null。
    property var status: null
    readonly property bool checking: statusProc.running

    // idle | preparing（程序已啟動、還沒收到 recording）| recording | transcribing | empty（沒聽到話）| error
    property string phase: "idle"
    readonly property bool busy: phase === "preparing" || phase === "recording" || phase === "transcribing"
    property string message: ""
    property string partial: ""
    property bool autostop: false
    property int elapsed: 0

    // 情境：""（一般，不傳 --intent）、"launcher"、設定裡的其他字串，或自訂的文字。
    property string intent: ""
    // 說的語言（BCP-47，例如 "zh-TW"）；""＝不傳 --language，用 rtfs-voice-input 的預設。
    // 面板打開和直接錄的時候從設定 voice.language 重設，面板上的切換只對那一次有效。
    property string language: ""

    readonly property var commandBase: Config.voice.command.split(/\s+/).filter(w => w)

    // 找得到 voice.command 才顯示語音的入口（狀態列那一半、麥克風按鈕），沒裝 rtfs-voice-input 的人
    // 就不會看到按了只會報錯的按鈕。只在啟動和指令設定改變時檢查（不輪詢），所以裝好之後要重新啟動 shell。
    // 設定頁和 IPC 照樣有：指令不在 PATH 裡時，要能從設定頁改路徑；設定頁也有「重新偵測」按鈕，
    // 裝好之後按一下就好，不必重新啟動 shell。
    property bool available: false
    readonly property bool detecting: whichProc.running
    onCommandBaseChanged: checkAvailable()
    Component.onCompleted: checkAvailable()

    function checkAvailable() {
        if (commandBase.length === 0) {
            available = false;
            return;
        }
        if (whichProc.running)
            return;
        whichProc.command = ["sh", "-c", 'command -v -- "$1" >/dev/null', "sh", commandBase[0]];
        whichProc.running = true;
    }
    readonly property string scripts: Quickshell.shellDir + "/../scripts"

    function toggle() {
        if (owner !== null)
            close();
        else
            open();
    }

    function open() {
        if (owner !== null || LockScreen.locked)
            return;
        owner = "panel";
        phase = "idle";
        message = "";
        partial = "";
        elapsed = 0;
        language = Config.voice.language.trim();
        pickDestination();
        refreshStatus();
        shown = true;
    }

    // 關閉一律取消：錄音中或辨識中的結果都不要了。直接錄的也一起取消，並通知 sink。
    function close() {
        const sink = direct ? owner : null;
        cancel();
        shown = false;
        owner = null;
        sink?.canceled?.();
    }

    // 直接錄：馬上開始，結果交給 sink，不開面板。已經有別的錄音（或面板開著）時拒絕，回傳 false。
    // sink：{ intent（選填，預設一般）, insert(text)（必填，收結果）, failed(message)（選填：出錯；
    // 沒有 empty 時沒聽到內容也算）, empty()（選填：沒聽到內容）, canceled()（選填：被取消，例如熱鍵）,
    // event(name, value)（選填："state"（"recording"／"transcribing"）或 "partial"（即時辨識結果））,
    // indicator（true：錄音中顯示提示條，給沒有自己畫面的呼叫者，例如 rtfs-ui voice） }。
    // 錄音中再呼叫 stop() 停止並辨識；sink 不再需要結果時（例如輸入框被銷毀）呼叫 cancelFor(sink)。
    function record(sink) {
        // listen.running：上一段取消後程序可能還沒結束。
        if (owner !== null || listen.running || LockScreen.locked || !sink || typeof sink.insert !== "function"
                || commandBase.length === 0)
            return false;
        owner = sink;
        intent = sink.intent ?? "";
        language = Config.voice.language.trim();
        start();
        return true;
    }

    // rtfs-ui 輸入框要不要放麥克風：找不到語音指令就不放；spec 的 voice（true／false）優先，
    // 沒寫就照設定 voice.fieldButton。
    function fieldButtonShown(flag) {
        if (!available)
            return false;
        if (flag === true || flag === false)
            return flag;
        switch (Config.voice.fieldButton) {
        case "always": return true;
        case "tablet": return ShellState.tabletMode;
        default: return false;
        }
    }

    function cancelFor(sink) {
        if (owner === sink && sink !== null)
            close();
    }

    function pickDestination() {
        if (Launcher.shown) {
            destination = { kind: "launcher" };
            intent = "launcher";
            return;
        }
        intent = "";
        const w = Niri.focusedWindow;
        destination = w
            ? { kind: "window", appId: w.app_id ?? "", title: w.title ?? "" }
            : { kind: "clipboard" };
        if (w)
            return;
        // 沒有聚焦的視窗時，焦點可能在別人的 layer surface 上（例如 kitty quick-access-terminal）。
        Niri.query("Layers", ok => {
            const layer = ok.Layers.find(l => l.keyboard_interactivity === "Exclusive"
                && !l.namespace.startsWith("rtfs-"));
            if (layer && root.shown && root.destination.kind === "clipboard")
                root.destination = { kind: "layer", namespace: layer.namespace };
        });
    }

    function refreshStatus() {
        if (statusProc.running || commandBase.length === 0)
            return;
        statusProc.started = false;
        statusProc.lastErr = "";
        statusProc.command = commandBase.concat(["status"]);
        statusProc.running = true;
    }

    function start() {
        if (busy || listen.running || commandBase.length === 0)
            return;
        phase = "preparing";
        message = "";
        partial = "";
        elapsed = 0;
        autostop = false;
        listen.started = false;
        listen.canceled = false;
        listen.gotDone = false;
        listen.lastErr = "";
        listen.command = commandBase.concat(["listen"])
            .concat(intent !== "" ? ["--intent", intent] : [])
            .concat(language !== "" ? ["--language", language] : []);
        listen.running = true;
    }

    function stop() {
        if (phase !== "recording" && phase !== "preparing")
            return;
        // 程序可能已經自己結束（daemon 判斷講完）；寫入前先確認。
        if (listen.running)
            listen.write("stop\n");
    }

    function cancel() {
        if (!listen.running)
            return;
        listen.canceled = true;
        listen.write("cancel\n");
        phase = "idle";
    }

    // 主按鈕／Enter：閒置時開始，錄音中停止，辨識中不做事。
    function primary() {
        if (phase === "preparing" || phase === "recording")
            stop();
        else if (!busy)
            start();
    }

    function finish(text) {
        if (direct) {
            const sink = owner;
            phase = "idle";
            owner = null;
            if (text !== "")
                sink.insert(text);
            else if (sink.empty)
                sink.empty();
            else
                sink.failed?.(I18n.tr("沒有聽到內容"));
            return;
        }
        if (text === "") {
            phase = "empty";
            return;
        }
        owner = null;
        const dest = destination;
        shown = false;
        phase = "idle";
        if (dest.kind === "launcher" && Launcher.shown) {
            Launcher.query += text;
            return;
        }
        if (dest.kind === "window" || dest.kind === "layer") {
            // 直接打字（自訂 keymap，送的時候暫停輸入法），不經過剪貼簿，終端機也不必換貼上的快捷鍵。
            // rtfs-type 預設等 300 ms 才送，面板關閉、焦點回到原處都在這段時間內完成。
            typeText(text);
        } else {
            copyToClipboard(text, I18n.tr("已複製到剪貼簿"));
        }
    }

    // 打字到目前聚焦的地方；失敗時改放剪貼簿（見 typer）。
    function typeText(text) {
        typer.text = text;
        typer.started = false;
        typer.command = [scripts + "/rtfs-type", "--", text];
        typer.running = true;
    }

    // 不用 Quickshell.clipboardText：Wayland 只讓有焦點的 surface 設定剪貼簿，面板一關就不是我們了。
    function copyToClipboard(text, note) {
        Quickshell.execDetached(["wl-copy", "--", text]);
        Osd.show({ glyph: "", text: note });
    }

    function fail(text) {
        const msg = text.replace(/^rtfs-voice-input: /, "");
        if (direct) {
            const sink = owner;
            phase = "idle";
            owner = null;
            sink.failed?.(msg);
            return;
        }
        phase = "error";
        message = msg;
        refreshStatus();
    }

    Process {
        id: listen

        property bool started: false
        property bool canceled: false
        property bool gotDone: false
        property string lastErr: ""

        stdinEnabled: true
        onStarted: started = true
        stdout: SplitParser {
            onRead: line => {
                let e;
                try {
                    e = JSON.parse(line);
                } catch (err) {
                    console.warn("rtfs-voice-input:", line);
                    return;
                }
                if (listen.canceled)
                    return;
                if (e.event === "recording") {
                    root.phase = "recording";
                    root.autostop = !!e.autostop;
                } else if (e.event === "partial") {
                    root.partial = e.text ?? "";
                } else if (e.event === "transcribing") {
                    root.phase = "transcribing";
                } else if (e.event === "done") {
                    listen.gotDone = true;
                    root.finish(e.text ?? "");
                }
                // 不認得的事件照約定忽略。
            }
        }
        stderr: SplitParser {
            onRead: line => {
                if (line.trim() !== "")
                    listen.lastErr = line;
            }
        }
        onExited: code => {
            if (canceled || gotDone)
                return;
            if (code !== 0)
                root.fail(lastErr || I18n.tr("語音辨識失敗（結束代碼 %1）", code));
            else if (root.direct)
                root.fail(I18n.tr("語音辨識沒有傳回結果"));
            else
                root.phase = "idle";
        }
        // 指令不存在時不會 started，也不會 exited。
        onRunningChanged: if (!running && !started && !canceled)
            root.fail(I18n.tr("無法執行 %1", root.commandBase[0] ?? ""))
    }

    // 打字失敗（例如連不上 compositor）時改放剪貼簿：辨識結果不能丟，後端可能要付費。
    Process {
        id: typer

        property string text: ""
        property bool started: false

        onStarted: started = true
        onExited: code => {
            if (code !== 0)
                root.copyToClipboard(text, I18n.tr("無法直接輸入，已複製到剪貼簿"));
        }
        // 指令不存在時不會 started，也不會 exited。
        onRunningChanged: if (!running && !started)
            root.copyToClipboard(text, I18n.tr("無法直接輸入，已複製到剪貼簿"))
    }

    Process {
        id: whichProc
        onExited: code => root.available = code === 0
    }

    Process {
        id: statusProc

        property bool started: false
        property string lastErr: ""

        onStarted: started = true
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.status = JSON.parse(line);
                } catch (err) {
                    console.warn("rtfs-voice-input status:", line);
                }
            }
        }
        stderr: SplitParser {
            onRead: line => {
                if (line.trim() !== "")
                    statusProc.lastErr = line;
            }
        }
        onExited: code => {
            if (code !== 0)
                root.status = { ok: false, error: (lastErr || I18n.tr("查詢失敗（結束代碼 %1）", code)).replace(/^rtfs-voice-input: /, "") };
        }
        onRunningChanged: if (!running && !started)
            root.status = { ok: false, error: I18n.tr("無法執行 %1，請確認已安裝 rtfs-voice-input", root.commandBase[0] ?? "") }
    }

    onPhaseChanged: if (direct && (phase === "recording" || phase === "transcribing"))
        owner.event?.("state", phase)
    onPartialChanged: if (direct && partial !== "")
        owner.event?.("partial", partial)

    Timer {
        interval: 1000
        repeat: true
        running: root.phase === "recording"
        onTriggered: root.elapsed += 1
    }

    Connections {
        target: LockScreen
        function onLockedChanged() {
            if (LockScreen.locked)
                root.close();
        }
    }

    IpcHandler {
        target: "voice"

        // @ipc public: 打開或關閉語音輸入面板；面板開著或有輸入框正在直接錄音時是取消
        function toggle(): void {
            root.toggle();
        }
        // @ipc public: 打開語音輸入面板（待機，按開始才錄音；鎖定或已經在錄音時不會打開）
        function open(): void {
            root.open();
        }
        // @ipc public: 關閉語音輸入面板，取消所有錄音與辨識（包括輸入框的直接錄音）
        function close(): void {
            root.close();
        }
    }

    VoicePanel {}
    VoiceIndicator {}
}
