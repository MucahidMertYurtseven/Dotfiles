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

    // Üst bar ve Dynamic Island görünürlüğü: kapatılan bölüm ekranda hiç yer kaplamaz.
    readonly property bool _leftBarEnabled: SettingsService.modules.workspaces !== false
        || SettingsService.modules.sysmon !== false
    readonly property bool _rightBarEnabled: SettingsService.modules.right_capsule !== false
    readonly property bool _islandFaceEnabled: SettingsService.modules.clock !== false
        || SettingsService.modules.media !== false || SettingsService.modules.weather !== false
    readonly property bool _islandPopupActive: AppState.activePopup === "calendar"
        || AppState.activePopup === "island-media" || AppState.activePopup === "island-weather"
        || AppState.activePopup === "launcher" || AppState.activePopup === "wallpaper"
        || AppState.activePopup === "clipboard" || AppState.activePopup === "app-switcher"
        || AlarmService.hasAlarm
    readonly property bool _barWindowVisible: root._leftBarEnabled || root._rightBarEnabled
        || root._islandFaceEnabled || root._islandPopupActive
    readonly property bool barDesired: root._barWindowVisible
    readonly property bool islandDesired: root._islandFaceEnabled || root._islandPopupActive
    // Kapanış animasyonları bitene kadar pencereyi ekranda tut.
    property bool barShown: root.barDesired
    property bool islandShown: root.islandDesired

    onBarDesiredChanged: {
        if (root.barDesired) {
            barHideTimer.stop()
            root.barShown = true
        } else if (root.barShown) {
            barHideTimer.restart()
        }
    }
    onIslandDesiredChanged: {
        if (root.islandDesired) {
            islandHideTimer.stop()
            root.islandShown = true
        } else if (root.islandShown) {
            islandHideTimer.restart()
        }
    }
    Timer {
        id: barHideTimer
        interval: 280
        repeat: false
        onTriggered: if (!root.barDesired) root.barShown = false
    }
    Timer {
        id: islandHideTimer
        interval: 280
        repeat: false
        onTriggered: if (!root.islandDesired) root.islandShown = false
    }

    // qs-core input modülünden gelen dış tıklama/ESC kapatma olayı
    CoreClient {
        id: coreClient
        onMessage: function(topic, data) {
            if (topic !== "popup" || !data || data.action !== "close") return
            root.closeIfPopup(String(data.type || ""), String(data.screen || ""))
        }
    }

    // Bir modül kapatıldığında o modüle ait açık ada popup'ı hemen kapanır.
    Connections {
        target: SettingsService
        function onModulesChanged() {
            var active = AppState.activePopup
            if ((active === "calendar" && SettingsService.modules.clock === false)
                    || (active === "island-media" && SettingsService.modules.media === false)
                    || (active === "island-weather" && SettingsService.modules.weather === false))
                root.closeActivePopup()
        }
    }

    // Opak monokrom tema — duvar kağıdı renkleri arayüze yansımaz.
    // theme_generate yalnızca Hyprland kenarlıkları ve SS aracı için çalışır.
    Item {
        id: glassTheme
        visible: false

        readonly property color bgDark: "#000000"
        readonly property color bgBar: "#000000"
        readonly property color bgPopup: "#000000"
        readonly property color bgPopupBlur: "#000000"
        readonly property color text: "#D4D4D4"
        readonly property color textBright: "#F2F2F2"
        readonly property color textMuted: "#909092"
        readonly property color border: "#262628"
        readonly property color hover: "#1C1C1E"
        readonly property color active: "#E6E6E6"
        readonly property color activeText: "#0A0A0C"
        readonly property color accentBright: "#E6E6E6"
        readonly property color accentText: "#DEDEDE"
        readonly property color empty: "#131315"
        readonly property color warn: "#E6E6E6"
        readonly property color green: "#E6E6E6"
        readonly property color base: bgDark
        readonly property color mantle: bgPopup
        readonly property color surface1: empty
        readonly property color surface2: hover
        readonly property int barHeight: 50
        readonly property int moduleRadius: 8
        readonly property int moduleHeight: 16
        readonly property int islandRadius: 28
        readonly property int popupRadius: islandRadius
        readonly property int shellBorderWidth: 1
        readonly property color shellBorderColor: "#202024"
        readonly property int popupPad: 14
        readonly property int popupWidth: 320
        readonly property string fontFamily: "Inter"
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
        // Kapalı bar/island modüllerinin sayfalarını açma (boş ada engeli).
        if ((name === "calendar" && SettingsService.modules.clock === false)
                || (name === "island-media" && SettingsService.modules.media === false)
                || (name === "island-weather" && SettingsService.modules.weather === false))
            return
        if (_controlCenterAliases[name] !== undefined) {
            root.openControlCenter(_controlCenterAliases[name], screenName)
            return
        }
        var target = screenName
        if (!target)
            target = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        if (!target && Quickshell.screens.length > 0)
            target = Quickshell.screens[0].name
        if (name === "controlcenter")
            root._controlCenterScreen = target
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

    // Eski popup isimlerini Kontrol Merkezi bölümlerine yönlendir.
    readonly property var _controlCenterAliases: ({
        wifi: "wifi",
        bluetooth: "bluetooth",
        volume: "audio",
        brightness: "brightness",
        battery: "battery",
        notifications: "notifications",
        power: "power"
    })

    function openControlCenter(section, screenName, standalone) {
        var key = section || "home"
        if (key === "audio") key = "volume"
        var target = screenName
        if (!target)
            target = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        if (!target && Quickshell.screens.length > 0)
            target = Quickshell.screens[0].name

        var isStandalone = standalone === true
        var activeHere = AppState.activePopup === "controlcenter"
            && AppState.popupScreen === target

        if (activeHere
                && AppState.controlCenterPage === key
                && AppState.standalonePage === isStandalone) {
            root.closeActivePopup()
            return
        }

        AppState.controlCenterSection = key
        AppState.controlCenterPage = key
        AppState.standalonePage = isStandalone
        AppState.controlCenterRequest++
        AppState.controlCenterHeight = AppState.controlCenterPageHeight(key)
        if (activeHere)
            return
        root.openPopup("controlcenter", target)
    }

    // Ada kapalıyken hangi ana sayfanın açılacağını ekran başına hatırla.
    property var _islandFaces: ({})
    // Kontrol Merkezi yalnızca açıldığı ekranda (tek kopya) yüklü tutulur.
    property string _controlCenterScreen: ""
    readonly property var _islandPopups: ["calendar", "island-media", "island-weather", "launcher", "wallpaper", "clipboard", "app-switcher"]
    function _isIslandPopup(name) {
        for (var i = 0; i < root._islandPopups.length; i++)
            if (root._islandPopups[i] === name) return true
        return false
    }
    function _setIslandFace(screenName, face) {
        var next = {}
        for (var k in root._islandFaces) next[k] = root._islandFaces[k]
        next[screenName] = face
        root._islandFaces = next
    }
    function _islandFaceFor(screenName) {
        var f = root._islandFaces[screenName]
        return f === undefined ? 0 : f
    }
    function _islandPopupForFace(face) {
        if (face === 2) return "island-weather"
        if (face === 1) return "island-media"
        return "calendar"
    }
    function toggleIsland() {
        var target = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        if (!target && Quickshell.screens.length > 0)
            target = Quickshell.screens[0].name
        var active = AppState.activePopup
        if (root._isIslandPopup(active)) {
            root.closeActivePopup()
            return
        }
        if (active !== "")
            root.closeActivePopup()
        var page = root._islandPopupForFace(root._islandFaceFor(target))
        root.openPopup(page, target)
    }
    // Dynamic Island uygulama değiştirici: yalnızca açık uygulamalar.
    // Açıkken tekrar çağrı kapatır; 300 ms lastClosedPopup korumasına takılmaz.
    function toggleAppSwitcher() {
        var target = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        if (!target && Quickshell.screens.length > 0)
            target = Quickshell.screens[0].name
        if (AppState.activePopup === "app-switcher") {
            root.closeActivePopup()
            return
        }
        if (AppSwitcherService.appCount <= 0) {
            AppSwitcherService.refreshNow()
            return
        }
        if (AppState.activePopup !== "")
            root.closeActivePopup()
        AppState.popupScreen = target
        console.log("POPUP_OPEN", "app-switcher")
        AppState.popupOpenedAt = Date.now()
        AppState.activePopup = "app-switcher"
    }
    // Alt+Tab hızlı geçişi: switcher açmadan MRU'daki bir önceki uygulamayı
    // doğrudan odaklar. Tekrar basınca önceki uygulamaya geri döner.
    function focusPreviousApp() {
        AppSwitcherService.focusPreviousApp()
    }
    function toggleControlCenter() {
        var target = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        if (!target && Quickshell.screens.length > 0)
            target = Quickshell.screens[0].name
        if (AppState.activePopup === "controlcenter") {
            root.closeActivePopup()
            return
        }
        if (AppState.activePopup !== "")
            root.closeActivePopup()
        root.openControlCenter("home", target, false)
    }

    function toggleNotifications() {
        var target = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        if (!target && Quickshell.screens.length > 0)
            target = Quickshell.screens[0].name
        if (AppState.activePopup === "controlcenter"
                && AppState.controlCenterPage === "notifications") {
            root.closeActivePopup()
            return
        }
        if (AppState.activePopup !== "" && AppState.activePopup !== "controlcenter")
            root.closeActivePopup()
        root.openControlCenter("notifications", target, true)
    }

    // Bir ekran adının hâlâ bağlı olup olmadığını döndürür.
    function _screenExists(name) {
        if (!name) return false
        for (var i = 0; i < Quickshell.screens.length; i++) {
            var s = Quickshell.screens[i]
            if (s && s.name === name) return true
        }
        return false
    }

    // HDMI tak-çıkar sırasında (1.0 <-> 1.25 ölçek geçişi) bar/ada yüzeylerini
    // kısa süre unmap/remap ederek yeni devicePixelRatio ile temiz rasterize
    // edilmelerini sağla; eski ölçekteki buffer'ların bulanık kalmasını önle.
    property bool _screensReady: true
    Timer {
        id: screenRefreshTimer
        interval: 120
        repeat: false
        onTriggered: root._screensReady = true
    }

    // Ekran değişiminde açık popup/OSD'nin monitörü kalktıysa durumu güvenle
    // sıfırla; aksi halde öksüz bir popup state'i kalır ve ekran geri gelince
    // yanlış yerde açılır.
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (AppState.activePopup !== "" && !root._screenExists(AppState.popupScreen)) {
                root.closeActivePopup()
            }
            if (AppState.osdType !== "" && !root._screenExists(AppState.osdScreen)) {
                AppState.osdType = ""
            }
            root._screensReady = false
            screenRefreshTimer.restart()
        }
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
        function controlCenter(section: string): void { root.openControlCenter(section, "") }
        function controlCenterOn(section: string, screen: string): void { root.openControlCenter(section, screen) }
        function controlCenterTab(section: string): void { root.openControlCenter(section, "") }
        function toggleIsland(): void { root.toggleIsland() }
        function toggleAppSwitcher(): void { root.toggleAppSwitcher() }
        function focusPreviousApp(): void { root.focusPreviousApp() }
        function toggleControlCenter(): void { root.toggleControlCenter() }
        function toggleNotifications(): void { root.toggleNotifications() }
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
            coreClient.send("hypr_command", { command: "switchxkblayout all next" })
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
            case "controlcenter": return 312
            case "island-media": return 520
            case "launcher": return 420
            default: return 1
        }
    }
    // Her popup tipi için yükseklik döndür
    function popupHeight(type, scr) {
        if (!type) return 1
        switch (type) {
            case "calendar": return 300
            case "controlcenter": return 420
            case "island-media": return 300
            case "launcher": return 460
            default: return 1
        }
    }

    // ============================================================
    // BİLDİRİM YÖNETİMİ (ListModel tabanlı)
    // ============================================================

    // Bildirim listesi — ListModel kullanarak Repeater ile uyumlu
    ListModel {
        id: notifModel
        onCountChanged: {
            AppState.notifCount = count
            AppState.hasNotifs = count > 0
        }
    }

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
            // Tam ekran pencere varken veya tüm bar bölümleri kapalıyken bar gizlenir;
            // ekran değişiminde yüzey yeni ölçekle yeniden oluşturulur.
            readonly property bool _fullscreen: !!(hyprMonitor && hyprMonitor.activeWorkspace && hyprMonitor.activeWorkspace.hasFullscreen)
            visible: root._screensReady && !_fullscreen && root.barShown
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
                    opacity: (root._leftBarEnabled || root._rightBarEnabled) ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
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

                    Item {
                        id: workspaceSlot
                        readonly property bool on: SettingsService.modules.workspaces !== false
                        property bool entered: false
                        width: (on || opacity > 0.01) ? wsIndicator.width : 0
                        height: 32
                        opacity: (on && entered) ? 1 : 0
                        scale: (on && entered) ? 1 : 0.82
                        visible: opacity > 0.01
                        transformOrigin: Item.Center
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.12 } }
                        WorkspaceIndicator {
                            id: wsIndicator
                            anchors.verticalCenter: parent.verticalCenter
                            theme: glassTheme; monitor: hyprMonitor
                        }
                        Timer {
                            interval: 16; running: true; repeat: false
                            onTriggered: workspaceSlot.entered = true
                        }
                    }
                    Item {
                        id: sysmonSlot
                        readonly property bool on: SettingsService.modules.sysmon !== false
                        property bool entered: false
                        width: (on || opacity > 0.01) ? Math.max(sysIndicator.width, sysIndicator.implicitWidth) : 0
                        height: 32
                        opacity: (on && entered) ? 1 : 0
                        scale: (on && entered) ? 1 : 0.82
                        visible: opacity > 0.01
                        transformOrigin: Item.Center
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.12 } }
                        SysResourceWidget {
                            id: sysIndicator
                            anchors.verticalCenter: parent.verticalCenter
                            theme: glassTheme
                            moduleEnabled: sysmonSlot.on
                        }
                        Timer {
                            interval: 16; running: true; repeat: false
                            onTriggered: sysmonSlot.entered = true
                        }
                    }
                }

                // Orta bölüm: dinamik ada ayrı bir overlay penceresinde
                // (aşağıdaki "DİNAMİK ADA KATMANI" bölümüne bakın)

                // Sağ bölüm: Bildirim, Ağ, Ses/Pil, Güç
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Item {
                        id: rightCapsuleSlot
                        readonly property bool on: SettingsService.modules.right_capsule !== false
                        property bool entered: false
                        width: (on || opacity > 0.01) ? Math.max(rightCapsuleWidget.width, rightCapsuleWidget.implicitWidth) : 0
                        height: 32
                        opacity: (on && entered) ? 1 : 0
                        scale: (on && entered) ? 1 : 0.86
                        visible: opacity > 0.01
                        transformOrigin: Item.Right
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.12 } }
                        RightCapsuleWidget {
                            id: rightCapsuleWidget
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            theme: glassTheme
                            screenName: modelData.name
                            showNotifications: SettingsService.modules.notifications !== false
                            onNotifyClicked: root.openControlCenter("notifications", modelData.name, true)
                            onWifiClicked: root.openControlCenter("wifi", modelData.name, true)
                            onBluetoothClicked: root.openControlCenter("bluetooth", modelData.name, true)
                            onBatteryClicked: root.openControlCenter("battery", modelData.name, true)
                            onBrightnessClicked: root.openControlCenter("brightness", modelData.name, true)
                            onVolumeClicked: root.openControlCenter("volume", modelData.name, true)
                            onPowerClicked: root.openControlCenter("power", modelData.name, true)
                            onControlCenterClicked: root.openControlCenter("home", modelData.name, false)
                        }
                        Timer {
                            interval: 16; running: true; repeat: false
                            onTriggered: rightCapsuleSlot.entered = true
                        }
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
            readonly property bool _fullscreen: !!(hyprMonitor && hyprMonitor.activeWorkspace && hyprMonitor.activeWorkspace.hasFullscreen)
            // Saat/medya/hava üçü de kapalıysa ve ada popup'ı açık değilse
            // Dynamic Island tamamen gizlenir (önce kapanış animasyonu oynar).
            // Uygulama değiştirici tam ekran pencerenin üzerinde de açılabilir.
            visible: root._screensReady
                && (!_fullscreen || AppState.activePopup === "app-switcher" || AlarmService.hasAlarm)
                && root.islandShown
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
                // Açık ada görünümleri klavye gezinmesini (H/L/J/K, Esc) doğrudan
                // alabilmek için; Launcher/Wallpaper/Clipboard/Calendar zaten
                // Exclusive idi, Hava/Medya da aynı davranışa alındı.
                return WlrKeyboardFocus.Exclusive
            }

            // Giriş yalnızca görünür ada dikdörtgeninde; 1400x640
            // şeffaf yüzey kapalıyken alttaki pencerelerin tıklamalarını
            // yutmasın.
            mask: Region {
                item: island
            }

            // Dış tıklamayla kapatma qs-core input modülü (evdev) tarafından
            // yapılır; HyprlandFocusGrab burada kullanılmaz. Hyprland 0.57.2
            // regresyonunda focus grab, WlrKeyboardFocus.Exclusive ile
            // çakışıp açılan takvim/başlatıcı/duvar kağıdı popuplarını anında
            // "cleared" sanarak kapatıyordu (blink). Tek dış-tıklama kaynağı
            // evdev + rect_update olmalı.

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
                onFaceSelected: function(face) { root._setIslandFace(modelData.name, face) }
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
                function onActivePopupChanged() {
                    rectTimer.restart()
                    if (island.expanded && AppState.popupScreen === modelData.name
                            && (island.activeName === "island-weather"
                                || island.activeName === "island-media"
                                || island.activeName === "calendar")) {
                        Qt.callLater(function() {
                            if (island.expanded && !island.calendarAddOpen)
                                island.forceActiveFocus()
                        })
                    }
                }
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
                || _type === "island-weather" || _type === "wallpaper"
                || _type === "clipboard" || _type === "app-switcher"
            property real _left: {
                if (_type === "" || _type === "calendar" || _type === "launcher")
                    return Math.max(0, Math.floor((modelData.width - _pw) / 2))
                if (_type === "controlcenter")
                    return Math.max(0, modelData.width - _pw - 11)
                return Math.max(0, modelData.width - _pw - 15)
            }
            property real _top: _type === "controlcenter"
                ? 8
                : ((_type === "calendar" || _type === "island-media" || _type === "launcher") ? -44 : 48)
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
                var ox = 0
                var ow = _pw
                var oh = _ph
                if (popupWindow._type === "controlcenter") {
                    ox = 4
                    ow = 304
                    oh = AppState.controlCenterHeight
                }
                coreClient.send("rect_update", {
                    kind: "popup",
                    type: popupWindow._type,
                    screen: modelData.name,
                    x: Math.round(ax + ox),
                    y: Math.round(ay),
                    w: Math.round(ow),
                    h: Math.round(oh),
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
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "quickshell:popup"
            WlrLayershell.layer: WlrLayer.Overlay
            // Sadece yazı gereken popup'lar klavye alır. Pasif popup'lar
            // arkadaki pencereye yazmayı engellemez (HCI).
                WlrLayershell.keyboardFocus: visible
                    ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Shortcut {
                sequence: "Escape"
                enabled: popupWindow.visible
                onActivated: root.closeActivePopup()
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
                focus: true
                Keys.onEscapePressed: (event) => {
                    root.closeActivePopup()
                    event.accepted = true
                }

                // ActivePopup değişince animasyonu tetikle
                Connections {
                    target: AppState
                    function onActivePopupChanged() {
                        if (popupWindow._type === "controlcenter") {
                            popupOpenAnim.stop()
                            popupCloseAnim.stop()
                            if (AppState.activePopup !== "")
                                popupItem.forceActiveFocus()
                            return
                        }
                        if (AppState.activePopup !== "") {
                            popupCloseAnim.stop()
                            popupItem.forceActiveFocus()
                            popupOpenAnim.restart()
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
                    id: controlCenterLoader
                    anchors.fill: parent
                    active: root._controlCenterScreen !== ""
                        && root._controlCenterScreen === modelData.name
                    sourceComponent: ControlCenterPopup {
                        visible: AppState.activePopup === "controlcenter" && AppState.popupScreen === modelData.name
                        theme: glassTheme
                        open: true
                        targetSection: AppState.controlCenterSection
                        request: AppState.controlCenterRequest
                        notificationModel: notifModel
                        onDismissNotif: function(id) { root._dismissNotif(id) }
                        onClearAll: root._clearAllNotifs()
                        onToggleDnd: AppState.dndEnabled = !AppState.dndEnabled
                    }
                }

                // Popup içi klavye gezinmesi: Escape + Kontrol Merkezi H/L
                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        root.closeActivePopup()
                        event.accepted = true
                        return
                    }
                    if (!popupWindow.visible || popupWindow._type !== "controlcenter")
                        return
                    var cc = controlCenterLoader.item
                    if (!cc || cc.textInputFocused)
                        return
                    var dir = 0
                    if (event.key === Qt.Key_H || event.key === Qt.Key_Left)
                        dir = -1
                    else if (event.key === Qt.Key_L || event.key === Qt.Key_Right)
                        dir = 1
                    if (dir !== 0 && cc.navigateBar(dir))
                        event.accepted = true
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
                    radius: Math.min(glassTheme.islandRadius, height / 2)
                    color: glassTheme.bgPopup
                    border.width: glassTheme.shellBorderWidth
                    border.color: glassTheme.shellBorderColor
                    antialiasing: true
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
                        iconColor: glassTheme.text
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
                        color: glassTheme.text
                        font.pixelSize: 18
                        font.bold: true
                        font.family: glassTheme.fontFamily
                    }
                }

                // Klavye düzeni OSD'sine tıklanınca sonraki layout'a geç
                MouseArea {
                    anchors.fill: parent
                    cursorShape: AppState.osdType === "layout" ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (AppState.osdType === "layout") {
                            coreClient.send("hypr_command", { command: "switchxkblayout all next" })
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
