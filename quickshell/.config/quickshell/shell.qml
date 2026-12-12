// ============================================================
// ANA GİRİŞ DOSYASI (ShellRoot)
// Tüm bar, popup, toast ve OSD bileşenlerini yönetir.
// Quickshell oturum başlatıldığında bu dosya çalıştırılır.
// ============================================================
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts
import "./bar"
import "./popups"
import qs.services
import qs.components

ShellRoot {
    id: root

    // Canlı tema — JSON dosyası değişince güncellenir, reload olmaz
    Item {
        id: liveTheme

        property color bgDark:      "#242424"
        Behavior on bgDark      { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color bgBar:       "#40242424"
        Behavior on bgBar       { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color bgPopup:     "#2e2e2e"
        Behavior on bgPopup     { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color bgPopupBlur: "#99242424"
        Behavior on bgPopupBlur { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color text:        "#c5c5c5"
        Behavior on text        { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color textBright:  "#f7f7f7"
        Behavior on textBright  { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color textMuted:   "#808080"
        Behavior on textMuted   { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color border:      "#66343434"
        Behavior on border      { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color hover:       "#626262"
        Behavior on hover       { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color active:      "#b0b0b0"
        Behavior on active      { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color activeText:  "#272727"
        Behavior on activeText  { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color empty:       "#434343"
        Behavior on empty       { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color warn:        "#f38ba8"
        Behavior on warn        { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }
        property color green:       "#4ade80"
        Behavior on green       { ColorAnimation { duration: 1200; easing.type: Easing.OutQuart } }

        readonly property color base:     liveTheme.bgDark
        readonly property color mantle:   liveTheme.bgPopup
        readonly property color surface1: liveTheme.empty
        readonly property color surface2: liveTheme.hover

        readonly property int barHeight:    50
        readonly property int moduleRadius: 8
        readonly property int moduleHeight: 16
        readonly property int popupRadius:  12
        readonly property int popupPad:     12
        readonly property int popupWidth:   320

        readonly property string fontFamily: "Inter"

        Component.onCompleted: {
            var comp = Qt.createComponent("./bar/Theme.qml")
            if (comp.status === Component.Ready) {
                var t = comp.createObject(null)
                liveTheme.bgDark      = t.bgDark
                liveTheme.bgBar       = t.bgBar
                liveTheme.bgPopup     = t.bgPopup
                liveTheme.bgPopupBlur = t.bgPopupBlur
                liveTheme.text        = t.text
                liveTheme.textBright  = t.textBright
                liveTheme.textMuted   = t.textMuted
                liveTheme.border      = t.border
                liveTheme.hover       = t.hover
                liveTheme.active      = t.active
                liveTheme.empty       = t.empty
                liveTheme.activeText  = t.activeText
                liveTheme.warn        = t.warn
                liveTheme.green       = t.green
                t.destroy()
            }
            // Başlangıçta her zaman en güncel JSON temasını oku
            themeFile.reload()
        }

        property int revision: 0
    }

    // qs-core input modülünden gelen dış tıklama/ESC kapatma olayı
    CoreClient {
        id: coreClient
        onMessage: function(topic, data) {
            if (topic !== "popup" || !data || data.action !== "close") return
            root.closeIfPopup(String(data.type || ""), String(data.screen || ""))
        }
    }

    // Tema JSON dosyasını izle — qs-core theme modülü bu dosyayı yazar
    // inotifywait ile event-driven izleme: dosya değişince anında (≤10ms) tetiklenir,
    // polling yok, CPU yükü sıfır.
    property string _lastThemeJson: ""
    property bool _preloadedWallpaper: false
    Timer {
        running: true
        interval: 4000
        onTriggered: root._preloadedWallpaper = true
    }

    // Tema JSON dosyasını izle — qs-core theme modülü bu dosyayı yazar.
    // FileView inotify'ı kendi içinde kullanır; ayrı bir süreç/process yok.
    FileView {
        id: themeFile
        path: "/tmp/qs_theme.json"
        preload: true
        watchChanges: true
        onFileChanged: reload()
        onTextChanged: root.applyThemeJson(text())
        onLoadFailed: function(error) {
            // İlk açılışta dosya henüz oluşmamış olabilir; sessizce bekle
        }
    }

    function applyThemeJson(raw) {
        raw = String(raw || "").trim()
        if (!raw || raw === root._lastThemeJson) return
        root._lastThemeJson = raw
        try {
            var p = JSON.parse(raw)
            var changed = 0
            if (p.bgDark      !== undefined) { liveTheme.bgDark      = p.bgDark;      changed++ }
            if (p.bgBar       !== undefined) { liveTheme.bgBar       = p.bgBar;       changed++ }
            if (p.bgPopup     !== undefined) { liveTheme.bgPopup     = p.bgPopup;     changed++ }
            if (p.bgPopupBlur !== undefined) { liveTheme.bgPopupBlur = p.bgPopupBlur; changed++ }
            if (p.text        !== undefined) { liveTheme.text        = p.text;        changed++ }
            if (p.textBright  !== undefined) { liveTheme.textBright  = p.textBright;  changed++ }
            if (p.textMuted   !== undefined) { liveTheme.textMuted   = p.textMuted;   changed++ }
            if (p.border      !== undefined) { liveTheme.border      = p.border;      changed++ }
            if (p.hover       !== undefined) { liveTheme.hover       = p.hover;       changed++ }
            if (p.active      !== undefined) { liveTheme.active      = p.active;      changed++ }
            if (p.activeText  !== undefined) { liveTheme.activeText  = p.activeText;  changed++ }
            if (p.empty       !== undefined) { liveTheme.empty       = p.empty;       changed++ }
            if (p.warn        !== undefined) { liveTheme.warn        = p.warn;        changed++ }
            if (p.green       !== undefined) { liveTheme.green       = p.green;       changed++ }
            liveTheme.revision++
            console.log("Theme updated (FileView):", changed, "props, rev:", liveTheme.revision)
        } catch (e) {
            console.log("Theme parse error:", String(e))
        }
    }

    // Hibrit cam tema — büyük yüzeyler sabit #0A0A0C bandında kalır;
    // active/border/hover vurguları duvar kağıdından canlı gelir.
    // Böylece vurgu değişirken beyaz metin kontrastı korunur.
    Item {
        id: glassTheme
        visible: false

        function _mix(c, amount) {
            var base = 0.07
            return Qt.rgba(base + (c.r - base) * amount,
                           base + (c.g - base) * amount,
                           base + (c.b - base) * amount, 1.0)
        }

        readonly property color bgDark: "#0A0A0C"
        readonly property color bgBar: "#D90A0A0C"
        readonly property color bgPopup: "#121216"
        readonly property color bgPopupBlur: "#E60A0A0C"
        readonly property color text: "#E8E8EC"
        readonly property color textBright: "#FFFFFF"
        readonly property color textMuted: "#9A9AA4"
        readonly property color border: Qt.rgba(liveTheme.active.r,
                                                liveTheme.active.g,
                                                liveTheme.active.b, 0.30)
        readonly property color hover: _mix(liveTheme.active, 0.22)
        readonly property color active: liveTheme.active
        readonly property color activeText: "#08080A"
        readonly property color empty: _mix(liveTheme.active, 0.12)
        readonly property color warn: liveTheme.warn
        readonly property color green: liveTheme.green
        readonly property color base: bgDark
        readonly property color mantle: bgPopup
        readonly property color surface1: empty
        readonly property color surface2: hover
        readonly property int barHeight: 50
        readonly property int moduleRadius: 8
        readonly property int moduleHeight: 16
        readonly property int popupRadius: 20
        readonly property int popupPad: 14
        readonly property int popupWidth: 320
        readonly property string fontFamily: liveTheme.fontFamily
    }

    // Aktif popup'ı kapat (AppState üzerinden)
    function closeIfPopup(name, screen) {
        if (AppState.activePopup === name
            && (!screen || AppState.popupScreen === screen))
            root.closeActivePopup()
    }

    function closeActivePopup() {
        if (AppState.activePopup !== "")
            console.log("POPUP_CLOSE", AppState.activePopup)
        if (AppState.activePopup !== "") {
            AppState.lastClosedPopup = AppState.activePopup
            AppState.lastClosedAt = Date.now()
        }
        AppState.activePopup = ""
    }

    // Popup aç/kapat — aynı isme tekrar tıklanırsa kapat.
    // screenName verilmezse odaklı monitörde açılır.
    function openPopup(name, screenName) {
        var target = screenName
        if (!target)
            target = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        if (!target && Quickshell.screens.length > 0)
            target = Quickshell.screens[0].name
        if (AppState.activePopup === name && AppState.popupScreen === target) {
            AppState.activePopup = ""
            return
        }
        // Dış tıklamayla yeni kapandıysa, aynı tıklamanın bar üzerinde
        // popup'ı yeniden açmasını engelle (kapat → anında açılma yarışı).
        if (name === AppState.lastClosedPopup && (Date.now() - AppState.lastClosedAt) < 300) {
            AppState.lastClosedPopup = ""
            return
        }
        AppState.popupScreen = target
        console.log("POPUP_OPEN", name)
        AppState.popupOpenedAt = Date.now()
        AppState.activePopup = name
    }

    function controlCenterHeightFor(tab) {
        switch (tab) {
            case "wifi": return 132 + Math.min(4, NetworkService.wifiNetworksSorted.length) * 42
            case "bluetooth": return 132 + Math.min(4, NetworkService.btDevicesSorted.length) * 42
            case "volume": return 250
            case "brightness": return 208
            case "battery": return 248
            case "notifications": return 100 + Math.min(4, notifModel.count) * 52
            case "power": return 240
        }
        return 340
    }

    function openControlCenter(tab, screenName) {
        var key = tab || "wifi"
        AppState.controlCenterTab = key
        AppState.controlCenterHeight = controlCenterHeightFor(key)
        var target = screenName
        if (!target)
            target = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        if (AppState.activePopup === "controlcenter" && AppState.popupScreen === target)
            return
        root.openPopup("controlcenter", target)
    }

    // IPC: Hyprland bind'ları /tmp dosyası yerine buradan tetikler
    IpcHandler {
        target: "shell"
        function toggleLauncher(): void { root.openPopup("launcher") }
        function toggleWallpaper(): void { root.openPopup("wallpaper") }
        function toggleClipboard(): void { root.openPopup("clipboard") }
        function close(): void { root.closeActivePopup() }
        function closeIf(name: string, screen: string): void {
            root.closeIfPopup(name, screen)
        }
        function popup(name: string): void { root.openPopup(name) }
        function popupOn(name: string, screen: string): void { root.openPopup(name, screen) }
        function controlCenter(tab: string): void { root.openControlCenter(tab, "") }
        function controlCenterTab(tab: string): void {
            AppState.controlCenterTab = tab
            AppState.controlCenterHeight = root.controlCenterHeightFor(tab)
        }
    }

    // Klavye düzeni OSD'si: sadece bizim tetiklediğimiz değişimlerde göster.
    // Bluetooth cihazı bağlanınca gelen activelayout event'leri OSD açmaz.
    property bool _layoutOsdArmed: false
    Timer {
        id: layoutArmTimer
        interval: 1500
        repeat: false
        onTriggered: root._layoutOsdArmed = false
    }
    IpcHandler {
        target: "layout"
        function next(): void {
            root._layoutOsdArmed = true
            layoutArmTimer.restart()
            Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"])
        }
    }

    IpcHandler {
        target: "brightness"
        function up(): void { BrightnessService.step(0.05) }
        function down(): void { BrightnessService.step(-0.05) }
    }

    // Her popup tipi için genişlik döndür
    function popupWidth(type, scr) {
        if (!type) return 1
        switch (type) {
            case "calendar": return 520
            case "notifications": return 320
            case "wifi": return 320
            case "bluetooth": return 320
            case "volume": return 320
            case "brightness": return 320
            case "battery": return 320
            case "power": return 320
            case "controlcenter": return 360
            case "island-media": return 520
            case "launcher": return 420
            case "clipboard": return 600
            case "wallpaper": return (scr ? scr.width : Screen.width) * 0.60
            default: return 1
        }
    }
    // Her popup tipi için yükseklik döndür
    function popupHeight(type, scr) {
        if (!type) return 1
        switch (type) {
            case "calendar": return 300
            case "notifications": return 260
            case "wifi": return Math.min(420, 240 + Math.min(4, NetworkService.wifiNetworks.length) * 46)
            case "bluetooth": return Math.min(420, 220 + Math.min(4, NetworkService.btDevices.length) * 46)
            case "volume": return 470
            case "brightness": return 300
            case "battery": return 440
            case "power": return 225
            case "controlcenter": return AppState.controlCenterHeight
            case "island-media": return 300
            case "launcher": return 460
            case "clipboard": return 430
            case "wallpaper": return (scr ? scr.height : Screen.height) * 0.50
            default: return 1
        }
    }

    // ============================================================
    // BİLDİRİM YÖNETİMİ (ListModel tabanlı)
    // ============================================================

    // Bildirim listesi — ListModel kullanarak Repeater ile uyumlu
    ListModel { id: notifModel }

    // Tek bir bildirimi kaldır
    function _dismissNotif(id) {
        for (var i = 0; i < notifModel.count; i++) {
            if (notifModel.get(i).id === id) {
                var item = notifModel.get(i)
                if (item.ref) {
                    try { item.ref.dismiss() } catch (e) {} // hata yut
                }
                notifModel.remove(i)
                break
            }
        }
    }

    // Tüm bildirimleri temizle
    function _clearAllNotifs() {
        for (var i = notifModel.count - 1; i >= 0; i--) {
            var item = notifModel.get(i)
            if (item.ref) {
                try { item.ref.dismiss() } catch (e) {}
            }
        }
        notifModel.clear()
    }

    // NotificationServer — DBus üzerinden gelen bildirimleri yönetir
    NotificationServer {
        id: notifSvc
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        actionsSupported: true
        actionIconsSupported: true
        imageSupported: true

        // Yeni bildirim geldiğinde
        onNotification: function(notification) {
            notification.tracked = true

            // ListModel'e en başa ekle (en yeni en üstte)
            notifModel.insert(0, {
                id: notification.id,
                summary: notification.summary || "",
                body: notification.body || "",
                urgency: notification.urgency || 0,
                appName: notification.appName || "",
                appIcon: notification.appIcon || "",
                image: notification.image || "",
                ref: notification
            })

            // Bildirim kapatıldığında geçmişe ekle
            notification.closed.connect(function(reason) {
                var h = notifHistory.slice()
                h.unshift({
                    summary: notification.summary || "",
                    body: notification.body || "",
                    urgency: notification.urgency || 0
                })
                if (h.length > 20) h = h.slice(0, 20)
                notifHistory = h
            })

            // Rahatsız etmeyin açıksa direkt kapat, değilse toast göster
            if (AppState.dndEnabled) {
                notification.dismiss()
            } else {
                root._addToast({
                    toastId: notification.id,
                    summary: notification.summary || "",
                    body: notification.body || "",
                    urgency: notification.urgency || 0
                })
            }
        }

        // Geçmiş bildirimler (son 20)
        property var notifHistory: []

        // Takip edilen bildirim değiştiğinde AppState'i güncelle
        onTrackedNotificationsChanged: {
            AppState.hasNotifs = trackedNotifications.length > 0
        }
    }

    // ============================================================
    // TOAST (KISA SÜRELİ BİLDİRİM PENECERESİ) YÖNETİMİ
    // ============================================================
    ListModel { id: toastModel }

    // Toast kuyruğuna yeni bildirim ekle
    function _addToast(data) {
        AppState.toastScreen = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        toastModel.insert(0, data)
    }

    // Toast'u kaldır (id ile)
    function _dismissToast(toastId) {
        for (var i = 0; i < toastModel.count; i++) {
            if (toastModel.get(i).toastId === toastId) {
                toastModel.remove(i)
                break
            }
        }
    }

    // ============================================================
    // BAR (ÜST PANEL) — her ekran için ayrı
    // ============================================================
    Variants { model: Quickshell.screens;
        PanelWindow {
            property var modelData; screen: modelData
            property var hyprMonitor: {
                var list = Hyprland.monitors.values
                for (var i = 0; i < list.length; i++) {
                    if (list[i].name === modelData.name)
                        return list[i]
                }
                return null
            }
            // Tam ekran pencere varken bar otomatik gizlenir
            visible: !(hyprMonitor && hyprMonitor.activeWorkspace && hyprMonitor.activeWorkspace.hasFullscreen)
            anchors.top: true; anchors.left: true; anchors.right: true
            margins.top: 2; margins.left: 15; margins.right: 15
            implicitHeight: 44; color: "transparent"
            WlrLayershell.namespace: "quickshell:bar"
            WlrLayershell.layer: WlrLayer.Top

            Item {
                anchors.fill: parent

                // Üstte ince ışık — tüm popup'lara ortak cam hissi
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    height: 1
                    radius: 1
                    color: Qt.rgba(1, 1, 1, 0.06)
                    z: 300
                }

                // ESC tuşu ile popup kapatma
                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        root.closeActivePopup()
                        event.accepted = true
                    }
                }

                // Boş alana tıklayınca popup kapat
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.closeActivePopup()
                }

                // Sol bölüm: Çalışma alanları + sistem kaynakları
                Row {
                    id: leftSection
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    WorkspaceIndicator { theme: glassTheme; monitor: hyprMonitor }
                    SysResourceWidget { theme: glassTheme }
                }

                // Orta bölüm: dinamik ada ayrı bir overlay penceresinde
                // (aşağıdaki "DİNAMİK ADA KATMANI" bölümüne bakın)

                // Sağ bölüm: Bildirim, Ağ, Ses/Pil, Güç
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    RightCapsuleWidget {
                        theme: glassTheme
                        onNotifyClicked: root.openControlCenter("notifications", modelData.name)
                        onWifiClicked: root.openControlCenter("wifi", modelData.name)
                        onBluetoothClicked: root.openControlCenter("bluetooth", modelData.name)
                        onBatteryClicked: root.openControlCenter("battery", modelData.name)
                        onBrightnessClicked: root.openControlCenter("brightness", modelData.name)
                        onVolumeClicked: root.openControlCenter("volume", modelData.name)
                        onPowerClicked: root.openControlCenter("power", modelData.name)
                    }
                }
            }
        }
    }

    // ============================================================
    // DİNAMİK ADA KATMANI — tek morphing kapsül
    // Barın ortasında durur; genişleyince takvim / medya / arama
    // aynı kapsülün içinden aşağı doğru açılır.
    // ============================================================
    Variants { model: Quickshell.screens;
        PanelWindow {
            id: islandWindow
            property var modelData; screen: modelData
            readonly property var hyprMonitor: {
                var list = Hyprland.monitors.values
                for (var i = 0; i < list.length; i++)
                    if (list[i].name === modelData.name) return list[i]
                return null
            }
            readonly property real _maxW: Math.min(1400, modelData.width - 2)
            readonly property real _maxH: Math.min(640, modelData.height - 16)

            visible: !(hyprMonitor && hyprMonitor.activeWorkspace && hyprMonitor.activeWorkspace.hasFullscreen)
            // Bar'ın exclusive zone'u (44 px) bu pencereyi aşağı iter;
            // negatif margin ile yüzeyi ekranın en üstüne geri çekiyoruz.
            anchors.top: true; anchors.left: true
            margins.top: -44
            margins.left: Math.max(0, Math.round((modelData.width - _maxW) / 2))
            implicitWidth: _maxW
            implicitHeight: _maxH
            exclusiveZone: 0
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickshell:island"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: {
                if (!island.expanded) return WlrKeyboardFocus.None
                // Yazı gereken yüzler klavyeyi alır; pasif yüzler almaz
                if (island.activeName === "launcher" || island.activeName === "calendar")
                    return WlrKeyboardFocus.Exclusive
                return WlrKeyboardFocus.None
            }

            // Giriş yalnızca ada dikdörtgeninde; dışı tıklamayı geçirir
            mask: Region {
                x: Math.round(island.x)
                y: Math.round(island.y)
                width: Math.round(island.width)
                height: Math.round(island.height)
                radius: Math.round(island.cornerRadius)
                shape: RegionShape.Rect
            }

            DynamicIsland {
                id: island
                theme: glassTheme
                screenName: modelData.name
                isPopupScreen: AppState.popupScreen === modelData.name
                maxWidth: islandWindow._maxW
                maxHeight: islandWindow._maxH
                anchors.top: parent.top
                anchors.topMargin: 6
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: island.anchorShift
                onClockClicked: root.openPopup("calendar", modelData.name)
                onMediaClicked: root.openPopup("island-media", modelData.name)
                onWeatherClicked: root.openPopup("island-weather", modelData.name)
                onCloseRequested: root.closeActivePopup()
            }

            Shortcut {
                sequence: "Escape"
                enabled: island.expanded && !(island.calendarAddOpen)
                onActivated: root.closeActivePopup()
            }

            // Fiziksel dış tıklama servisi için ada dikdörtgeni
            function _publishIslandRect() {
                if (AppState.popupScreen !== modelData.name) return
                if (!island.expanded) {
                    coreClient.send("rect_clear", { kind: "island" })
                    return
                }
                var ax = (modelData.x || 0) + margins.left + island.x
                var ay = (modelData.y || 0) + 46 + margins.top + island.y
                coreClient.send("rect_update", {
                    kind: "island",
                    type: AppState.activePopup,
                    screen: modelData.name,
                    x: Math.round(ax),
                    y: Math.round(ay),
                    w: Math.round(island.width),
                    h: Math.round(island.height),
                    opened_at: AppState.popupOpenedAt
                })
            }

            Connections {
                target: island
                function onWidthChanged() { rectTimer.restart() }
                function onHeightChanged() { rectTimer.restart() }
                function onExpandedChanged() { islandWindow._publishIslandRect() }
            }

            Connections {
                target: AppState
                function onActivePopupChanged() { rectTimer.restart() }
            }

            Timer {
                id: rectTimer
                interval: 60
                repeat: false
                onTriggered: islandWindow._publishIslandRect()
            }
        }
    }

    // ============================================================
    // POPUP KATMANI — pencere yalnızca popup boyutunda
    // ============================================================
    Variants { model: Quickshell.screens;
        PanelWindow {
            id: popupWindow
            property var modelData; screen: modelData
            property bool _isPopupScreen: AppState.popupScreen === modelData.name
            property string _type: AppState.activePopup
            property real _pw: root.popupWidth(_type, modelData) || 1
            property real _ph: root.popupHeight(_type, modelData) || 1
            readonly property bool _inIsland: _type === "calendar"
                || _type === "island-media" || _type === "launcher"
                || _type === "island-weather"
            property real _left: {
                if (_type === "" || _type === "calendar" || _type === "launcher"
                        || _type === "clipboard" || _type === "wallpaper")
                    return Math.max(0, Math.floor((modelData.width - _pw) / 2))
                return Math.max(0, modelData.width - _pw - 15)
            }
            property real _top: _type === "wallpaper"
                ? 48 + Math.max(0, (modelData.height - 48 - _ph) / 2)
                : (_type === "calendar" || _type === "island-media" || _type === "launcher" ? -44 : 48)
            readonly property var _hyprMon: {
                var list = Hyprland.monitors.values
                for (var i = 0; i < list.length; i++)
                    if (list[i].name === modelData.name) return list[i]
                return null
            }
            readonly property int _barReserved: (_hyprMon && _hyprMon.activeWorkspace && _hyprMon.activeWorkspace.hasFullscreen) ? 0 : 46
            visible: !_inIsland && AppState.activePopup !== "" && _isPopupScreen

            function _publishRect() {
                var ax = popupWindow._backingWindow ? popupWindow._backingWindow.x : 0
                var ay = popupWindow._backingWindow ? popupWindow._backingWindow.y : 0
                if (ax === 0 && ay === 0) {
                    ax = (modelData.x || 0) + _left
                    ay = (modelData.y || 0) + _top + _barReserved
                }
                coreClient.send("rect_update", {
                    kind: "popup",
                    type: popupWindow._type,
                    screen: modelData.name,
                    x: Math.round(ax),
                    y: Math.round(ay),
                    w: Math.round(_pw),
                    h: Math.round(_ph),
                    opened_at: AppState.popupOpenedAt
                })
            }

            function _clearRect() {
                coreClient.send("rect_clear", { kind: "popup" })
            }

            onVisibleChanged: {
                if (visible) _publishRect()
                else _clearRect()
            }

            Connections {
                target: AppState
                function onActivePopupChanged() {
                    if (popupWindow.visible) popupWindow._publishRect()
                }
                function onControlCenterHeightChanged() {
                    if (popupWindow.visible && popupWindow._type === "controlcenter")
                        popupWindow._publishRect()
                }
            }
            anchors.top: true; anchors.left: true
            margins.top: _top; margins.left: _left
            implicitWidth: _pw
            implicitHeight: _ph
            Behavior on implicitHeight {
                NumberAnimation {
                    duration: popupWindow._type === "controlcenter" ? 180 : 0
                    easing.type: Easing.OutCubic
                }
            }
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "quickshell:popup"
            WlrLayershell.layer: WlrLayer.Overlay
            // Sadece yazı gereken popup'lar klavye alır. Pasif popup'lar
            // arkadaki pencereye yazmayı engellemez (HCI).
            WlrLayershell.keyboardFocus: {
                if (!visible) return WlrKeyboardFocus.None
                if (_type === "clipboard")
                    return WlrKeyboardFocus.Exclusive
                if (_type === "wifi" || _type === "wallpaper" || _type === "controlcenter")
                    return WlrKeyboardFocus.OnDemand
                return WlrKeyboardFocus.None
            }


            // Popup içerik kutusu
            Item {
                id: popupItem
                width: popupWindow._pw
                height: popupWindow._ph
                anchors.left: parent.left
                anchors.top: parent.top
                opacity: AppState.activePopup !== "" ? 1 : 0
                scale: AppState.activePopup !== "" ? 1 : 0.88
                transformOrigin: Item.Top

                // ActivePopup değişince animasyonu tetikle
                Connections {
                    target: AppState
                    function onActivePopupChanged() {
                        if (AppState.activePopup !== "") {
                            popupCloseAnim.stop()
                            popupItem.forceActiveFocus()
                            // Wallpaper popup manages its own animation
                            if (AppState.activePopup !== "wallpaper") {
                                popupOpenAnim.restart()
                            } else {
                                popupItem.scale = 1
                                popupItem.opacity = 1
                            }
                        } else {
                            popupOpenAnim.stop()
                            popupCloseAnim.restart()
                        }
                    }
                }

                // Açılma animasyonu — hafif yaylı / "gooey" his
                ParallelAnimation {
                    id: popupOpenAnim
                    running: false
                    NumberAnimation {
                        target: popupItem
                        property: "scale"
                        from: 0.92
                        to: 1
                        duration: 280
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.15
                    }
                    NumberAnimation {
                        target: popupItem
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: 170
                        easing.type: Easing.OutCubic
                    }
                }

                // Kapanma animasyonu
                ParallelAnimation {
                    id: popupCloseAnim
                    running: false
                    NumberAnimation {
                        target: popupItem
                        property: "scale"
                        from: 1
                        to: 0.96
                        duration: 140
                        easing.type: Easing.InCubic
                    }
                    NumberAnimation {
                        target: popupItem
                        property: "opacity"
                        from: 1
                        to: 0
                        duration: 120
                    }
                }

                // Popup içerikleri — Loader ile sync yüklenir, animasyon başlamadan hazır olur
                // (takvim / ada medyası / uygulama arama artık dinamik adanın içinde)
                Loader {
                    anchors.fill: parent
                    active: true
                    sourceComponent: NotificationPopup {
                        visible: AppState.activePopup === "notifications" && AppState.popupScreen === modelData.name
                        theme: glassTheme
                        open: true
                        dnd: AppState.dndEnabled
                        notificationModel: notifModel
                        onDismissNotif: function(id) { root._dismissNotif(id) }
                        onClearAll: root._clearAllNotifs()
                        onToggleDnd: AppState.dndEnabled = !AppState.dndEnabled
                    }
                }
                Loader {
                    anchors.fill: parent
                    active: true
                    sourceComponent: WifiPopup {
                        visible: AppState.activePopup === "wifi" && AppState.popupScreen === modelData.name
                        theme: glassTheme
                        open: true
                    }
                }
                Loader {
                    anchors.fill: parent
                    active: true
                    sourceComponent: BluetoothPopup {
                        visible: AppState.activePopup === "bluetooth" && AppState.popupScreen === modelData.name
                        theme: glassTheme
                        open: true
                    }
                }
                Loader {
                    anchors.fill: parent
                    active: true
                    sourceComponent: VolumePopup {
                        visible: AppState.activePopup === "volume" && AppState.popupScreen === modelData.name
                        theme: glassTheme
                        open: true
                    }
                }
                Loader {
                    anchors.fill: parent
                    active: true
                    sourceComponent: BrightnessPopup {
                        visible: AppState.activePopup === "brightness" && AppState.popupScreen === modelData.name
                        theme: glassTheme
                        open: true
                    }
                }
                Loader {
                    anchors.fill: parent
                    active: true
                    sourceComponent: PowerPopup {
                        visible: AppState.activePopup === "battery" && AppState.popupScreen === modelData.name
                        theme: glassTheme
                        open: true
                        mode: PowerService.mode
                        batteryPct: UPower.displayDevice?.ready ? Math.round((UPower.displayDevice.percentage || 0) * 100) : 0
                        charging: UPower.displayDevice?.state === 1 || UPower.displayDevice?.state === 4
                        onModeSelected: function(m) { PowerService.setMode(m) }
                    }
                }
                Loader {
                    anchors.fill: parent
                    active: true
                    sourceComponent: PowerMenuPopup {
                        visible: AppState.activePopup === "power" && AppState.popupScreen === modelData.name
                        theme: glassTheme
                        open: true
                    }
                }
                Loader {
                    anchors.fill: parent
                    active: true
                    sourceComponent: ControlCenterPopup {
                        visible: AppState.activePopup === "controlcenter" && AppState.popupScreen === modelData.name
                        theme: glassTheme
                        open: true
                        tab: AppState.controlCenterTab
                        notificationModel: notifModel
                        onDismissNotif: function(id) { root._dismissNotif(id) }
                        onClearAll: root._clearAllNotifs()
                        onToggleDnd: AppState.dndEnabled = !AppState.dndEnabled
                    }
                }
                Loader {
                    anchors.fill: parent
                    active: true
                    sourceComponent: ClipboardPopup {
                        visible: AppState.activePopup === "clipboard" && AppState.popupScreen === modelData.name
                        theme: glassTheme
                        open: true
                    }
                }
                Loader {
                    id: wallpaperLoader
                    anchors.fill: parent
                    active: root._preloadedWallpaper || AppState.activePopup === "wallpaper"
                    asynchronous: true
                    sourceComponent: WallpaperPopup {
                        visible: AppState.activePopup === "wallpaper" && AppState.popupScreen === modelData.name
                        palette: liveTheme
                    }
                    onLoaded: wallpaperLoader.active = true
                }

                // ESC tuşu ile popup kapat
                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        root.closeActivePopup()
                        event.accepted = true
                    }
                }
                Keys.priority: Keys.BeforeItem
            }

        }
    }

    // ============================================================
    // TOAST PENECERESİ — bildirimler sağ üstte kısa süreli görünür
    // ============================================================
    Variants { model: Quickshell.screens;
        PanelWindow {
            property var modelData; screen: modelData
            visible: toastModel.count > 0 && (AppState.toastScreen === "" || AppState.toastScreen === modelData.name)
            anchors.top: true
            anchors.right: true
            margins.top: 50
            margins.right: 15
            exclusiveZone: 0
            color: "transparent"
            implicitWidth: 320
            implicitHeight: toastModel.count * 68 + 80
            WlrLayershell.namespace: "quickshell:toast"
            WlrLayershell.layer: WlrLayer.Overlay

            Item {
                id: toastContainer
                anchors.fill: parent

                // Toastları listele (her biri sabit y'de, diğerleri hareket etmez)
                Repeater {
                    model: toastModel
                    delegate: NotificationToast {
                        y: index * 68
                        notifId: model.toastId
                        theme: glassTheme
                        summary: model.summary
                        body: model.body
                        urgency: model.urgency
                        onDismissed: function(id) { root._dismissToast(id) }
                        onClicked: function(id) { root.openPopup("notifications") }
                    }
                }
            }
        }
    }

    // ============================================================
    // OSD (EKAN İÇİ GÖSTERGE) — ses/parlaklık/klavye düzeni
    // ============================================================
    Variants { model: Quickshell.screens;
        PanelWindow {
            property var modelData; screen: modelData
            visible: AppState.osdType !== "" && (AppState.osdScreen === "" || AppState.osdScreen === modelData.name)
            anchors.bottom: true
            margins.bottom: 90
            exclusiveZone: 0
            color: "transparent"
            implicitWidth: 180
            implicitHeight: 70
            WlrLayershell.namespace: "quickshell:osd"
            WlrLayershell.layer: WlrLayer.Overlay

            Item {
                anchors { fill: parent; margins: 8 }
                transformOrigin: Item.Center
                opacity: AppState.osdType !== "" ? 1 : 0
                scale: AppState.osdType !== "" ? 1 : 0.8

                Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

                // OSD arkaplan
                Rectangle {
                    id: osdBg
                    anchors.fill: parent
                    radius: 12
                    color: liveTheme ? liveTheme.bgPopupBlur : "#202020"
                }

                // OSD içerik: ikon + yüzde
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 12

                    ColorizedIcon {
                        source: {
                            var icons = Quickshell.shellDir + "/bar/icons/"
                            switch (AppState.osdType) {
                                case "volume": {
                                    if (AudioService.muted) return icons + "audio-volume-muted-symbolic.svg"
                                    if (AudioService.volume === 0) return icons + "audio-volume-off-symbolic.svg"
                                    if (AudioService.volume >= 0.50) return icons + "audio-volume-high-symbolic.svg"
                                    return icons + "audio-volume-medium-symbolic.svg"
                                }
                                case "brightness": {
                                    var pct = Math.round(AppState.osdValue * 100)
                                    return icons + (pct > 60 ? "brightness-high-symbolic.svg"
                                        : pct > 20 ? "brightness-medium-symbolic.svg"
                                        : pct > 0 ? "brightness-low-symbolic.svg"
                                        : "brightness-empty-symbolic.svg")
                                }
                                case "layout": return icons + "input-keyboard-symbolic.svg"
                            }
                            return ""
                        }
                        iconSize: 22
                        iconColor: liveTheme.text
                    }

                    Text {
                        text: {
                            switch (AppState.osdType) {
                                case "volume": return Math.round(AppState.osdValue * 100) + "%"
                                case "brightness": return Math.round(AppState.osdValue * 100) + "%"
                                case "layout": return AppState.osdValue > 0 ? "TR" : "US"
                            }
                            return ""
                        }
                        color: liveTheme.text
                        font.pixelSize: 18
                        font.bold: true
                        font.family: liveTheme.fontFamily
                    }
                }

                // Klavye düzeni OSD'sine tıklanınca sonraki layout'a geç
                MouseArea {
                    anchors.fill: parent
                    cursorShape: AppState.osdType === "layout" ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (AppState.osdType === "layout") {
                            Quickshell.exec(["hyprctl", "switchxkblayout", "all", "next"])
                            AppState.showOsd("layout", AppState.osdValue > 0 ? 0 : 1)
                        }
                    }
                }
            }

            // OSD'yi 1.5sn sonra gizle
            Timer {
                id: hideTimer
                interval: 1500
                repeat: false
                running: false
                onTriggered: AppState.osdType = ""
            }

            Connections {
                target: AppState
                function onOsdTimerChanged() {
                    if (AppState.osdType !== "") hideTimer.restart()
                }
            }
        }
    }

    // ============================================================
    // OSD TETİKLEYİCİLER — ses/parlaklık değişince OSD göster
    // ============================================================

    // 500ms gecikmeli başlat (başlangıçtaki ani değerleri yok say)
    property bool _osdReady: false
    Timer { interval: 500; running: true; onTriggered: _osdReady = true }

    Connections {
        target: AudioService
        function onVolumeChanged() {
            if (_osdReady && AppState.activePopup !== "volume")
                AppState.showOsd("volume", AudioService.volume)
        }
        function onMutedChanged() {
            if (_osdReady && AppState.activePopup !== "volume")
                AppState.showOsd("volume", AudioService.volume)
        }
    }

    Connections {
        target: BrightnessService
        function onValueChanged() {
            if (_osdReady && AppState.activePopup !== "brightness")
                AppState.showOsd("brightness", BrightnessService.value)
        }
    }

    // ============================================================
    // KLAVYE DÜZENİ İZLEME — Hyprland'in kendi event sinyali
    // ============================================================
    // Not: Bluetooth cihazı bağlanınca da "activelayout" event'i gelir.
    // Sadece kendi layout IPC'mizle tetiklenen değişimlerde OSD gösteriyoruz.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!event || event.name !== "activelayout") return
            if (!root._layoutOsdArmed) return
            var data = String(event.data || "")
            var idx = data.lastIndexOf(",")
            var layout = idx >= 0 ? data.substring(idx + 1) : data
            root._layoutOsdArmed = false
            AppState.showOsd("layout", /Turkish|Türkçe/i.test(layout) ? 1 : 0)
        }
    }
}
