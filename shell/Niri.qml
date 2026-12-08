// niri IPC（$NIRI_SOCKET，每行一個 JSON）。
// 一條連線送 "EventStream" 後持續接收事件，維護工作區與視窗狀態；另一條連線送動作請求。
// 事件格式見 niri v26.04 的 niri-ipc/src/lib.rs（enum Event）。
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // niri IPC 的 Workspace 物件（id、idx、output、is_active、is_focused、is_urgent…），依 idx 排序。
    property var workspaces: []
    // 目前聚焦的螢幕名稱（聚焦的工作區所在的螢幕）。
    readonly property string focusedOutput: workspaces.find(w => w.is_focused)?.output ?? ""
    // niri 的 overview 是否開著（OverviewOpenedOrClosed 事件）。
    property bool overviewOpen: false
    // niri IPC 的 Window 物件（id、app_id、title、workspace_id…）。
    property var windows: []
    // 有鍵盤焦點的視窗；焦點在 layer surface（啟動器、對話框）上時是 null。
    readonly property var focusedWindow: windows.find(w => w.is_focused) ?? null

    readonly property string socketPath: Quickshell.env("NIRI_SOCKET") ?? ""

    function focusWorkspace(id) {
        // 用 id 指定：CLI 的 focus-workspace 只能用「目前聚焦螢幕上的序號」，多螢幕時會切錯螢幕。
        send({ Action: { FocusWorkspace: { reference: { Id: id } } } });
    }

    function focusMonitor(output) {
        send({ Action: { FocusMonitor: { output: output } } });
    }

    function toggleOverview() {
        send({ Action: { ToggleOverview: {} } });
    }

    function focusWindow(id) {
        send({ Action: { FocusWindow: { id: id } } });
    }

    // 用 id 指定工作區：CLI 的序號是「視窗目前所在螢幕」上的序號。focus=false 時焦點留在原地。
    function moveWindowToWorkspace(windowId, workspaceId, focus) {
        send({ Action: { MoveWindowToWorkspace: { window_id: windowId, reference: { Id: workspaceId }, focus: focus } } });
    }

    // 邏輯像素；浮動視窗的左上角不動。
    function setWindowSize(id, width, height) {
        send({ Action: { SetWindowWidth: { id: id, change: { SetFixed: width } } } });
        send({ Action: { SetWindowHeight: { id: id, change: { SetFixed: height } } } });
    }

    // workspaces 已經更新之後才發出。
    signal workspaceActivated(int id, bool focused)
    // id 是 -1 表示焦點不在任何視窗上。windows 已經更新之後才發出。
    signal windowFocusChanged(int id)

    // 等待回覆的 callback；niri 依請求順序逐行回覆，所以用佇列一一對應（不需要回覆的放 null）。
    property var pendingReplies: []

    function send(request, onReply) {
        if (!requests.connected) {
            console.warn("niri: request socket not connected, dropped", JSON.stringify(request));
            return;
        }
        pendingReplies.push(onReply ?? null);
        requests.write(JSON.stringify(request) + "\n");
        requests.flush();
    }

    // 查詢資料：onReply 收到 Ok 的內容，例如 query("Layers", r => r.Layers)。
    function query(request, onReply) {
        send(request, reply => {
            if (reply.Ok !== undefined)
                onReply(reply.Ok);
        });
    }

    function handleEvent(line) {
        const msg = JSON.parse(line);
        if (msg.Err !== undefined) {
            console.warn("niri: event stream error", msg.Err);
        } else if (msg.WorkspacesChanged) {
            workspaces = msg.WorkspacesChanged.workspaces.sort((a, b) => a.idx - b.idx);
        } else if (msg.WorkspaceActivated) {
            const ev = msg.WorkspaceActivated;
            const output = workspaces.find(w => w.id === ev.id)?.output;
            // 同一個螢幕上只有一個 active；focused 則是全域唯一。
            // 整個陣列換成新的，綁定 workspaces 的畫面才會更新。
            workspaces = workspaces.map(w => Object.assign({}, w, {
                is_active: w.output === output ? w.id === ev.id : w.is_active,
                is_focused: ev.focused ? w.id === ev.id : w.is_focused
            }));
            workspaceActivated(ev.id, ev.focused);
        } else if (msg.WorkspaceUrgencyChanged) {
            const ev = msg.WorkspaceUrgencyChanged;
            workspaces = workspaces.map(w => w.id === ev.id ? Object.assign({}, w, { is_urgent: ev.urgent }) : w);
        } else if (msg.OverviewOpenedOrClosed) {
            overviewOpen = msg.OverviewOpenedOrClosed.is_open;
        } else if (msg.WindowsChanged) {
            windows = msg.WindowsChanged.windows;
        } else if (msg.WindowOpenedOrChanged) {
            const win = msg.WindowOpenedOrChanged.window;
            // 新開的視窗拿到焦點時，niri 只送這個事件（is_focused: true），不另外送 WindowFocusChanged：
            // 其他視窗要自己改成沒有焦點，也要自己發 windowFocusChanged。
            const gainedFocus = win.is_focused && !windows.some(w => w.id === win.id && w.is_focused);
            windows = windows.filter(w => w.id !== win.id)
                .map(w => win.is_focused && w.is_focused ? Object.assign({}, w, { is_focused: false }) : w)
                .concat([win]);
            if (gainedFocus)
                windowFocusChanged(win.id);
        } else if (msg.WindowClosed) {
            const id = msg.WindowClosed.id;
            windows = windows.filter(w => w.id !== id);
        } else if (msg.WindowLayoutsChanged) {
            // 大小、位置改變只送這個事件，不送 WindowOpenedOrChanged。changes 是 [id, layout] 的陣列。
            const layouts = new Map(msg.WindowLayoutsChanged.changes);
            windows = windows.map(w => layouts.has(w.id) ? Object.assign({}, w, { layout: layouts.get(w.id) }) : w);
        } else if (msg.WindowFocusChanged) {
            // id 是 null 表示鍵盤焦點不在任何視窗上（例如在 layer surface 上）。
            const id = msg.WindowFocusChanged.id;
            windows = windows.map(w => w.is_focused === (w.id === id) ? w
                : Object.assign({}, w, { is_focused: w.id === id }));
            windowFocusChanged(id ?? -1);
        }
        // 其他事件（鍵盤配置…）目前用不到。
    }

    Socket {
        id: events
        path: root.socketPath
        connected: true
        parser: SplitParser {
            onRead: line => root.handleEvent(line)
        }
        onConnectionStateChanged: {
            if (connected) {
                write('"EventStream"\n');
                flush();
            } else {
                retry.start();
            }
        }
        onError: retry.start()
    }

    Socket {
        id: requests
        path: root.socketPath
        connected: true
        parser: SplitParser {
            onRead: line => {
                const reply = JSON.parse(line);
                const callback = root.pendingReplies.shift();
                if (reply.Err !== undefined)
                    console.warn("niri: request failed", reply.Err);
                else if (callback)
                    callback(reply);
            }
        }
        onConnectionStateChanged: {
            if (!connected) {
                // 斷線時還沒收到的回覆不會來了，清掉以免之後對錯請求。
                root.pendingReplies = [];
                retry.start();
            }
        }
        onError: retry.start()
    }

    // QuickShell 的 Socket 斷線或連不上時不會自己重連（例如 niri 重啟），這裡每秒重試。
    Timer {
        id: retry
        interval: 1000
        onTriggered: {
            if (!events.connected) events.connected = true;
            if (!requests.connected) requests.connected = true;
        }
    }
}
