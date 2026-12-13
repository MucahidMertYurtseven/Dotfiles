// ============================================================
// KONTROL MERKEZİ — 336 px Bento Grid + drill-down sayfalar
// Opak siyah zemin, #141418 kartlar, #26262B çerçeve.
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false
    property string targetSection: "home"
    property int request: 0
    property var notificationModel: null

    signal dismissNotif(int id)
    signal clearAll()
    signal toggleDnd()

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"
    readonly property color card: theme ? theme.empty : "#141418"
    readonly property color hover: theme ? theme.hover : "#1A1A1F"
    readonly property color border: theme ? theme.border : "#26262B"
    readonly property color accent: theme ? theme.accentBright : "#E4E4E8"
    readonly property color textColor: theme ? theme.text : "#D4D4DA"
    readonly property color brightColor: theme ? theme.textBright : "#F0F0F4"
    readonly property color mutedColor: theme ? theme.textMuted : "#8E8E96"
    readonly property string fontFamily: theme ? theme.fontFamily : "Inter"
    readonly property int _notifCount: notificationModel ? notificationModel.count : 0

    readonly property string _batteryHealthText: {
        var b = PowerService.battery
        if (!b) return "—"
        var h = b.healthPercentage
        if (h === undefined || !isFinite(h) || h <= 0) return "—"
        return Math.round(h <= 1 ? h * 100 : h) + "%"
    }
    readonly property string _batteryTimeText: {
        var b = PowerService.battery
        if (!b) return "—"
        var sec = PowerService.onBatteryPower ? (b.timeToEmpty || 0) : (b.timeToFull || 0)
        if (!sec || sec <= 0) return "—"
        var m = Math.round(sec / 60)
        var h = Math.floor(m / 60)
        m = m % 60
        return h > 0 ? h + "s " + m + "dk" : m + "dk"
    }

    property string page: "home"
    property bool wifiPasswordMode: false
    property var pendingWifi: null
    property string wifiError: ""
    property bool brightSync: true
    property string armedAction: ""

    readonly property int pageHeight: page === "home" ? 356
        : page === "battery" ? 380
        : (page === "brightness" || page === "power") ? 360
        : 400

    onPageHeightChanged: if (visible) AppState.controlCenterHeight = pageHeight
    onPageChanged: {
        AppState.controlCenterPage = page
        AppState.controlCenterHeight = pageHeight
        if (page !== "wifi")
            _cancelWifiPassword()
        if (page !== "power")
            armedAction = ""
        _maybeScan()
    }
    onVisibleChanged: {
        if (visible) {
            AppState.controlCenterKeyboard = false
            BrightnessService.detectExternal()
            _gotoPage(targetSection || "home")
            AppState.controlCenterHeight = pageHeight
            _maybeScan()
        } else {
            _cancelWifiPassword()
            armedAction = ""
            AppState.controlCenterKeyboard = false
            _maybeScan()
        }
    }
    onTargetSectionChanged: if (visible) _gotoPage(targetSection)
    onRequestChanged: if (visible) _gotoPage(targetSection)

    function _gotoPage(p) {
        var next = (p === undefined || p === null || p === "") ? "home" : String(p)
        if (next === page) {
            AppState.controlCenterPage = page
            AppState.controlCenterHeight = pageHeight
            return
        }
        page = next
    }

    function closePanel() {
        armedAction = ""
        AppState.controlCenterKeyboard = false
        AppState.activePopup = ""
    }

    function _cancelWifiPassword() {
        wifiPasswordMode = false
        pendingWifi = null
        wifiError = ""
        AppState.controlCenterKeyboard = false
    }

    // Detay sayfası açıkken tara; sayfadan çıkınca taramayı durdur.
    function _maybeScan() {
        var scanWifi = visible && page === "wifi" && NetworkService.wifiEnabled
        if (NetworkService.wifiScanning !== scanWifi)
            NetworkService.setWifiScanning(scanWifi)
        var scanBt = visible && page === "bluetooth" && NetworkService.btEnabled
        if (NetworkService.btDiscovering !== scanBt)
            NetworkService.setBtScanning(scanBt)
    }

    function _wifiClick(net) {
        if (!net || net.connected) return
        wifiError = ""
        if (net.known || !NetworkService.wifiIsSecured(net)) {
            NetworkService.connectWifi(net)
        } else if (NetworkService.wifiIsEnterprise(net)) {
            wifiError = "Kurumsal ağ: nm-connection-editor gerekli"
        } else {
            pendingWifi = net
            wifiPasswordMode = true
            AppState.controlCenterKeyboard = true
            focusTimer.restart()
        }
    }

    function _submitWifi() {
        if (!pendingWifi || !wifiPassword) return
        NetworkService.connectWifi(pendingWifi, wifiPassword.text)
        _cancelWifiPassword()
    }

    function _power(action) {        if (action === "reboot" || action === "poweroff") {
            if (armedAction === action) {
                armedAction = ""
                Quickshell.execDetached(["systemctl", action === "reboot" ? "reboot" : "poweroff"])
            } else {
                armedAction = action
                powerArmTimer.restart()
            }
            return
        }
        if (action === "lock") {
            Quickshell.execDetached(["sh", "-c",
                "$HOME/.config/quickshell/lockscreen/lock.sh"])
        } else if (action === "suspend") {
            Quickshell.execDetached(["systemctl", "suspend"])
        }
    }

    function _shortAudioName(name) {
        var s = String(name || "")
        if (s === "") return "Ses"
        if (/hdmi/i.test(s)) {
            var m = s.match(/hdmi.*?(\d+)/i)
            return "HDMI" + (m ? " " + m[1] : "")
        }
        if (/headphone|kulaklık/i.test(s)) return "Kulaklık"
        if (/speaker|hoparlör|analog/i.test(s)) return "Hoparlör"
        if (/bluetooth/i.test(s)) return "Bluetooth"
        s = s.replace(/^.*?\bAudio\b/i, "")
            .replace(/\b(Output|Input|Stereo|Digital|DisplayPort)\b/gi, "")
            .replace(/\s+/g, " ").trim()
        if (s === "") return "Ses"
        return s.length > 18 ? s.substring(0, 17) + "…" : s
    }

    // Cihaz düğümünü kısa, okunur bir etikete çevir.
    function _shortDeviceName(node, isInput) {
        if (!node) return isInput ? "Mikrofon" : "Ses"
        var d = String(node.description || node.nickname || "")
        var n = String(node.name || "")
        var all = (d + " " + n).toLowerCase()
        if (all.indexOf("monitor") >= 0) return "Monitör"
        if (isInput) {
            if (all.indexOf("digital") >= 0 || all.indexOf("mic1") >= 0)
                return "Dijital Mikrofon"
            return "Mikrofon"
        }
        if (all.indexOf("hdmi") >= 0) {
            var m = d.match(/hdmi.*?(\d+)/i) || n.match(/hdmi(\d+)/i)
            return "HDMI" + (m ? " " + m[1] : "")
        }
        if (all.indexOf("headset") >= 0 || all.indexOf("headphone") >= 0)
            return "Kulaklık"
        if (all.indexOf("speaker") >= 0) return "Hoparlör"
        if (all.indexOf("bluetooth") >= 0) return "Bluetooth"
        if (all.indexOf("usb") >= 0) return "USB Ses"
        return root._shortAudioName(d || n)
    }

    function _screenName() {
        var n = String(BrightnessService.deviceName || "")
        return /intel|backlight|panel/i.test(n) ? "Ekran" : (n || "Ekran")
    }

    Timer {
        id: focusTimer
        interval: 160
        repeat: false
        onTriggered: if (root.wifiPasswordMode && wifiPassword) wifiPassword.forceActiveFocus()
    }
    Timer {
        id: powerArmTimer
        interval: 3000
        repeat: false
        onTriggered: root.armedAction = ""
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible
        onActivated: root.closePanel()
    }

    // ---- ortak bileşenler --------------------------------------
    component Toggle: Rectangle {
        id: toggle
        property bool checked: false
        signal toggled()
        width: 40; height: 22; radius: 11
        color: checked ? root.accent : "#1F1F24"
        border.color: checked ? root.accent : root.border
        border.width: 1
        Rectangle {
            x: toggle.checked ? parent.width - width - 2 : 2
            y: 2; width: 18; height: 18; radius: 9
            color: toggle.checked ? "#0A0A0C" : root.textColor
            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: toggle.toggled()
        }
    }

    component CapsuleSlider: Item {
        id: cs
        property real value: 0
        property string iconFile: ""
        signal moved(real v)
        height: 26

        Rectangle {
            anchors.fill: parent
            radius: 13
            color: "#1A1A1F"
            border.color: root.border
            border.width: 1
        }
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(0, Math.min(parent.width, parent.width * Math.max(0, Math.min(1, cs.value))))
            radius: 13
            color: root.accent
        }
        ColorizedIcon {
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            source: cs.iconFile.indexOf("/") >= 0 ? cs.iconFile : root._icon + cs.iconFile
            iconSize: 13
            iconColor: (cs.value * cs.width > 20) ? "#0A0A0C" : "#E4E4E8"
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => cs.moved(Math.max(0, Math.min(1, mouse.x / Math.max(1, cs.width))))
            onPositionChanged: (mouse) => {
                if (pressed)
                    cs.moved(Math.max(0, Math.min(1, mouse.x / Math.max(1, cs.width))))
            }
        }
    }

    component BentoRow: Rectangle {
        id: row
        property string iconFile: ""
        property string title: ""
        property string status: ""
        property bool active: false
        signal toggled()
        signal opened()
        height: 48
        radius: 8
        color: rowMouse.containsMouse ? root.hover : "transparent"

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.opened()
        }

        Rectangle {
            id: badge
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 26; height: 26; radius: 13
            color: row.active ? root.accent : "#1F1F24"

            ColorizedIcon {
                anchors.centerIn: parent
                source: row.iconFile.indexOf("/") >= 0 ? row.iconFile : root._icon + row.iconFile
                iconSize: 14
                iconColor: row.active ? "#0A0A0C" : root.mutedColor
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: row.toggled()
            }
        }

        Column {
            x: 40
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 62
            spacing: 1
            Text {
                width: parent.width
                text: row.title
                color: root.brightColor
                font.pixelSize: 11
                font.bold: true
                font.family: root.fontFamily
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: row.status
                color: root.mutedColor
                font.pixelSize: 9
                font.family: root.fontFamily
                elide: Text.ElideRight
            }
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "›"
            color: root.mutedColor
            font.pixelSize: 14
            font.family: root.fontFamily
        }
    }

    component DetailHeader: Item {
        id: dh
        property string title: ""
        signal back()
        height: 30
        Rectangle {
            width: 24; height: 24; radius: 7
            anchors.verticalCenter: parent.verticalCenter
            color: backMouse.containsMouse ? root.hover : "transparent"
            Text {
                anchors.centerIn: parent
                text: "←"
                color: root.textColor
                font.pixelSize: 14
                font.family: root.fontFamily
            }
            MouseArea {
                id: backMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: dh.back()
            }
        }
        Text {
            x: 34
            anchors.verticalCenter: parent.verticalCenter
            text: dh.title
            color: root.brightColor
            font.pixelSize: 13
            font.bold: true
            font.family: root.fontFamily
        }
    }

    component PowerAction: Rectangle {
        id: pa
        property string iconFile: ""
        property string labelText: ""
        property string action: ""
        property bool armed: false
        Layout.fillWidth: true
        Layout.preferredHeight: 120
        radius: 12
        color: paMouse.containsMouse || pa.armed ? root.hover : root.card
        border.color: pa.armed ? root.accent : root.border
        border.width: 1
        Column {
            anchors.centerIn: parent
            spacing: 6
            ColorizedIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                source: root._icon + pa.iconFile
                iconSize: 22
                iconColor: pa.armed ? root.accent : root.textColor
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: pa.armed ? "Emin misin?" : pa.labelText
                color: pa.armed ? root.accent : root.textColor
                font.pixelSize: pa.armed ? 9 : 10
                font.bold: pa.armed
                font.family: root.fontFamily
            }
        }
        MouseArea {
            id: paMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root._power(pa.action)
        }
    }

    // ---- zemin -------------------------------------------------
    Rectangle {
        anchors.fill: parent
        radius: 20
        color: "#0A0A0C"
        border.color: root.border
        border.width: 1
    }

    // ============================================================
    // HOME — Bento Grid
    // ============================================================
    Item {
        anchors.fill: parent
        visible: root.page === "home"

        // Sol bağlantı kartı
        Rectangle {
            x: 12; y: 12; width: 190; height: 160
            radius: 16
            color: root.card
            border.color: root.border
            border.width: 1

            Column {
                x: 4; y: 8
                width: 182
                spacing: 0

                BentoRow {
                    width: parent.width
                    iconFile: NetworkService.wifiEnabled
                        ? (NetworkService.connectedWifi
                            ? NetworkService.wifiSignalIcon(NetworkService.connectedSignal, true)
                            : "network-wireless-signal-none-symbolic.svg")
                        : "network-wireless-signal-none-symbolic.svg"
                    title: "Wi-Fi"
                    status: NetworkService.wifiEnabled
                        ? (NetworkService.connectedSsid || "Ağ seçilmedi")
                        : "Kapalı"
                    active: NetworkService.wifiEnabled
                    onToggled: {
                        NetworkService.toggleWifi()
                        root._cancelWifiPassword()
                    }
                    onOpened: root._gotoPage("wifi")
                }

                BentoRow {
                    width: parent.width
                    iconFile: NetworkService.btEnabled
                        ? (NetworkService.btConnectedCount > 0
                            ? "network-bluetooth-connected-symbolic.svg"
                            : "network-bluetooth-activated-symbolic.svg")
                        : "network-bluetooth-inactive-symbolic.svg"
                    title: "Bluetooth"
                    status: NetworkService.btEnabled
                        ? (NetworkService.btConnectedDevice
                            ? NetworkService.btDisplayName(NetworkService.btConnectedDevice)
                            : "Cihaz seçilmedi")
                        : "Kapalı"
                    active: NetworkService.btEnabled
                    onToggled: NetworkService.toggleBt()
                    onOpened: root._gotoPage("bluetooth")
                }

                BentoRow {
                    width: parent.width
                    iconFile: AppState.dndEnabled
                        ? "notifications-disabled-symbolic.svg"
                        : (AppState.hasNotifs
                            ? "notifications-unread-symbolic.svg"
                            : "notifications-symbolic.svg")
                    title: "Bildirimler"
                    status: AppState.dndEnabled
                        ? "Sessiz"
                        : (root._notifCount > 0 ? root._notifCount + " yeni" : "Temiz")
                    active: AppState.dndEnabled
                    onToggled: root.toggleDnd()
                    onOpened: root._gotoPage("notifications")
                }
            }
        }

        // Sağ üst: Pil kartı
        Rectangle {
            x: 210; y: 12; width: 114; height: 98
            radius: 16
            color: root.card
            border.color: root.border
            border.width: 1

            ColorizedIcon {
                x: 10; y: 10
                source: {
                    var p = Math.round((PowerService.battery?.percentage || 0) * 100)
                    if (PowerService.chargeLimitReached) return root._icon + "battery-limit-symbolic.svg"
                    if (PowerService.onBatteryPower === false) return root._icon + "battery-android-frame-charging.svg"
                    if (p > 90) return root._icon + "battery-android-frame-full.svg"
                    if (p > 50) return root._icon + "battery-android-frame-5.svg"
                    if (p > 20) return root._icon + "battery-android-frame-3.svg"
                    return root._icon + "battery-android-frame-2.svg"
                }
                iconSize: 18
                iconColor: root.accent
            }
            Text {
                x: 34; y: 8
                text: Math.round((PowerService.battery?.percentage || 0) * 100) + "%"
                color: root.brightColor
                font.pixelSize: 18
                font.bold: true
                font.family: root.fontFamily
            }
            Text {
                x: 12; y: 38
                width: 90
                text: PowerService.onBatteryPower ? "Pilde" : "Prizde"
                color: root.mutedColor
                font.pixelSize: 9
                font.family: root.fontFamily
                elide: Text.ElideRight
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                text: "›"
                color: root.mutedColor
                font.pixelSize: 14
                font.family: root.fontFamily
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root._gotoPage("battery")
            }
        }

        // Oto Tasarruf
        Rectangle {
            x: 210; y: 118; width: 54; height: 54
            radius: 14
            color: PowerService.autoBatterySaver ? root.accent : root.card
            border.color: PowerService.autoBatterySaver ? root.accent : root.border
            border.width: 1
            ColorizedIcon {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -7
                source: root._icon + "eco-symbolic.svg"
                iconSize: 17
                iconColor: PowerService.autoBatterySaver ? "#0A0A0C" : root.mutedColor
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 7
                text: "Tasarruf"
                color: PowerService.autoBatterySaver ? "#0A0A0C" : root.mutedColor
                font.pixelSize: 9
                font.family: root.fontFamily
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: PowerService.setAutoBatterySaver(!PowerService.autoBatterySaver)
            }
        }

        // Güç
        Rectangle {
            x: 270; y: 116; width: 54; height: 54
            radius: 14
            color: root.card
            border.color: root.border
            border.width: 1
            ColorizedIcon {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -7
                source: root._icon + "system-shutdown-symbolic.svg"
                iconSize: 18
                iconColor: root.accent
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 7
                text: "Güç"
                color: root.mutedColor
                font.pixelSize: 9
                font.family: root.fontFamily
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root._gotoPage("power")
            }
        }

        // Parlaklık
        Rectangle {
            x: 12; y: 182; width: 312; height: 72
            radius: 16
            color: root.card
            border.color: root.border
            border.width: 1

            Text {
                x: 12; anchors.top: parent.top; anchors.topMargin: 9
                text: "Parlaklık"
                color: root.textColor
                font.pixelSize: 10; font.bold: true
                font.family: root.fontFamily
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 30
                anchors.top: parent.top
                anchors.topMargin: 9
                text: Math.round(BrightnessService.value * 100) + "%"
                color: root.mutedColor
                font.pixelSize: 9
                font.family: root.fontFamily
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.top: parent.top
                anchors.topMargin: 5
                text: "›"
                color: root.mutedColor
                font.pixelSize: 14
                font.family: root.fontFamily
            }
            CapsuleSlider {
                x: 12; y: 36
                width: 288
                value: BrightnessService.value
                iconFile: "brightness-high-symbolic.svg"
                onMoved: (v) => BrightnessService.setValue(v)
            }
            MouseArea {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 34
                cursorShape: Qt.PointingHandCursor
                onClicked: root._gotoPage("brightness")
            }
        }

        // Ses
        Rectangle {
            x: 12; y: 264; width: 312; height: 80
            radius: 16
            color: root.card
            border.color: root.border
            border.width: 1

            Text {
                x: 12; anchors.top: parent.top; anchors.topMargin: 9
                text: "Ses"
                color: root.textColor
                font.pixelSize: 10; font.bold: true
                font.family: root.fontFamily
            }
            Text {
                x: 44; anchors.top: parent.top; anchors.topMargin: 9
                width: 160
                text: root._shortAudioName(AudioService.deviceName)
                color: root.mutedColor
                font.pixelSize: 8
                font.family: root.fontFamily
                elide: Text.ElideRight
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.top: parent.top
                anchors.topMargin: 9
                text: Math.round(AudioService.volume * 100) + "%"
                color: root.mutedColor
                font.pixelSize: 9
                font.family: root.fontFamily
            }
            CapsuleSlider {
                x: 12; y: 42
                width: 252
                value: AudioService.volume
                iconFile: "audio-volume-high-symbolic.svg"
                onMoved: (v) => AudioService.setVolume(v)
            }
            Rectangle {
                x: 274; y: 42; width: 26; height: 26; radius: 13
                color: volMouse.containsMouse ? root.hover : root.card
                border.color: root.border
                border.width: 1
                Text {
                    anchors.centerIn: parent
                    text: "›"
                    color: root.textColor
                    font.pixelSize: 14
                    font.family: root.fontFamily
                }
                MouseArea {
                    id: volMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._gotoPage("volume")
                }
            }
        }
    }

    // ============================================================
    // DETAY SAYFALARI
    // ============================================================
    Item {
        anchors.fill: parent
        visible: root.page !== "home"

        DetailHeader {
            x: 12; y: 12; width: 312
            title: root.page === "wifi" ? "Wi-Fi"
                : root.page === "bluetooth" ? "Bluetooth"
                : root.page === "notifications" ? "Bildirimler"
                : root.page === "volume" ? "Ses"
                : root.page === "brightness" ? "Parlaklık"
                : root.page === "battery" ? "Pil"
                : root.page === "power" ? "Güç" : "Kontrol Merkezi"
            onBack: root._gotoPage("home")
        }

        // ---- Wi-Fi ----
        ColumnLayout {
            visible: root.page === "wifi"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 52
            anchors.bottomMargin: 12
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 7
                ColorizedIcon {
                    source: NetworkService.wifiEnabled
                        ? (NetworkService.connectedWifi
                            ? NetworkService.wifiSignalIcon(NetworkService.connectedSignal, true)
                            : root._icon + "network-wireless-signal-none-symbolic.svg")
                        : root._icon + "network-wireless-signal-none-symbolic.svg"
                    iconSize: 17
                    iconColor: NetworkService.wifiEnabled ? root.accent : root.mutedColor
                }
                Text {
                    Layout.fillWidth: true
                    text: NetworkService.wifiEnabled
                        ? (NetworkService.connectedSsid || "Ağ seçilmedi")
                        : "Wi-Fi Kapalı"
                    color: root.brightColor
                    font.pixelSize: 11; font.bold: true
                    font.family: root.fontFamily
                    elide: Text.ElideRight
                }
                Toggle {
                    checked: NetworkService.wifiEnabled
                    onToggled: {
                        NetworkService.toggleWifi()
                        root._cancelWifiPassword()
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "AĞLAR"
                    color: root.mutedColor
                    font.pixelSize: 9; font.bold: true
                    font.letterSpacing: 0.5
                    font.family: root.fontFamily
                }
                Rectangle {
                    implicitWidth: scanWifiText.implicitWidth + 14
                    implicitHeight: 20; radius: 5
                    color: NetworkService.wifiScanning ? root.accent : root.hover
                    Text {
                        id: scanWifiText
                        anchors.centerIn: parent
                        text: NetworkService.wifiScanning ? "Durdur" : "Tara"
                        color: NetworkService.wifiScanning ? "#0A0A0C" : root.textColor
                        font.pixelSize: 8
                        font.family: root.fontFamily
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NetworkService.setWifiScanning(!NetworkService.wifiScanning)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: root.card
                border.color: root.border
                border.width: 1
                clip: true

                ListView {
                    id: wifiList
                    anchors.fill: parent
                    anchors.margins: 4
                    clip: true
                    spacing: 2
                    model: NetworkService.wifiNetworksSorted
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: 3
                        contentItem: Rectangle {
                            implicitWidth: 3; radius: 1.5
                            color: root.mutedColor; opacity: 0.55
                        }
                    }
                    delegate: Rectangle {
                        id: wifiRow
                        width: wifiList.width
                        height: 36
                        radius: 6
                        color: wifiRowMouse.containsMouse ? root.hover : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6; anchors.rightMargin: 6
                            spacing: 6
                            ColorizedIcon {
                                source: NetworkService.wifiSignalIcon(modelData.signalStrength, modelData.connected)
                                iconSize: 14
                                iconColor: modelData.connected ? root.accent : root.textColor
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name || "?"
                                color: root.textColor
                                font.pixelSize: 10
                                font.family: root.fontFamily
                                elide: Text.ElideRight
                            }
                            Text {
                                text: modelData.connected ? "bağlı"
                                    : NetworkService.wifiIsSecured(modelData) ? "kilitli" : "açık"
                                color: modelData.connected ? root.accent : root.mutedColor
                                font.pixelSize: 8
                                font.family: root.fontFamily
                            }
                            Text {
                                text: modelData.connected ? "Kes"
                                    : modelData.known ? "Unut" : ""
                                color: root.mutedColor
                                font.pixelSize: 8
                                font.family: root.fontFamily
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -3
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (modelData.connected)
                                            NetworkService.disconnectWifi()
                                        else
                                            NetworkService.forgetWifi(modelData)
                                    }
                                }
                            }
                        }
                        MouseArea {
                            id: wifiRowMouse
                            anchors.fill: parent
                            anchors.rightMargin: 34
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._wifiClick(modelData)
                        }
                    }
                }
            }

            RowLayout {
                visible: root.wifiPasswordMode
                Layout.fillWidth: true
                spacing: 6
                TextField {
                    id: wifiPassword
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    leftPadding: 9; rightPadding: 9
                    placeholderText: "Wi-Fi şifresi"
                    echoMode: TextInput.Password
                    color: root.brightColor
                    placeholderTextColor: root.mutedColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
                    background: Rectangle {
                        radius: 7
                        color: "#1A1A1F"
                        border.color: wifiPassword.activeFocus ? root.accent : root.border
                        border.width: 1
                    }
                    onAccepted: root._submitWifi()
                }
                Rectangle {
                    width: 50; height: 30; radius: 7
                    color: root.accent
                    Text {
                        anchors.centerIn: parent
                        text: "Bağlan"
                        color: "#0A0A0C"
                        font.pixelSize: 8; font.bold: true
                        font.family: root.fontFamily
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._submitWifi()
                    }
                }
                Rectangle {
                    width: 26; height: 30; radius: 7
                    color: "#1A1A1F"
                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: root.textColor
                        font.pixelSize: 13
                        font.family: root.fontFamily
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._cancelWifiPassword()
                    }
                }
            }

            Text {
                visible: root.wifiError !== ""
                Layout.fillWidth: true
                text: root.wifiError
                color: root.mutedColor
                font.pixelSize: 8
                wrapMode: Text.Wrap
                font.family: root.fontFamily
            }
        }

        // ---- Bluetooth ----
        ColumnLayout {
            visible: root.page === "bluetooth"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 52
            anchors.bottomMargin: 12
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 7
                ColorizedIcon {
                    source: NetworkService.btEnabled
                        ? (NetworkService.btConnectedCount > 0
                            ? root._icon + "network-bluetooth-connected-symbolic.svg"
                            : root._icon + "network-bluetooth-activated-symbolic.svg")
                        : root._icon + "network-bluetooth-inactive-symbolic.svg"
                    iconSize: 17
                    iconColor: NetworkService.btEnabled ? root.accent : root.mutedColor
                }
                Text {
                    Layout.fillWidth: true
                    text: NetworkService.btEnabled
                        ? (NetworkService.btConnectedDevice
                            ? NetworkService.btDisplayName(NetworkService.btConnectedDevice)
                            : "Bluetooth Açık")
                        : "Bluetooth Kapalı"
                    color: root.brightColor
                    font.pixelSize: 11; font.bold: true
                    font.family: root.fontFamily
                    elide: Text.ElideRight
                }
                Toggle {
                    checked: NetworkService.btEnabled
                    onToggled: NetworkService.toggleBt()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "CİHAZLAR"
                    color: root.mutedColor
                    font.pixelSize: 9; font.bold: true
                    font.letterSpacing: 0.5
                    font.family: root.fontFamily
                }
                Rectangle {
                    implicitWidth: scanBtText.implicitWidth + 14
                    implicitHeight: 20; radius: 5
                    color: NetworkService.btDiscovering ? root.accent : root.hover
                    Text {
                        id: scanBtText
                        anchors.centerIn: parent
                        text: NetworkService.btDiscovering ? "Durdur" : "Tara"
                        color: NetworkService.btDiscovering ? "#0A0A0C" : root.textColor
                        font.pixelSize: 8
                        font.family: root.fontFamily
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NetworkService.setBtScanning(!NetworkService.btDiscovering)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: root.card
                border.color: root.border
                border.width: 1
                clip: true

                ListView {
                    id: btList
                    anchors.fill: parent
                    anchors.margins: 4
                    clip: true
                    spacing: 2
                    model: NetworkService.btEnabled ? NetworkService.btDevicesSorted : []
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: 3
                        contentItem: Rectangle {
                            implicitWidth: 3; radius: 1.5
                            color: root.mutedColor; opacity: 0.55
                        }
                    }
                    delegate: Rectangle {
                        id: btRow
                        width: btList.width
                        height: 38
                        radius: 6
                        color: btRowMouse.containsMouse || modelData.connected ? root.hover : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6; anchors.rightMargin: 6
                            spacing: 6
                            ColorizedIcon {
                                source: NetworkService.btIconSource(modelData)
                                iconSize: 14
                                iconColor: modelData.connected ? root.accent : root.textColor
                            }
                            Text {
                                Layout.fillWidth: true
                                text: NetworkService.btDisplayName(modelData)
                                color: root.textColor
                                font.pixelSize: 10
                                font.family: root.fontFamily
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: NetworkService.btBatteryPct(modelData) >= 0
                                text: Math.max(0, NetworkService.btBatteryPct(modelData)) + "%"
                                color: root.mutedColor
                                font.pixelSize: 8
                                font.family: root.fontFamily
                            }
                            Text {
                                text: modelData.connected ? "bağlı" : "bağlan"
                                color: modelData.connected ? root.accent : root.mutedColor
                                font.pixelSize: 8
                                font.family: root.fontFamily
                            }
                            Text {
                                visible: modelData.connected
                                text: "Kes"
                                color: root.mutedColor
                                font.pixelSize: 8
                                font.family: root.fontFamily
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -3
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.connectBt(modelData)
                                }
                            }
                            Text {
                                text: modelData.paired ? "Unut" : ""
                                color: root.mutedColor
                                font.pixelSize: 8
                                font.family: root.fontFamily
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -3
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.forgetBt(modelData)
                                }
                            }
                        }
                        MouseArea {
                            id: btRowMouse
                            anchors.fill: parent
                            anchors.rightMargin: modelData.connected ? 70 : 34
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!modelData.connected)
                                    NetworkService.connectBt(modelData)
                            }
                        }
                    }
                }
            }
        }

        // ---- Bildirimler ----
        ColumnLayout {
            visible: root.page === "notifications"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 52
            anchors.bottomMargin: 12
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: AppState.dndEnabled ? "RAHATSIZ ETMEYİN AÇIK" : "BİLDİRİMLER"
                    color: root.mutedColor
                    font.pixelSize: 9; font.bold: true
                    font.letterSpacing: 0.5
                    font.family: root.fontFamily
                }
                Text {
                    visible: root._notifCount > 0
                    text: "Temizle"
                    color: root.mutedColor
                    font.pixelSize: 8
                    font.family: root.fontFamily
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clearAll()
                    }
                }
                Toggle {
                    checked: AppState.dndEnabled
                    onToggled: root.toggleDnd()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: root.card
                border.color: root.border
                border.width: 1
                clip: true

                ListView {
                    id: notifList
                    anchors.fill: parent
                    anchors.margins: 4
                    clip: true
                    spacing: 2
                    model: root.notificationModel
                    boundsBehavior: Flickable.StopAtBounds
                    visible: root._notifCount > 0
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: 3
                        contentItem: Rectangle {
                            implicitWidth: 3; radius: 1.5
                            color: root.mutedColor; opacity: 0.55
                        }
                    }
                    delegate: Rectangle {
                        width: notifList.width
                        height: 46
                        radius: 6
                        color: notifMouse.containsMouse ? root.hover : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 7; anchors.rightMargin: 7
                            spacing: 6
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: model.summary || "Bildirim"
                                    color: root.textColor
                                    font.pixelSize: 10; font.bold: true
                                    font.family: root.fontFamily
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: (model.body || "") !== ""
                                    text: model.body || ""
                                    color: root.mutedColor
                                    font.pixelSize: 8
                                    font.family: root.fontFamily
                                    elide: Text.ElideRight
                                }
                            }
                            Text {
                                text: "×"
                                color: root.mutedColor
                                font.pixelSize: 14
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -3
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.dismissNotif(model.id)
                                }
                            }
                        }
                        MouseArea {
                            id: notifMouse
                            anchors.fill: parent
                            anchors.rightMargin: 26
                            hoverEnabled: true
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: root._notifCount === 0
                    text: "Bildirim yok"
                    color: root.mutedColor
                    font.pixelSize: 9
                    font.family: root.fontFamily
                }
            }
        }

        // ---- Ses ----
        ColumnLayout {
            visible: root.page === "volume"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 52
            anchors.bottomMargin: 12
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 7
                ColorizedIcon {
                    source: AudioService.muted ? root._icon + "audio-volume-muted-symbolic.svg"
                        : root._icon + "audio-volume-high-symbolic.svg"
                    iconSize: 17
                    iconColor: AudioService.muted ? root.mutedColor : root.accent
                }
                Text {
                    Layout.fillWidth: true
                    text: root._shortAudioName(AudioService.deviceName)
                    color: root.textColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
                    elide: Text.ElideRight
                }
                Text {
                    text: Math.round(AudioService.volume * 100) + "%"
                    color: root.mutedColor
                    font.pixelSize: 9; font.bold: true
                    font.family: root.fontFamily
                }
                Rectangle {
                    width: 26; height: 24; radius: 6
                    color: root.hover
                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: AudioService.muted ? root._icon + "audio-volume-muted-symbolic.svg"
                            : root._icon + "audio-volume-high-symbolic.svg"
                        iconSize: 13
                        iconColor: root.textColor
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: AudioService.toggleMute()
                    }
                }
            }
            LevelSlider {
                Layout.fillWidth: true
                theme: root.theme
                value: AudioService.volume
                muted: AudioService.muted
                onMoved: function(v) { AudioService.setVolume(v) }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 7
                ColorizedIcon {
                    source: AudioService.micMuted
                        ? root._icon + "microphone-sensitivity-muted-symbolic.svg"
                        : root._icon + "microphone-sensitivity-high-symbolic.svg"
                    iconSize: 16
                    iconColor: AudioService.micMuted ? root.mutedColor : root.accent
                }
                Text {
                    Layout.fillWidth: true
                    text: root._shortDeviceName(AudioService.defaultInput, true)
                    color: root.textColor
                    font.pixelSize: 9
                    font.family: root.fontFamily
                    elide: Text.ElideRight
                }
                Rectangle {
                    width: 26; height: 22; radius: 5
                    color: root.hover
                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: AudioService.micMuted
                            ? root._icon + "microphone-sensitivity-muted-symbolic.svg"
                            : root._icon + "microphone-sensitivity-high-symbolic.svg"
                        iconSize: 12
                        iconColor: root.textColor
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: AudioService.toggleMicMute()
                    }
                }
            }
            LevelSlider {
                Layout.fillWidth: true
                showValue: true
                theme: root.theme
                value: AudioService.micVolume
                muted: AudioService.micMuted
                onMoved: function(v) { AudioService.setMicVolume(v) }
            }

            Text {
                Layout.fillWidth: true
                text: "ÇIKIŞ"
                color: root.mutedColor
                font.pixelSize: 8; font.bold: true
                font.letterSpacing: 0.5
                font.family: root.fontFamily
            }
            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                contentWidth: outRow.implicitWidth
                contentHeight: height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Row {
                    id: outRow
                    spacing: 4
                    Repeater {
                        model: AudioService.outputDevices
                        DeviceChip {
                            theme: root.theme
                            label: root._shortDeviceName(modelData, false)
                            selected: AudioService.defaultOutput === modelData
                            onClicked: AudioService.setDefaultOutput(modelData)
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: "GİRİŞ"
                color: root.mutedColor
                font.pixelSize: 8; font.bold: true
                font.letterSpacing: 0.5
                font.family: root.fontFamily
            }
            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                contentWidth: inRow.implicitWidth
                contentHeight: height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Row {
                    id: inRow
                    spacing: 4
                    Repeater {
                        model: AudioService.inputDevices
                        DeviceChip {
                            theme: root.theme
                            label: root._shortDeviceName(modelData, true)
                            selected: AudioService.defaultInput === modelData
                            onClicked: AudioService.setDefaultInput(modelData)
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: "UYGULAMALAR"
                color: root.mutedColor
                font.pixelSize: 8; font.bold: true
                font.letterSpacing: 0.5
                font.family: root.fontFamily
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: root.card
                border.color: root.border
                border.width: 1
                clip: true

                ListView {
                    id: appList
                    anchors.fill: parent
                    anchors.margins: 4
                    clip: true
                    spacing: 2
                    model: AudioService.appStreams
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: 3
                        contentItem: Rectangle {
                            implicitWidth: 3; radius: 1.5
                            color: root.mutedColor; opacity: 0.55
                        }
                    }
                    delegate: Item {
                        width: appList.width
                        height: 58
                        RowLayout {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 28
                            anchors.leftMargin: 4; anchors.rightMargin: 4
                            spacing: 6
                            Text {
                                Layout.fillWidth: true
                                text: modelData ? String(modelData.name) : ""
                                color: root.textColor
                                font.pixelSize: 9
                                font.family: root.fontFamily
                                elide: Text.ElideRight
                            }
                            Text {
                                text: modelData && modelData.audio
                                    ? (modelData.audio.muted ? "Sessiz" : Math.round(modelData.audio.volume * 100) + "%")
                                    : ""
                                color: root.mutedColor
                                font.pixelSize: 8
                                font.family: root.fontFamily
                            }
                            Rectangle {
                                width: 24; height: 20; radius: 5
                                color: root.hover
                                ColorizedIcon {
                                    anchors.centerIn: parent
                                    source: modelData && modelData.audio && modelData.audio.muted
                                        ? root._icon + "audio-volume-muted-symbolic.svg"
                                        : root._icon + "audio-volume-high-symbolic.svg"
                                    iconSize: 11
                                    iconColor: root.textColor
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: AudioService.toggleAppMute(modelData)
                                }
                            }
                        }
                        LevelSlider {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 4; anchors.rightMargin: 4
                            height: 24
                            theme: root.theme
                            value: modelData && modelData.audio ? modelData.audio.volume : 0
                            muted: modelData && modelData.audio ? modelData.audio.muted : false
                            onMoved: function(v) { AudioService.setAppVolume(modelData, v) }
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: AudioService.appStreams.length === 0
                    text: "Aktif uygulama sesi yok"
                    color: root.mutedColor
                    font.pixelSize: 9
                    font.family: root.fontFamily
                }
            }
        }

        // ---- Parlaklık ----
        ColumnLayout {
            visible: root.page === "brightness"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 52
            anchors.bottomMargin: 12
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "Birlikte ayarla"
                    color: root.mutedColor
                    font.pixelSize: 9
                    font.family: root.fontFamily
                }
                Toggle {
                    checked: root.brightSync
                    onToggled: root.brightSync = !root.brightSync
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        ColorizedIcon {
                            source: root._icon + "computer-symbolic.svg"
                            iconSize: 17
                            iconColor: root.accent
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: root._screenName()
                                color: root.textColor
                                font.pixelSize: 11; font.bold: true
                                font.family: root.fontFamily
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "Dahili ekran"
                                color: root.mutedColor
                                font.pixelSize: 8
                                font.family: root.fontFamily
                                elide: Text.ElideRight
                            }
                        }
                        Text {
                            text: Math.round(BrightnessService.value * 100) + "%"
                            color: root.brightColor
                            font.pixelSize: 15; font.bold: true
                            font.family: root.fontFamily
                        }
                    }
                    Item { Layout.fillHeight: true }
                    LevelSlider {
                        Layout.fillWidth: true
                        theme: root.theme
                        value: BrightnessService.value
                        onMoved: function(v) {
                            if (root.brightSync && BrightnessService.externalAvailable)
                                BrightnessService.setBoth(v)
                            else
                                BrightnessService.setValue(v)
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: root.card
                border.color: root.border
                border.width: 1
                opacity: BrightnessService.externalAvailable ? 1 : 0.55

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        ColorizedIcon {
                            source: root._icon + "computer-symbolic.svg"
                            iconSize: 17
                            iconColor: BrightnessService.externalAvailable ? root.accent : root.mutedColor
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: BrightnessService.externalName
                                color: BrightnessService.externalAvailable ? root.textColor : root.mutedColor
                                font.pixelSize: 11; font.bold: true
                                font.family: root.fontFamily
                                elide: Text.ElideRight
                            }
                            Text {
                                text: "Harici ekran"
                                color: root.mutedColor
                                font.pixelSize: 8
                                font.family: root.fontFamily
                            }
                        }
                        Text {
                            text: BrightnessService.externalAvailable
                                ? Math.round(BrightnessService.externalValue * 100) + "%" : "yok"
                            color: BrightnessService.externalAvailable ? root.brightColor : root.mutedColor
                            font.pixelSize: 15; font.bold: true
                            font.family: root.fontFamily
                        }
                    }
                    Item { Layout.fillHeight: true }
                    LevelSlider {
                        Layout.fillWidth: true
                        theme: root.theme
                        enabled: BrightnessService.externalAvailable
                        value: BrightnessService.externalValue
                        onMoved: function(v) {
                            if (root.brightSync) BrightnessService.setBoth(v)
                            else BrightnessService.setExternal(v)
                        }
                    }
                }
            }
        }

        // ---- Pil ----
        ColumnLayout {
            visible: root.page === "battery"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 52
            anchors.bottomMargin: 12
            spacing: 7

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ColorizedIcon {
                    source: {
                        var p = Math.round((PowerService.battery?.percentage || 0) * 100)
                        if (PowerService.chargeLimitReached) return root._icon + "battery-limit-symbolic.svg"
                        if (PowerService.onBatteryPower === false) return root._icon + "battery-android-frame-charging.svg"
                        if (p > 90) return root._icon + "battery-android-frame-full.svg"
                        if (p > 50) return root._icon + "battery-android-frame-5.svg"
                        if (p > 20) return root._icon + "battery-android-frame-3.svg"
                        return root._icon + "battery-android-frame-2.svg"
                    }
                    iconSize: 22
                    iconColor: root.accent
                }
                Text {
                    Layout.fillWidth: true
                    text: Math.round((PowerService.battery?.percentage || 0) * 100) + "%"
                    color: root.brightColor
                    font.pixelSize: 22; font.bold: true
                    font.family: root.fontFamily
                }
                Text {
                    text: PowerService.onBatteryPower ? "pilde" : "prizde"
                    color: root.mutedColor
                    font.pixelSize: 9
                    font.family: root.fontFamily
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "ŞARJ SINIRI (%" + PowerService.chargeThreshold + ")"
                    color: root.mutedColor
                    font.pixelSize: 9; font.bold: true
                    font.letterSpacing: 0.4
                    font.family: root.fontFamily
                }
                Toggle {
                    checked: PowerService.chargeLimitEnabled
                    onToggled: PowerService.setChargeLimit(!PowerService.chargeLimitEnabled)
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "OTOMATİK PİL TASARRUFU"
                    color: root.mutedColor
                    font.pixelSize: 9; font.bold: true
                    font.letterSpacing: 0.4
                    font.family: root.fontFamily
                }
                Toggle {
                    checked: PowerService.autoBatterySaver
                    onToggled: PowerService.setAutoBatterySaver(!PowerService.autoBatterySaver)
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: root.border; opacity: 0.7 }
            Text {
                Layout.fillWidth: true
                text: "GÜÇ MODU"
                color: root.mutedColor
                font.pixelSize: 9; font.bold: true
                font.letterSpacing: 0.4
                font.family: root.fontFamily
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: PowerService.modes
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        height: 28
                        radius: 6
                        color: PowerService.mode === modelData ? root.accent : root.card
                        Text {
                            anchors.centerIn: parent
                            text: modelData === "Power Saver" ? "Tasarruf"
                                : modelData === "Performance" ? "Performans"
                                : modelData === "Balanced" ? "Dengeli" : modelData
                            color: PowerService.mode === modelData ? "#0A0A0C" : root.textColor
                            font.pixelSize: 9; font.bold: true
                            font.family: root.fontFamily
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: PowerService.setMode(modelData)
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: "UYKU ZAMANLAYICI"
                color: root.mutedColor
                font.pixelSize: 9; font.bold: true
                font.letterSpacing: 0.4
                font.family: root.fontFamily
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: PowerService.sleepOptions
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        height: 24
                        radius: 5
                        color: PowerService.sleepMinutes === modelData ? root.accent : root.card
                        Text {
                            anchors.centerIn: parent
                            text: modelData === 0 ? "Kapalı" : modelData + " dk"
                            color: PowerService.sleepMinutes === modelData ? "#0A0A0C" : root.textColor
                            font.pixelSize: 8
                            font.family: root.fontFamily
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: PowerService.setSleepMinutes(modelData)
                        }
                    }
                }
            }
            Item { Layout.fillHeight: true }
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: root.border
                opacity: 0.7
                visible: root._batteryHealthText !== "—" || root._batteryTimeText !== "—"
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 22
                visible: root._batteryHealthText !== "—" || root._batteryTimeText !== "—"
                ColumnLayout {
                    spacing: 1
                    visible: root._batteryHealthText !== "—"
                    Text {
                        text: "PİL SAĞLIĞI"
                        color: root.mutedColor
                        font.pixelSize: 8; font.bold: true
                        font.letterSpacing: 0.4
                        font.family: root.fontFamily
                    }
                    Text {
                        text: root._batteryHealthText
                        color: root.textColor
                        font.pixelSize: 11; font.bold: true
                        font.family: root.fontFamily
                    }
                }
                ColumnLayout {
                    spacing: 1
                    visible: root._batteryTimeText !== "—"
                    Text {
                        text: PowerService.onBatteryPower ? "KALAN SÜRE" : "DOLUM SÜRESİ"
                        color: root.mutedColor
                        font.pixelSize: 8; font.bold: true
                        font.letterSpacing: 0.4
                        font.family: root.fontFamily
                    }
                    Text {
                        text: root._batteryTimeText
                        color: root.textColor
                        font.pixelSize: 11; font.bold: true
                        font.family: root.fontFamily
                    }
                }
                Item { Layout.fillWidth: true }
            }
        }

        // ---- Güç ----
        GridLayout {
            visible: root.page === "power"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 52
            anchors.bottomMargin: 12
            columns: 2
            columnSpacing: 8
            rowSpacing: 8

            PowerAction {
                iconFile: "system-lock-screen-symbolic.svg"
                labelText: "Kilit"
                action: "lock"
            }
            PowerAction {
                iconFile: "system-suspend-symbolic.svg"
                labelText: "Uyku"
                action: "suspend"
            }
            PowerAction {
                iconFile: "system-reboot-symbolic.svg"
                labelText: "Yeniden Başlat"
                action: "reboot"
                armed: root.armedAction === "reboot"
            }
            PowerAction {
                iconFile: "system-shutdown-symbolic.svg"
                labelText: "Kapat"
                action: "poweroff"
                armed: root.armedAction === "poweroff"
            }
        }
    }
}
