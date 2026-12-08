// 螢幕鍵盤的狀態與送鍵（畫面在 OskWindow.qml）。IPC target osk：toggle/open/close。
// 按鍵經由 scripts/rtfs-vkbd（virtual-keyboard 協定）送出；它只在鍵盤顯示時執行，
// 收起時結束，compositor 會自動放開還按著的鍵，不會留下卡住的 Ctrl。
//
// 修飾鍵（送出「按下」後保持，狀態記在 mods）：
//   點一下：黏滯（latched），下一個一般鍵放開後一起放開；
//   點兩下（doubleTapMs 內）：鎖定（locked，鍵上亮小燈），再點一次才放開；
//   按住不放同時打其他鍵：真的長按（held），手指離開就放開。
// 送的都是真的按鍵事件，所以 niri 快捷鍵與 fcitx5（Ctrl+Space 切輸入法）都看得到。
// 例外是 Fn（fnCode）：狀態跟修飾鍵一樣，但不送出，只決定其他鍵送哪個 keycode
// （OskKeyboard 的 f 欄位，例如 Fn+← = Home），像筆電鍵盤的 Fn 由鍵盤自己處理。
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool shown: false
    // 在底部時的半透明開關（◐ 鍵）。半透明時鍵盤浮在視窗上面、不推開視窗，可以看到下面的東西。
    property bool translucent: false
    // 顯示在螢幕頂部：一律半透明（不推開視窗），◐ 鍵停用；回到底部時恢復 translucent 原本的狀態。
    property bool atTop: false
    readonly property bool translucentShown: atTop || translucent
    // 開著的 modal 對話框數（DialogFrame 維護）。遮罩會蓋住 OskWindow，所以這時改由對話框自己畫鍵盤。
    property int modals: 0
    // 鍵盤視窗正在佔保留區（把視窗推開）時是它的高度，否則 0。OskWindow 用 reserves 決定 exclusionMode，
    // 並回填 windowHeight；下拉式終端機用 reservedHeight 算自己的高度。
    readonly property bool reserves: !translucentShown
    property int windowHeight: 0
    readonly property int reservedHeight: shown && modals === 0 && reserves ? windowHeight : 0
    // 按著的修飾鍵：keycode → { state: "held" | "latched" | "locked", used, at }。
    // 每次改變都換一個新物件，畫面的綁定才會更新。
    property var mods: ({})
    readonly property int doubleTapMs: 400
    // evdev KEY_FN，只當 mods 的 key 用，不會送出。
    readonly property int fnCode: 464
    readonly property bool fn: !!mods[fnCode]

    function toggle() {
        shown = !shown;
    }

    onShownChanged: {
        mods = {};
        helper.running = shown;
    }

    function send(action, code) {
        if (helper.running)
            helper.write(action + " " + code + "\n");
    }

    function sendMod(action, code) {
        if (Number(code) !== fnCode)
            send(action, code);
    }

    function updateMods(change) {
        const next = Object.assign({}, mods);
        change(next);
        mods = next;
    }

    // 一般鍵：按下就送，手指放開才放開（長按的重複由程式自己處理）。
    function pressKey(code) {
        send("press", code);
        // 修飾鍵按著時打了別的鍵：這次是真的長按，放開修飾鍵時不要變成黏滯。
        updateMods(m => {
            for (const c in m)
                if (m[c].state === "held")
                    m[c] = Object.assign({}, m[c], { used: true });
        });
    }
    function releaseKey(code) {
        send("release", code);
        updateMods(m => {
            for (const c in m)
                if (m[c].state === "latched") {
                    sendMod("release", c);
                    delete m[c];
                }
        });
    }

    function modifierDown(code) {
        updateMods(m => {
            const s = m[code];
            if (!s) {
                sendMod("press", code);
                m[code] = { state: "held", used: false };
            } else if (s.state === "latched" && Date.now() - s.at < doubleTapMs) {
                m[code] = { state: "locked" };
            } else {
                sendMod("release", code);
                delete m[code];
            }
        });
    }
    function modifierUp(code) {
        updateMods(m => {
            const s = m[code];
            if (!s || s.state !== "held")
                return;
            if (s.used) {
                sendMod("release", code);
                delete m[code];
            } else {
                m[code] = { state: "latched", at: Date.now() };
            }
        });
    }

    Process {
        id: helper
        command: [Quickshell.shellDir + "/../scripts/rtfs-vkbd"]
        stdinEnabled: true
        stderr: SplitParser {
            onRead: line => console.warn("Osk:", line)
        }
        onExited: code => {
            if (root.shown) {
                console.warn("Osk: rtfs-vkbd exited with", code);
                root.shown = false;
            }
        }
    }

    IpcHandler {
        target: "osk"

        // @ipc public: 打開或關閉螢幕鍵盤
        function toggle(): void {
            root.toggle();
        }
        // @ipc public: 打開螢幕鍵盤
        function open(): void {
            root.shown = true;
        }
        // @ipc public: 關閉螢幕鍵盤
        function close(): void {
            root.shown = false;
        }
    }
}
