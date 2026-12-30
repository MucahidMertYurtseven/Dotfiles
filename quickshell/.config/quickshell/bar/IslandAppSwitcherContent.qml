// ============================================================
// DYNAMIC ISLAND — UYGULAMA DEĞİŞTİRİCİ (kompakt, ikon-only)
// Varsayılan ada kapsülünün (32 px) içinde açılır; arka plan saf siyah,
// ikonların karo/panel/arka plan katmanı yoktur. Yalnızca logolar görünür.
// Kenar gölgesi yalnızca dıştan merkeze doğru koyulaşır.
// ============================================================
import QtQuick
import QtQuick.Window
import Quickshell
import qs.services

Item {
    id: root

    // Merkez logo 26 px; mip zincirinin 2. seviyesi tam bu fiziksel boyuta
    // denk gelsin diye kaynak 26 × DPR × 4 seçilir (1x'te 104, 1.25x'te 130).
    readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    readonly property int iconSourcePx: Math.round(26 * _dpr * 4)

    property Item theme: null
    property bool active: true

    // Dairesel animasyon sırasında tile'ların sessizce canonical konuma
    // atladığı karelerde slot animasyonlarını kilitlemek için.
    property bool snapping: false
    property real _wheelAccum: 0
    property double _wheelLast: 0

    // Klavye basılı tutma: OS auto-repeat'i yok sayılır; kendi zamanlayıcımız
    // adımları animasyonla senkron (180 ms animasyon, 210 ms adım) akıtır.
    property int _heldDir: 0
    readonly property bool holding: _heldDir !== 0

    readonly property int appCount: AppSwitcherService.appCount
    readonly property int radius: AppSwitcherService.visibleRadius
    readonly property int copiesPerSide: AppSwitcherService.copiesPerSide

    // Kademeli kenar gölgesi: yalnızca DIŞTAN MERKEZE doğru koyulaşır.
    // Genişlik animasyonu sırasında eşiklerin aniden değişmemesi için hedef
    // (oturumda donmuş) kapsül genişliğine göre seçilir; taşan kısım dış
    // kapsül tarafından zaten kırpılır.
    readonly property int edgeShadowWidth: AppSwitcherService.capsuleWidth >= 180 ? 56
        : (AppSwitcherService.capsuleWidth >= 140 ? 40
        : (AppSwitcherService.capsuleWidth >= 90 ? 20 : 10))

    // Açılışta ikonlar kapsül genişlerken yumuşakça belirsin; anlık pop-in
    // ve genişlik animasyonuyla çakışan sert görünüm olmasın.
    property real reveal: 0
    NumberAnimation {
        id: revealAnim
        target: root
        property: "reveal"
        from: 0
        to: 1
        duration: 280
        easing.type: Easing.OutCubic
    }
    // İkonlar açılışta merkezden yayılarak yerlerine oturur; kapsül genişliği
    // ile aynı 400 ms OutBack eğrisi kullanılır (ada yüzleriyle aynı morph).
    property real openSpread: 0
    NumberAnimation {
        id: openSpreadAnim
        target: root
        property: "openSpread"
        from: 0
        to: 1
        duration: 400
        easing.type: Easing.OutBack
        easing.overshoot: 0.92
    }
    // Kenar gölgesi gradyanının kapsül içindeki normalize yayılımı.
    readonly property real _edgeFrac: Math.max(0, Math.min(0.5,
        root.edgeShadowWidth / Math.max(1, root.width - 2)))

    signal closeRequested()

    focus: true

    // Tam sayı konumlar: x1=31, x2=57, x3=79. Durgun konumda logolar piksel
    // ızgarasına oturur; ölçek transformu yoktur (yalnızca gerçek width/height).
    function arcXFor(a) {
        if (a <= 1) return 31 * a
        if (a <= 2) return 31 + 26 * (a - 1)
        return 57 + 22 * (a - 2)
    }

    // Saf siyah zemin (mevcut ada kapsülünün 1 px kenarlığı dışarıda kalır).
    Rectangle {
        x: 1
        y: 1
        width: root.width - 2
        height: root.height - 2
        radius: height / 2
        color: "#000000"
        z: 0
    }

    // ---- dairesel logo sahnesi ------------------------------------
    Item {
        id: stage
        anchors.fill: parent

        Repeater {
            id: tiles
            // Dairesel sarma için her uygulamanın (2R+1) kopyası tutulur.
            model: AppSwitcherService.appCount * AppSwitcherService.slotCopyCount

            delegate: Item {
                id: tile

                readonly property int n: root.appCount
                readonly property int appIndex: n > 0 ? index % n : 0
                readonly property int copyIndex: n > 0
                    ? Math.floor(index / n) - root.copiesPerSide : 0
                readonly property int ringPos: appIndex + copyIndex * n
                readonly property var appData: (n > 0 && appIndex < AppSwitcherService.apps.length)
                    ? AppSwitcherService.apps[appIndex] : null
                readonly property bool validCopy: n > 0 && (n >= 3 || copyIndex === root.copiesPerSide)

                property real slot: {
                    if (!validCopy) return 100
                    if (n <= 1) return 0
                    if (n === 2) {
                        if (appIndex === 0)
                            return AppSwitcherService.selectedIndex === 0 ? 0 : -1
                        return AppSwitcherService.selectedIndex === 0 ? 1 : 0
                    }
                    return ringPos - AppSwitcherService.selectedPos
                }

                readonly property real a: Math.abs(slot)
                // Tam sayı logo boyutları: 26 → 22 → 18 → 14 px. Scale/3B
                // rotasyon transformu yok; yan logolar da keskin kalır.
                readonly property real logoSize: Math.max(6, 26 - 4 * a)
                readonly property real arcX: root.arcXFor(a)
                readonly property bool selected: validCopy
                    && appIndex === AppSwitcherService.selectedIndex
                // Kapsül dışına taşma koruması: sabit konumda (a ≤ R) tüm
                // ikonlar yuvarlak kapsülün içindedir; kayarken R..R+0.18
                // aralığında kenara yaklaşan giren/çıkan kopya, yuvarlak
                // köşenin dışına çıkmadan önce sönümlenir. Böylece kapsül
                // dışında yarım ikon görünmez (rounded clip ile aynı etki,
                // layer/mask maliyeti olmadan).
                readonly property real edgeFade: {
                    var r = root.radius
                    if (a <= r) return 1
                    var t = (a - r) / 0.18
                    if (t >= 1) return 0
                    return 1 - t * t * (3 - 2 * t)
                }

                width: logoSize
                height: logoSize
                x: root.width / 2
                    + (slot < 0 ? -arcX * root.openSpread : arcX * root.openSpread)
                    - width / 2
                y: root.height / 2 - height / 2
                z: 20 - a
                opacity: validCopy ? root.reveal * edgeFade : 0
                visible: validCopy && a < root.radius + 0.18 && opacity > 0.001

                Behavior on slot {
                    enabled: !root.snapping
                    NumberAnimation {
                        // Klavye ve tekerlek aynı yumuşak yayı kullanır; basılı
                        // tutarken adımlar animasyon bitmeden üst üste biner.
                        duration: 300
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.04
                    }
                }

                // Çıplak uygulama logosu: karo, zemin, kenarlık, gölge yok.
                Image {
                    id: iconImage
                    anchors.fill: parent
                    source: tile.iconSource()
                    sourceSize: Qt.size(root.iconSourcePx, root.iconSourcePx)
                    asynchronous: true
                    smooth: true
                    antialiasing: true
                    mipmap: true
                    fillMode: Image.PreserveAspectFit
                    visible: status === Image.Ready
                }

                // Yalnızca ikon hiç yüklenemezse: metinsiz yedek glif.
                Item {
                    anchors.centerIn: parent
                    width: 9
                    height: 9
                    visible: iconImage.status !== Image.Ready
                    opacity: 0.55
                    Rectangle { x: 0; y: 0; width: 3; height: 3; radius: 1; color: "#D4D4D4" }
                    Rectangle { x: 6; y: 0; width: 3; height: 3; radius: 1; color: "#D4D4D4" }
                    Rectangle { x: 0; y: 6; width: 3; height: 3; radius: 1; color: "#D4D4D4" }
                    Rectangle { x: 6; y: 6; width: 3; height: 3; radius: 1; color: "#D4D4D4" }
                }

                function iconSource() {
                    if (!appData) return ""
                    // 1) Rust'ın çözdüğü yüksek çözünürlüklü gerçek dosya
                    //    (SVG / büyük PNG): doğrudan yükle, image://icon
                    //    sağlayıcısının rasterleştirmesini atla.
                    var hd = root._resolveIconValue(String(appData.iconFallback || ""))
                    if (hd !== "") return hd
                    var source = root._resolveIconValue(String(appData.icon || ""))
                    if (source !== "") return source
                    var cls = String(appData.wmClass || "")
                    if (cls !== "") {
                        var byClass = String(Quickshell.iconPath(cls, true) || "")
                        if (byClass !== "") return byClass
                    }
                    return String(Quickshell.iconPath("application-x-executable", true) || "")
                }

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    enabled: tile.visible && tile.validCopy
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (tile.selected) {
                            root._stopHold()
                            root._commit()
                        } else {
                            AppSwitcherService.selectIndex(tile.appIndex)
                            snapTimer.restart()
                        }
                    }
                }
            }
        }
    }

    // ---- kademeli kenar gölgesi (yalnızca dıştan → merkeze) ----------
    // 7 duraklı, dıştan merkeze doğru azalan yoğunluk; merkezden dışa
    // doğru gölge yoktur. Kenar 0.88, merkeze yakın uçta 0.
    // Tek bir yuvarlatılmış Rectangle kullanılır: gradyan kapsülün yuvarlak
    // köşeleriyle kırpılır. Önceden iki ayrı dikdörtgen gölge katmanı
    // yuvarlak köşelerin dışına taşıp arka planda siyah kare bant/titreme
    // oluşturuyordu.
    Rectangle {
        x: 1
        y: 1
        width: Math.max(0, root.width - 2)
        height: Math.max(0, root.height - 2)
        radius: height / 2
        antialiasing: true
        z: 50
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.88) }
            GradientStop { position: root._edgeFrac * 0.10; color: Qt.rgba(0, 0, 0, 0.68) }
            GradientStop { position: root._edgeFrac * 0.24; color: Qt.rgba(0, 0, 0, 0.46) }
            GradientStop { position: root._edgeFrac * 0.42; color: Qt.rgba(0, 0, 0, 0.24) }
            GradientStop { position: root._edgeFrac * 0.60; color: Qt.rgba(0, 0, 0, 0.10) }
            GradientStop { position: root._edgeFrac * 0.80; color: Qt.rgba(0, 0, 0, 0.03) }
            GradientStop { position: root._edgeFrac; color: Qt.rgba(0, 0, 0, 0.0) }
            GradientStop { position: 1.0 - root._edgeFrac; color: Qt.rgba(0, 0, 0, 0.0) }
            GradientStop { position: 1.0 - root._edgeFrac * 0.80; color: Qt.rgba(0, 0, 0, 0.03) }
            GradientStop { position: 1.0 - root._edgeFrac * 0.60; color: Qt.rgba(0, 0, 0, 0.10) }
            GradientStop { position: 1.0 - root._edgeFrac * 0.42; color: Qt.rgba(0, 0, 0, 0.24) }
            GradientStop { position: 1.0 - root._edgeFrac * 0.24; color: Qt.rgba(0, 0, 0, 0.46) }
            GradientStop { position: 1.0 - root._edgeFrac * 0.10; color: Qt.rgba(0, 0, 0, 0.68) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.88) }
        }
    }

    // ---- fare tekerleği (yalnızca switcher açıkken) -----------------
    WheelHandler {
        id: wheelHandler
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        blocking: true
        onWheel: (event) => {
            var angle = event.angleDelta ? event.angleDelta.y : 0
            var pixel = event.pixelDelta ? event.pixelDelta.y : 0
            var dy = angle !== 0 ? angle : pixel * 2
            if (dy === 0)
                return
            root._wheelAccum += dy
            var threshold = angle !== 0 ? 50 : 36
            var now = Date.now()
            if (now - root._wheelLast >= 70) {
                if (root._wheelAccum <= -threshold) {
                    root._wheelAccum = 0
                    root._wheelLast = now
                    root._step(1)          // tekerlek aşağı = sonraki
                } else if (root._wheelAccum >= threshold) {
                    root._wheelAccum = 0
                    root._wheelLast = now
                    root._step(-1)         // tekerlek yukarı = önceki
                }
            }
            event.accepted = true
        }
    }

    function _dirForKey(key) {
        if (key === Qt.Key_Left || key === Qt.Key_Up || key === Qt.Key_H)
            return -1
        if (key === Qt.Key_Right || key === Qt.Key_Down || key === Qt.Key_L)
            return 1
        return 0
    }

    // Tuş işleme tek yerde: hem içerik aktifken (Keys aşağıda) hem de odak
    // DynamicIsland kökünde kaldığında (fallback) bu fonksiyon çağrılır.
    function handleKey(key, autoRepeat) {
        if (key === Qt.Key_Escape) {
            if (!autoRepeat) {
                root._stopHold()
                root.closeRequested()
            }
            return true
        }
        if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            if (!autoRepeat) {
                root._stopHold()
                root._commit()
            }
            return true
        }
        var dir = root._dirForKey(key)
        if (dir === 0)
            return false
        if (!autoRepeat) {
            snapTimer.stop()
            root._heldDir = dir
            root._step(dir)
            repeatTimer.restart()
        }
        return true
    }

    function releaseKey(key, autoRepeat) {
        if (root._dirForKey(key) === 0)
            return false
        if (!autoRepeat)
            root._stopHold()
        return true
    }

    Keys.onPressed: (event) => {
        if (root.handleKey(event.key, event.isAutoRepeat))
            event.accepted = true
    }

    Keys.onReleased: (event) => {
        if (root.releaseKey(event.key, event.isAutoRepeat))
            event.accepted = true
    }

    onActiveFocusChanged: if (!activeFocus) root._stopHold()

    function _resolveIconValue(value) {
        var v = String(value || "").trim()
        if (v === "") return ""
        if (v.indexOf("file://") === 0 || v.indexOf("image://") === 0) return v
        if (v.charAt(0) === "/") return "file://" + v
        return String(Quickshell.iconPath(v, true) || "")
    }

    function _step(delta) {
        if (AppSwitcherService.appCount <= 1) return
        AppSwitcherService.move(delta)
        // Tekerlek/tık adımında 340 ms boşta kalınca canonical'a dönülür;
        // basılı tutarken (klavye) animasyonlar üst üste akar, snap yalnızca
        // tuş bırakıldıktan sonra _stopHold içinde zamanlanır.
        if (!root.holding)
            snapTimer.restart()
    }

    function _stopHold() {
        if (root._heldDir === 0) return
        root._heldDir = 0
        repeatTimer.stop()
        snapTimer.restart()
    }

    function _commit() {
        if (AppSwitcherService.selectedIndex < 0) return
        AppSwitcherService.activateSelected()
        root.closeRequested()
    }

    function grabFocus() {
        if (root.active && root.visible)
            root.forceActiveFocus()
    }

    // Basılı tutarken tekerlek gibi akıcı akış: 100 ms'de bir adım, 300 ms
    // OutBack animasyonu bitmeden yeniden hedeflenir. Basışta tekrarlar
    // başlamadan önce canonical snap yapılmaz; tuş bırakılınca 340 ms'lik
    // snapTimer animasyonun oturmasını bekleyip sessizce canonical'a döner.
    Timer {
        id: repeatTimer
        interval: 100
        repeat: true
        onTriggered: {
            if (root._heldDir !== 0)
                root._step(root._heldDir)
        }
    }

    Timer {
        id: snapTimer
        interval: 340
        repeat: false
        onTriggered: {
            if (AppSwitcherService.appCount <= 0) return
            if (AppSwitcherService.selectedPos === AppSwitcherService.selectedIndex) return
            root.snapping = true
            AppSwitcherService.normalizePosition()
            Qt.callLater(function() { root.snapping = false })
        }
    }

    Connections {
        target: AppSwitcherService
        function onPositionWillReset() {
            root.snapping = true
            snapTimer.stop()
            Qt.callLater(function() { root.snapping = false })
        }
        function onExternalFocusChanged() {
            // Başka pencereye geçildi / aktif pencere kapandı: switcher açık
            // kalmasın, odak yeni pencerede kalsın.
            root._stopHold()
            root.closeRequested()
        }
        function onAppCountChanged() {
            snapTimer.stop()
            if (AppSwitcherService.sessionOpen && AppSwitcherService.appCount === 0) {
                Qt.callLater(function() {
                    if (AppSwitcherService.sessionOpen && AppSwitcherService.appCount === 0)
                        root.closeRequested()
                })
            }
        }
    }

    Component.onCompleted: {
        AppSwitcherService.begin()
        revealAnim.restart()
        openSpreadAnim.restart()
        grabFocus()
        Qt.callLater(grabFocus)
    }

    Component.onDestruction: {
        repeatTimer.stop()
        snapTimer.stop()
        // Başka bir popup açılmadıysa (gerçek kapanış) aktif pencereye klavye
        // odağını geri ver; ada katmanı kapanırken odak barda kalmasın.
        AppSwitcherService.end(AppState.activePopup === "")
    }
}
