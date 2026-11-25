// 一個螢幕的桌布：Background layer 上的全螢幕視窗，圖由 Wallpaper.images 決定。
// namespace 跟 swaybg 一樣是 "wallpaper"，niri 的 layer-rule（place-within-backdrop，總覽裡也看得到）不用改。
// 兩層輪流使用：新圖載入完成後疊在舊圖上播過場，播完清掉舊圖釋放記憶體。
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property ShellScreen modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "wallpaper"
    color: "transparent"

    // 螢幕拔掉或轉向時 modelData 會先變成 null 才銷毀視窗，要擋一下。
    readonly property string source: Wallpaper.images[modelData?.name] ?? ""
    onSourceChanged: show(Wallpaper.transition)
    // 熱重載或螢幕剛接上時直接顯示，不播過場。
    Component.onCompleted: show("none")

    property Item front: layerA
    property Item back: layerB
    property string pendingType: ""
    property bool animating: false

    function show(type) {
        if (source === front.source)
            return;
        // 上一個過場還沒播完就直接跳到結尾。
        if (animating) {
            fade.stop();
            slide.stop();
            wipe.stop();
            if (animating)
                finish();
        }
        // 圖片目錄清空了：拿掉圖，露出漸層背景。
        if (source === "") {
            pendingType = "";
            front.source = "";
            back.source = "";
            return;
        }
        if (type === "random")
            type = ["fade", "slide", "wipe"][Math.floor(Math.random() * 3)];
        pendingType = Wallpaper.duration > 0 ? type : "none";
        back.reset();
        back.z = 1;
        front.z = 0;
        back.source = source;
    }

    // back 的圖載入完成（WallpaperLayer 呼叫）。
    function loaded(layer) {
        if (layer !== back || pendingType === "")
            return;
        const type = pendingType;
        pendingType = "";
        animating = true;
        if (type === "fade") {
            back.opacity = 0;
            fade.start();
        } else if (type === "slide") {
            back.x = width;
            slide.start();
        } else if (type === "wipe") {
            back.width = 0;
            wipe.start();
        } else {
            finish();
        }
    }

    function finish() {
        animating = false;
        const old = front;
        front = back;
        back = old;
        front.reset();
        back.source = "";
        back.reset();
    }

    readonly property string shape: height > width ? "portrait" : "landscape"

    component WallpaperLayer: Item {
        id: layer

        // 圖檔路徑（Wallpaper.images 裡的字串）。
        property string source: ""
        // 完整顯示＋模糊背景（Wallpaper.fill 是 blur，或 auto 而圖跟螢幕方向不同）。
        readonly property bool blur: source !== "" && Wallpaper.blurred(source, win.shape)
        // 模糊效果載入失敗（沒裝 qml6-module-qtquick-effects）時退回一般縮放方式。
        readonly property bool blurShown: blur && effect.status !== Loader.Error

        function reset() {
            x = 0;
            width = win.width;
            opacity = 1;
        }

        // 主圖跟模糊背景都好了才開始過場，不然背景會晚一點才冒出來。
        function checkReady() {
            if (img.status === Image.Ready && (!blurShown || backdrop.status === Image.Ready
                    || backdrop.status === Image.Error))
                win.loaded(layer);
        }
        onBlurShownChanged: checkReady()

        height: win.height
        width: win.width
        clip: true

        // 模糊背景的來源：縮小解碼就夠了，反正要模糊（也比較省）。本身不顯示，由 effect 畫。
        Image {
            id: backdrop
            width: win.width
            height: win.height
            visible: false
            source: layer.blurShown ? layer.source : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(Math.ceil(win.width / 8), Math.ceil(win.height / 8))
            autoTransform: true
            asynchronous: true
            cache: false
            onStatusChanged: layer.checkReady()
        }

        Loader {
            id: effect
            width: win.width
            height: win.height
            active: layer.blur
            source: "LockBlur.qml"
            onLoaded: item.source = backdrop
            onStatusChanged: if (status === Loader.Error)
                console.warn("Wallpaper: blur unavailable (qml6-module-qtquick-effects installed?), using",
                    Wallpaper.fill === "auto" ? "crop" : "fit")
        }

        Image {
            id: img
            // 寬高固定是整個螢幕，外層 Item 縮窄（wipe）時只是被裁掉，圖本身不變形。
            width: win.width
            height: win.height
            source: layer.source
            fillMode: layer.blurShown || Wallpaper.fill === "blur" ? Image.PreserveAspectFit : Wallpaper.fillMode
            // 原圖常是 4K 以上；照螢幕實際像素解碼，省記憶體。
            sourceSize: Qt.size(win.width * (win.modelData?.devicePixelRatio ?? 1),
                win.height * (win.modelData?.devicePixelRatio ?? 1))
            // 手機照片靠 EXIF 轉向；rtfs-wallpaper-scan 判斷直橫時也算了 EXIF，兩邊要一致。
            autoTransform: true
            asynchronous: true
            cache: false
            onStatusChanged: {
                if (status === Image.Ready)
                    layer.checkReady();
                else if (status === Image.Error) {
                    console.warn("Wallpaper: cannot load", source);
                    if (layer === win.back)
                        win.pendingType = "";
                }
            }
        }
    }

    // 沒設定圖片目錄（或第一張圖載入前）露出的背景：官方漸層色。
    Rectangle {
        anchors.fill: parent
        z: -1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Colors.officialFrom }
            GradientStop { position: 1; color: Colors.officialTo }
        }
    }

    WallpaperLayer {
        id: layerA
    }
    WallpaperLayer {
        id: layerB
    }

    NumberAnimation {
        id: fade
        target: win.back
        property: "opacity"
        from: 0
        to: 1
        duration: Wallpaper.duration
        easing.type: Easing.InOutQuad
        onFinished: if (win.animating) win.finish()
    }
    // 新圖從右邊推進來，舊圖同時被推出去。
    ParallelAnimation {
        id: slide
        onFinished: if (win.animating) win.finish()
        NumberAnimation {
            target: win.back
            property: "x"
            from: win.width
            to: 0
            duration: Wallpaper.duration
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: win.front
            property: "x"
            from: 0
            to: -win.width
            duration: Wallpaper.duration
            easing.type: Easing.OutCubic
        }
    }
    // 新圖從左到右蓋過舊圖。
    NumberAnimation {
        id: wipe
        target: win.back
        property: "width"
        from: 0
        to: win.width
        duration: Wallpaper.duration
        easing.type: Easing.InOutQuad
        onFinished: if (win.animating) win.finish()
    }
}
