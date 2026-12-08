// 下拉式終端機：一個專用的 kitty 一般視窗（app-id rtfs-terminal），由 niri 的 window rule 讓它浮動、貼在上緣
// （rtfs 附的 terminal/niri.kdl）。IPC target terminal：toggle/open/close。
//
// 收起是 kitty 自己把 OS 視窗 unmap（`kitten @ resize-os-window --action hide`），行程與分頁都還在；
// niri 把重新顯示的視窗當成新開的視窗，所以會開在目前聚焦的工作區、拿到焦點、重新套用 window rule。
// kitty 的遙控 socket 只開放 resize-os-window：沒帶密碼的連線只能開關、調整大小，不能打字或讀內容。
//
// 大小由這裡決定：寬度是整個螢幕，高度 = min(設定比例 × 基準高度, 可用高度)。基準高度 = 螢幕高度 − 狀態列，
// 可用高度再扣掉正在推開視窗的螢幕鍵盤。打開前先在收起狀態下設好大小（kitty 收起時也能改），打開時就不會閃；
// 開著時螢幕鍵盤或螢幕大小變了，改用 niri 調整（niri 不會自己移動或縮小浮動視窗）。
//
// 開著時，它所在的螢幕切換工作區，就把它移到新的工作區；切換前它有焦點的話，焦點也跟過去。
// 不會因為工作區切換而換螢幕：換螢幕只在打開時發生（收起再打開，大小重新計算）。
//
// 焦點：持續記住最後一個有焦點的其他視窗（切換工作區時 niri 移過去的焦點也算）。收起時終端機有焦點，
// 而且那個視窗在某個螢幕正在顯示的工作區上，才把焦點還給它；不然不動，避免把畫面拉回別的工作區。
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string appId: "rtfs-terminal"
    readonly property string socket: (Quickshell.env("XDG_RUNTIME_DIR") ?? "/tmp") + "/rtfs-terminal.sock"

    // 開著時是 niri 的 Window 物件，收起或沒在執行時是 null。
    readonly property var window: Niri.windows.find(w => w.app_id === appId) ?? null
    readonly property var workspace: window ? Niri.workspaces.find(w => w.id === window.workspace_id) ?? null : null

    // 切換工作區之前它有沒有焦點（使用者在同一個工作區點了別的視窗才算失去）。
    property bool hadFocus: false
    // 最後一個有焦點的其他視窗，收起時還給它。
    property int lastWindow: -1
    // 正在打開：視窗出現後確認它拿到焦點。
    property bool opening: false
    // kitten 指令執行中：期間的開關要求忽略，避免狀態錯亂。
    property bool busy: false

    function targetOutput() {
        const pinned = Config.terminal.output;
        if (pinned && Quickshell.screens.some(s => s.name === pinned))
            return pinned;
        return Niri.focusedOutput;
    }

    // { width, height }，邏輯像素。
    function sizeFor(output) {
        const screen = Quickshell.screens.find(s => s.name === output);
        if (!screen)
            return null;
        const isBarScreen = screen === ShellState.barScreen;
        const base = screen.height - (isBarScreen ? Theme.barHeight : 0);
        const avail = base - (isBarScreen ? Osk.reservedHeight : 0);
        return {
            width: screen.width,
            height: Math.max(1, Math.min(Math.round(base * Config.terminal.height / 100), avail))
        };
    }

    function toggle() {
        if (!window)
            open();
        else
            close();
    }

    function open() {
        if (busy || window)
            return;
        // qs 重啟後還沒收到焦點事件時，lastWindow 是空的。
        if (Niri.focusedWindow && Niri.focusedWindow.app_id !== appId)
            lastWindow = Niri.focusedWindow.id;
        const fromOutput = Niri.focusedOutput;
        const output = targetOutput();
        const size = sizeFor(output);
        if (!size)
            return;
        // 新開的視窗出現在聚焦的螢幕上，所以先切過去（固定螢幕時）。
        if (output !== Niri.focusedOutput)
            Niri.focusMonitor(output);
        opening = true;
        requestedSize = size;
        openTimeout.restart();
        // 127：kitty 或 kitten 不在 PATH 上（qs 的 PATH 是 niri 給的，不一定是終端機裡的那個）。
        run(["sh", "-c", 'command -v kitty >/dev/null && command -v kitten >/dev/null || exit 127\n'
                + 'kitten @ --to "unix:$1" resize-os-window --width "$2" --height "$3" --unit pixels'
                + ' && kitten @ --to "unix:$1" resize-os-window --action show', "sh", socket, String(size.width), String(size.height)],
            code => {
                if (code === 127) {
                    opening = false;
                    // 復原上面為了固定螢幕做的 focusMonitor。
                    if (Niri.focusedOutput !== fromOutput)
                        Niri.focusMonitor(fromOutput);
                    Osd.show({ icon: "error", text: I18n.tr("找不到 kitty：下拉式終端機需要 kitty 和 kitten 在 niri 環境的 PATH 上") });
                } else if (code !== 0) {
                    launch(size);
                }
            });
    }

    function close() {
        if (busy || !window)
            return;
        opening = false;
        // 沒有焦點時，焦點已經在最後那個視窗上，收起後不用動。
        const hadKeyboard = window.is_focused;
        run(["kitten", "@", "--to", "unix:" + socket, "resize-os-window", "--action", "hide"], () => {
            if (hadKeyboard)
                restoreFocus();
        });
    }

    // 只在那個視窗所在的工作區正顯示在某個螢幕上時才還：不然會把畫面拉回舊的工作區。
    function restoreFocus() {
        const active = new Set(Niri.workspaces.filter(w => w.is_active).map(w => w.id));
        const last = Niri.windows.find(w => w.id === lastWindow);
        if (last && active.has(last.workspace_id))
            Niri.focusWindow(last.id);
    }

    // kitty 不在執行（第一次、或在裡面結束了 shell）。由 niri 啟動，kitty 不會跟著 qs 重啟而結束。
    // 使用者的 kitty.conf 之後疊上選用的 rtfs-terminal.conf，最後才是這裡一定要的選項。
    function launch(size) {
        const args = ["--class", appId, "--listen-on", "unix:" + socket,
            "--directory", Quickshell.env("HOME") ?? "/",
            "-o", "allow_remote_control=password",
            "-o", 'remote_control_password="" resize-os-window',
            "-o", "hide_window_decorations=yes",
            "-o", "remember_window_size=no",
            "-o", "initial_window_width=" + size.width,
            "-o", "initial_window_height=" + size.height];
        Quickshell.execDetached(["sh", "-c",
            'd="${KITTY_CONFIG_DIRECTORY:-${XDG_CONFIG_HOME:-$HOME/.config}/kitty}"\n'
            + 'rm -f "$0"\n'
            + 'if [ -f "$d/rtfs-terminal.conf" ]; then exec kitty -c "$d/kitty.conf" -c "$d/rtfs-terminal.conf" "$@"; fi\n'
            + 'exec kitty "$@"', socket].concat(args));
    }

    // 最後一次要求的大小。比對它而不是 niri 回報的大小：回報會晚到，螢幕鍵盤高度穩定前也會連續變好幾次。
    property var requestedSize: null
    function resize() {
        const size = wantedSize;
        if (!window || !size || (requestedSize && size.width === requestedSize.width && size.height === requestedSize.height))
            return;
        requestedSize = size;
        Niri.setWindowSize(window.id, size.width, size.height);
    }

    property var onDone: null
    function run(command, done) {
        busy = true;
        onDone = done;
        kitten.command = command;
        kitten.running = true;
    }

    Process {
        id: kitten
        onExited: code => {
            root.busy = false;
            const done = root.onDone;
            root.onDone = null;
            if (done)
                done(code);
        }
    }

    Timer {
        id: openTimeout
        interval: 3000
        onTriggered: root.opening = false
    }

    onWindowChanged: {
        if (!window)
            return;
        if (opening) {
            opening = false;
            hadFocus = true;
            // niri 不會讓新視窗搶走全螢幕視窗的焦點；固定螢幕時焦點也可能還在別的螢幕。
            if (!window.is_focused)
                Niri.focusWindow(window.id);
        }
    }

    Connections {
        target: Niri

        function onWindowFocusChanged(id) {
            const w = root.window;
            const focused = Niri.windows.find(x => x.id === id);
            if (focused && focused.app_id !== root.appId)
                root.lastWindow = id;
            if (!w)
                return;
            if (id === w.id)
                root.hadFocus = true;
            else if (focused?.workspace_id === w.workspace_id)
                root.hadFocus = false;
        }

        function onWorkspaceActivated(id, focused) {
            const w = root.window;
            const ws = Niri.workspaces.find(x => x.id === id);
            if (!w || !ws || !root.workspace || w.workspace_id === id || root.workspace.output !== ws.output)
                return;
            Niri.moveWindowToWorkspace(w.id, id, false);
            if (focused && root.hadFocus)
                Niri.focusWindow(w.id);
        }
    }

    // 螢幕鍵盤推開或收回、螢幕大小改變（旋轉）、設定改變時，重算開著的終端機大小。
    readonly property var wantedSize: window && workspace ? sizeFor(workspace.output) : null
    onWantedSizeChanged: resizeLater.restart()

    Timer {
        id: resizeLater
        interval: 50
        onTriggered: root.resize()
    }

    IpcHandler {
        target: "terminal"

        // @ipc public: 開關下拉式終端機
        function toggle(): void {
            root.toggle();
        }
        // @ipc public: 打開下拉式終端機
        function open(): void {
            if (!root.window)
                root.open();
            else if (!root.window.is_focused)
                Niri.focusWindow(root.window.id);
        }
        // @ipc public: 收起下拉式終端機
        function close(): void {
            root.close();
        }
    }
}
