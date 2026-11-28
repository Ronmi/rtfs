// 桌布輪換（取代 swaybg＋niri 專案 scripts/wallpaper 的 daemon）：決定每個螢幕現在顯示哪張圖。
// 畫圖的是 WallpaperWindow（每個螢幕一個）；設定在 Config.appearance.wallpaper。沒設定圖片目錄時沒有圖，只有官方漸層色背景。
// 直立螢幕：圖依長寬比分成橫的、直的、接近正方形（兩邊都能用），直立螢幕只挑直圖、橫的只挑橫圖；
// 某個方向一張都沒有時才用全部的圖。螢幕轉向（AutoRotate）後圖不合就立刻換一張。
// IPC：qs ipc call wallpaper next|pause|resume|status（niri 專案的 wp 腳本呼叫這裡）。
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property var cfg: Config.appearance.wallpaper
    readonly property var dirs: cfg.dirs.map(d => String(d).replace(/^~(?=\/|$)/, Quickshell.env("HOME")))
    readonly property string order: oneOf(cfg.order, ["shuffle", "sequential"], "order")
    readonly property bool sameOnAll: oneOf(cfg.perOutput, ["different", "same"], "perOutput") === "same"
    // auto：圖跟螢幕方向一樣時裁切填滿，不一樣（某個方向沒有圖時才會發生）時用 blur。
    // blur：完整顯示，空白的地方用同一張圖放大模糊填滿。
    readonly property string fill: oneOf(cfg.fill, ["auto", "crop", "fit", "blur", "stretch"], "fill")
    // 不畫模糊背景的地方（鎖定畫面、模糊效果載入失敗）用的縮放方式；blur 跟 auto 都退回裁切。
    readonly property int fillMode: ({
            crop: Image.PreserveAspectCrop,
            fit: Image.PreserveAspectFit,
            stretch: Image.Stretch
        })[fill] ?? Image.PreserveAspectCrop
    readonly property string transition: oneOf(cfg.transition.type, ["fade", "slide", "wipe", "random", "none"],
        "transition.type")
    readonly property int duration: Math.max(0, cfg.transition.duration)

    // 螢幕名稱（connector，例如 eDP-1）→ 圖檔路徑。鎖定畫面也可以從這裡拿目前的圖。
    readonly property var images: JSON.parse(persist.images)
    readonly property bool paused: persist.paused
    // 有設定圖片目錄（主選單的桌布方塊只在這時出現）。
    readonly property bool available: dirs.length > 0

    // 熱重載時保留目前的圖、佇列和暫停狀態，不然每次存 QML 檔桌布就換一次。登出就清掉（跟原本的腳本一樣）。
    // 物件和陣列存成 JSON 字串：var 屬性裡的 JS 物件屬於舊的 QML 引擎，重載後會變成 undefined。
    PersistentProperties {
        id: persist
        reloadableId: "wallpaper"

        property string images: "{}"
        // 方向（landscape/portrait）→ 這一輪還沒用過的圖。
        property string queues: "{}"
        property bool paused: false
        // 圖片來源（目錄＋順序）；跟目前設定不同就重新掃描並立刻換圖。
        property string sourceKey: ""
    }

    // 目錄裡所有圖（掃描結果）；佇列用完時從這裡重新排一輪。
    property var pool: []
    // 圖檔路徑 → landscape/portrait/any（接近正方形或讀不到尺寸）。
    property var shapes: ({})
    // 方向 → 適合的圖；某個方向一張都沒有時是整個 pool。
    property var pools: ({
            landscape: [],
            portrait: []
        })
    property bool scanned: false
    // 掃描完成前就要換圖（剛啟動、改了目錄）時先記著。
    property bool changePending: false

    readonly property string sourceKey: JSON.stringify([dirs, order])
    onSourceKeyChanged: sourceChanged()
    readonly property bool configReady: Config.ready
    onConfigReadyChanged: sourceChanged()

    function sourceChanged() {
        if (!Config.ready)
            return;
        const changed = persist.sourceKey !== sourceKey;
        persist.sourceKey = sourceKey;
        if (changed) {
            persist.queues = "{}";
            changePending = true;
        }
        // 沒有目錄時不掃描（find 沒給路徑會掃目前目錄），清掉舊圖讓背景露出來。
        if (dirs.length === 0) {
            pool = [];
            scanned = true;
            changePending = false;
            persist.images = "{}";
            return;
        }
        scan();
    }

    function oneOf(value, allowed, name) {
        if (allowed.includes(value))
            return value;
        console.warn("Wallpaper: wallpaper." + name + " must be one of", allowed.join("/") + "; got", value);
        return allowed[0];
    }

    // 長寬比在這個範圍內的圖兩種方向都用：裁掉的部分不多。
    readonly property real squareMin: 0.8
    readonly property real squareMax: 1.25

    Process {
        id: scanner
        // 只看第一層；要讀每張圖的長寬（含 JPEG EXIF 旋轉），所以用腳本而不是 find。
        command: [Quickshell.shellDir + "/../scripts/rtfs-wallpaper-scan", ...root.dirs]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try {
                    list = JSON.parse(text);
                } catch (e) {
                    console.warn("Wallpaper: bad scan output:", e);
                }
                const shapes = {};
                for (const e of list) {
                    const r = e.w && e.h ? e.w / e.h : 1;
                    shapes[e.path] = r > root.squareMax ? "landscape" : r < root.squareMin ? "portrait" : "any";
                }
                const pool = list.map(e => e.path);
                const pick = shape => {
                    const fit = pool.filter(p => shapes[p] === shape || shapes[p] === "any");
                    return fit.length > 0 ? fit : pool;
                };
                root.shapes = shapes;
                root.pool = pool;
                root.pools = {
                    landscape: pick("landscape"),
                    portrait: pick("portrait")
                };
                root.scanned = true;
                if (root.pool.length === 0)
                    Config.notify(I18n.tr("桌布目錄裡沒有圖：%1", root.dirs.join(I18n.tr("、"))));
                if (root.changePending)
                    root.change();
                else
                    root.refresh();
            }
        }
    }

    function scan() {
        if (dirs.length > 0 && !scanner.running)
            scanner.running = true;
    }

    function screenShape(screen) {
        return screen.height > screen.width ? "portrait" : "landscape";
    }

    // 這張圖能不能放在這個方向的螢幕上（該方向沒有專用的圖時什麼都能放）。
    function fits(img, shape) {
        return pools[shape].includes(img);
    }

    // 要不要畫模糊背景（WallpaperWindow 用）。
    function blurred(img, shape) {
        return fill === "blur" || (fill === "auto" && shapes[img] !== undefined && shapes[img] !== "any"
                && shapes[img] !== shape);
    }

    // 從這個方向的佇列取下一張；佇列空了就從 pools 重新排一輪，並重新掃描（新加的圖下一輪出現）。
    function take(shape) {
        const queues = JSON.parse(persist.queues);
        let q = (queues[shape] ?? []).filter(img => fits(img, shape));
        if (q.length === 0) {
            q = pools[shape].slice();
            if (order === "shuffle")
                for (let i = q.length - 1; i > 0; i--) {
                    const j = Math.floor(Math.random() * (i + 1));
                    [q[i], q[j]] = [q[j], q[i]];
                }
            scan();
        }
        const img = q.shift() ?? "";
        queues[shape] = q;
        persist.queues = JSON.stringify(queues);
        return img;
    }

    // 所有螢幕都換一張；「所有螢幕同一張」時同方向的螢幕共用一張。
    function change() {
        if (!scanned || pool.length === 0) {
            changePending = true;
            return;
        }
        changePending = false;
        const imgs = {};
        const shared = {};
        for (const s of Quickshell.screens) {
            const shape = screenShape(s);
            if (!sameOnAll)
                imgs[s.name] = take(shape);
            else {
                if (!shared[shape])
                    shared[shape] = take(shape);
                imgs[s.name] = shared[shape];
            }
        }
        persist.images = JSON.stringify(imgs);
    }

    // 還沒有圖（剛啟動、新接上）或圖跟方向不合（轉向了）的螢幕換一張，其他螢幕不動。
    function refresh() {
        if (pool.length === 0)
            return;
        const imgs = JSON.parse(persist.images);
        const screens = Quickshell.screens;
        let changed = false;
        for (const s of screens) {
            const shape = screenShape(s);
            if (imgs[s.name] && fits(imgs[s.name], shape))
                continue;
            // 「所有螢幕同一張」時沿用同方向螢幕的圖。
            const other = sameOnAll ? screens.find(o => o !== s && screenShape(o) === shape && imgs[o.name]
                    && fits(imgs[o.name], shape)) : undefined;
            imgs[s.name] = other ? imgs[other.name] : take(shape);
            changed = true;
        }
        if (changed)
            persist.images = JSON.stringify(imgs);
    }

    // 螢幕名稱與方向；接上、拔掉、轉向都會改變它。
    readonly property string screenLayout: JSON.stringify(Quickshell.screens.map(s => [s.name, screenShape(s)]))
    onScreenLayoutChanged: refresh()

    Timer {
        id: timer
        interval: Math.max(10, root.cfg.interval) * 1000
        repeat: true
        running: root.cfg.rotate && !root.paused && Config.ready
        onTriggered: root.change()
    }

    // 立刻換圖，計時從頭開始；暫停中也可以用（跟原本的腳本一樣）。
    function next() {
        change();
        // restart() 會讓停著的計時器也開始跑，所以只在跑著時重設。
        if (timer.running)
            timer.restart();
    }
    function setPaused(value) {
        persist.paused = value;
    }

    IpcHandler {
        target: "wallpaper"

        // @ipc public: 每個螢幕換下一張桌布
        function next(): void {
            root.next();
        }
        // @ipc public: 暫停桌布輪播
        function pause(): void {
            root.setPaused(true);
        }
        // @ipc public: 繼續桌布輪播
        function resume(): void {
            root.setPaused(false);
        }
        // @ipc public: 桌布狀態，JSON：{"rotate": 是否自動輪換（設定值）, "paused": 是否暫停, "images": {螢幕名稱: 圖檔路徑}}
        function status(): string {
            return JSON.stringify({
                rotate: root.cfg.rotate,
                paused: root.paused,
                images: root.images
            });
        }
    }
}
