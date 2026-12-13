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

    readonly property color card: theme ? theme.empty : "#141418"
    readonly property color hover: theme ? theme.hover : "#1A1A1F"
    readonly property color border: theme ? theme.border : "#26262B"
    readonly property color accent: theme ? theme.accentBright : "#E4E4E8"
    readonly property color textColor: "#E4E4E8"
    readonly property color brightColor: theme ? theme.textBright : "#F0F0F4"
    readonly property color mutedColor: "#9A9AA2"
    readonly property string _icon: Quickshell.shellDir + "/assets/icons/"
    readonly property string fontFamily: theme ? theme.fontFamily : "Inter"
    readonly property int _notifCount: notificationModel ? notificationModel.count : 0

    property string page: "home"
    property string _prevPage: "home"
    property int _slideDir: 1
    property bool wifiPasswordMode: false
    property var pendingWifi: null
    property string wifiError: ""
    property bool brightSync: true
    property string armedAction: ""

    readonly property int pageHeight: AppState.controlCenterPageHeight(page)

    function _pageIndex(p) {
        switch (p) {
            case "home": return 0
            case "wifi": return 1
            case "bluetooth": return 2
            case "notifications": return 3
            case "volume": return 4
            case "brightness": return 5
            case "battery": return 6
            case "power": return 7
            default: return 0
        }
    }

    onPageHeightChanged: if (visible) AppState.controlCenterHeight = pageHeight
    onPageChanged: {
        AppState.controlCenterPage = page
        AppState.controlCenterHeight = pageHeight
        var from = _pageIndex(_prevPage)
        var to = _pageIndex(page)
        if (from !== to) {
            _slideDir = to > from ? 1 : -1
            pageAnim.restart()
        }
        _prevPage = page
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
            _animateOpen()
        } else {
            _cancelWifiPassword()
            armedAction = ""
            AppState.controlCenterKeyboard = false
            _maybeScan()
            _animateClose()
        }
    }
    onTargetSectionChanged: if (visible) _gotoPage(targetSection)
    onRequestChanged: if (visible) _gotoPage(targetSection)

    function _gotoPage(p) {
        var next = (p === undefined || p === null || p === "") ? "home" : String(p)
        if (next === "audio") next = "volume"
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

    function _animateOpen() {
        capsuleOpenAnim.stop()
        capsuleCloseAnim.stop()
        contentOpenAnim.stop()
        capsule.scale = 0.82
        capsule.y = -8
        capsule.opacity = 1
        pageClip.opacity = 0
        capsuleOpenAnim.start()
        contentOpenAnim.start()
    }

    function _animateClose() {
        capsuleOpenAnim.stop()
        contentOpenAnim.stop()
        capsuleCloseAnim.start()
    }

    function _cancelWifiPassword() {
        wifiPasswordMode = false
        pendingWifi = null
        wifiError = ""
        AppState.controlCenterKeyboard = false
    }

    // Detay sayfası açıkken tara; sayfadan çıkınca taramayı durdur.
    function _maybeScan() {
        if (visible && (page === "wifi" || page === "bluetooth"))
            NetworkService.refreshNow()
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

    function _power(action) {
        if (action === "logout" || action === "reboot" || action === "poweroff") {
            if (armedAction === action) {
                armedAction = ""
                if (action === "logout")
                    Quickshell.execDetached(["hyprctl", "dispatch", "exit"])
                else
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

    ParallelAnimation {
        id: pageAnim
        NumberAnimation {
            target: pageClip
            property: "x"
            from: root._slideDir * 28
            to: 0
            duration: 260
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: pageClip
            property: "opacity"
            from: 0
            to: 1
            duration: 180
            easing.type: Easing.OutCubic
        }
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
        property string iconType: ""
        property bool iconMuted: false
        property bool showIcon: true
        property bool showValue: true
        property real valueRightMargin: 14
        property real valueWidth: 34
        property bool holdWhileDragging: false
        property real localValue: 0
        property bool dragging: false
        readonly property real innerPad: 14
        readonly property real displayValue: (holdWhileDragging && (dragging || holdTimer.running))
            ? localValue : value
        signal moved(real v)
        signal released(real v)

        Timer {
            id: holdTimer
            interval: 400
            repeat: false
        }

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: "#1F1F24"
            border.color: root.border
            border.width: 1
        }
        Rectangle {
            id: fillRect
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(0, Math.min(parent.width, parent.width * Math.max(0, Math.min(1, cs.displayValue))))
            radius: height / 2
            color: root.accent
            Behavior on width {
                enabled: !dragArea.pressed
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }
        }
        ColorizedIcon {
            visible: cs.showIcon && cs.iconType === "brightness"
            x: cs.innerPad
            anchors.verticalCenter: parent.verticalCenter
            source: root._icon + BrightnessService.brightnessIconName(cs.displayValue)
            iconSize: 14
            iconColor: "#E4E4E8"
        }
        ColorizedIcon {
            visible: cs.showIcon && cs.iconType === "volume"
            x: cs.innerPad
            anchors.verticalCenter: parent.verticalCenter
            source: root._icon + AudioService.volumeIconName(cs.displayValue, cs.iconMuted)
            iconSize: 14
            iconColor: "#E4E4E8"
        }
        ColorizedIcon {
            visible: cs.showIcon && cs.iconType === "microphone"
            x: cs.innerPad
            anchors.verticalCenter: parent.verticalCenter
            source: root._icon + (cs.iconMuted ? "mic_off.svg" : "mic.svg")
            iconSize: 14
            iconColor: "#E4E4E8"
        }
        Text {
            visible: cs.showValue
            width: cs.valueWidth
            horizontalAlignment: Text.AlignRight
            anchors.right: parent.right
            anchors.rightMargin: cs.valueRightMargin
            anchors.verticalCenter: parent.verticalCenter
            text: "%" + Math.round(cs.displayValue * 100)
            color: "#E4E4E8"
            font.pixelSize: 10
            font.bold: true
            font.family: root.fontFamily
        }
        // Dolgu altında kalan kısım koyu renge döner (metin/ikon iki katman).
        Item {
            x: 0
            y: 0
            width: fillRect.width
            height: cs.height
            clip: true
            ColorizedIcon {
                visible: cs.showIcon && cs.iconType === "brightness"
                x: cs.innerPad
                anchors.verticalCenter: parent.verticalCenter
                source: root._icon + BrightnessService.brightnessIconName(cs.displayValue)
                iconSize: 14
                iconColor: "#0A0A0C"
            }
            ColorizedIcon {
                visible: cs.showIcon && cs.iconType === "volume"
                x: cs.innerPad
                anchors.verticalCenter: parent.verticalCenter
                source: root._icon + AudioService.volumeIconName(cs.displayValue, cs.iconMuted)
                iconSize: 14
                iconColor: "#0A0A0C"
            }
            ColorizedIcon {
                visible: cs.showIcon && cs.iconType === "microphone"
                x: cs.innerPad
                anchors.verticalCenter: parent.verticalCenter
                source: root._icon + (cs.iconMuted ? "mic_off.svg" : "mic.svg")
                iconSize: 14
                iconColor: "#0A0A0C"
            }
            Text {
                visible: cs.showValue
                x: cs.width - cs.valueRightMargin - cs.valueWidth
                width: cs.valueWidth
                horizontalAlignment: Text.AlignRight
                anchors.verticalCenter: parent.verticalCenter
                text: "%" + Math.round(cs.displayValue * 100)
                color: "#0A0A0C"
                font.pixelSize: 10
                font.bold: true
                font.family: root.fontFamily
            }
        }
        MouseArea {
            id: dragArea
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => {
                var v = Math.max(0, Math.min(1, mouse.x / Math.max(1, cs.width)))
                cs.localValue = v
                cs.dragging = true
                cs.moved(v)
            }
            onPositionChanged: (mouse) => {
                if (pressed) {
                    var v = Math.max(0, Math.min(1, mouse.x / Math.max(1, cs.width)))
                    cs.localValue = v
                    cs.moved(v)
                }
            }
            onReleased: (mouse) => {
                var v = Math.max(0, Math.min(1, mouse.x / Math.max(1, cs.width)))
                cs.localValue = v
                cs.dragging = false
                cs.released(v)
                holdTimer.restart()
            }
            onCanceled: {
                cs.dragging = false
                cs.released(cs.localValue)
                holdTimer.restart()
            }
        }
    }

    component BentoRow: Rectangle {
        id: row
        property string iconKind: ""
        property string title: ""
        property string status: ""
        property bool active: false
        property bool dnd: false
        property bool wifiEnabled: false
        property bool wifiConnected: false
        property real wifiStrength: 0
        property bool btEnabled: false
        property bool btConnected: false
        signal toggled()
        signal opened()
        height: 42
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
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 26; height: 26; radius: 13
            color: row.active ? root.accent : "#1F1F24"

            ColorizedIcon {
                visible: row.iconKind === "wifi"
                anchors.centerIn: parent
                source: root._icon + NetworkService.wifiSignalName(
                    row.wifiStrength, row.wifiConnected, row.wifiEnabled)
                iconSize: 15
                iconColor: row.active ? "#0A0A0C" : "#9A9AA2"
            }
            ColorizedIcon {
                visible: row.iconKind === "bluetooth"
                anchors.centerIn: parent
                source: root._icon + (row.btEnabled ? "bluetooth.svg" : "bluetooth_disabled.svg")
                iconSize: 15
                iconColor: row.active ? "#0A0A0C" : "#9A9AA2"
            }
            ColorizedIcon {
                visible: row.iconKind === "bell"
                anchors.centerIn: parent
                source: root._icon + (row.dnd ? "notifications_off.svg" : "notifications.svg")
                iconSize: 15
                iconColor: row.active ? "#0A0A0C" : "#9A9AA2"
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: row.toggled()
            }
        }

        Column {
            x: 38
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 52
            spacing: 0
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
                font.pixelSize: 10
                font.family: root.fontFamily
                elide: Text.ElideRight
            }
        }

        ColorizedIcon {
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            source: root._icon + "chevron_right.svg"
            iconSize: 14
            iconColor: "#9A9AA2"
        }
    }

    component BentoTile: Rectangle {
        id: tile
        property string tileKind: ""
        property string primary: ""
        property string caption: ""
        property int primarySize: 11
        signal clicked()
        width: 64; height: 64
        radius: 16
        color: tileMouse.containsMouse ? root.hover : root.card
        border.color: root.border
        border.width: 1

        Column {
            anchors.centerIn: parent
            spacing: 1
            Item {
                width: 28
                height: 18
                anchors.horizontalCenter: parent.horizontalCenter

                ColorizedIcon {
                    visible: tile.tileKind === "battery"
                    anchors.centerIn: parent
                    source: root._icon + PowerService.batteryIconName(
                        (PowerService.battery?.percentage || 0) * 100,
                        PowerService.battery ? (PowerService.battery.state === 1 || PowerService.battery.state === 4) : false)
                    iconSize: 18
                    iconColor: PowerService.battery && PowerService.battery.state === 1
                        ? "#34C759"
                        : (PowerService.battery?.percentage || 0) * 100 <= 20 ? "#EF4444" : "#E4E4E8"
                }
                ColorizedIcon {
                    visible: tile.tileKind === "profile"
                    anchors.centerIn: parent
                    source: root._icon + (PowerService.displayMode === "Power Saver" ? "eco.svg"
                        : PowerService.displayMode === "Performance" ? "bolt.svg" : "balance.svg")
                    iconSize: 16
                    iconColor: "#E4E4E8"
                }
                ColorizedIcon {
                    visible: tile.tileKind === "notifications"
                    anchors.centerIn: parent
                    source: root._icon + (AppState.dndEnabled ? "notifications_off.svg" : "notifications.svg")
                    iconSize: 16
                    iconColor: "#E4E4E8"
                }
                ColorizedIcon {
                    visible: tile.tileKind === "power"
                    anchors.centerIn: parent
                    source: root._icon + "power_settings_new.svg"
                    iconSize: 16
                    iconColor: "#E4E4E8"
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: tile.width - 4
                horizontalAlignment: Text.AlignHCenter
                text: tile.primary
                color: root.brightColor
                font.pixelSize: tile.primarySize
                font.bold: true
                font.family: root.fontFamily
                elide: Text.ElideRight
            }
            Text {
                visible: tile.caption !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                width: tile.width - 6
                horizontalAlignment: Text.AlignHCenter
                text: tile.caption
                color: root.mutedColor
                font.pixelSize: 10
                font.family: root.fontFamily
                elide: Text.ElideRight
            }
        }

        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }

    component DetailHeader: Item {
        id: dh
        property string title: ""
        property string actionText: ""
        property bool actionEnabled: true
        property bool showBack: true
        signal back()
        signal action()
        height: 30
        Rectangle {
            visible: dh.showBack
            width: 24; height: 24; radius: 7
            anchors.verticalCenter: parent.verticalCenter
            color: backMouse.containsMouse ? root.hover : "transparent"
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + "arrow_back.svg"
                iconSize: 15
                iconColor: "#E4E4E8"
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
            x: dh.showBack ? 34 : 0
            anchors.verticalCenter: parent.verticalCenter
            width: dh.actionText !== ""
                ? dh.width - (dh.showBack ? 34 : 0) - actionPill.width - 10
                : dh.width - (dh.showBack ? 34 : 0)
            text: dh.title
            color: root.brightColor
            font.pixelSize: 13
            font.bold: true
            font.family: root.fontFamily
            elide: Text.ElideRight
        }
        Rectangle {
            id: actionPill
            visible: dh.actionText !== ""
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 24
            width: actionLabel.implicitWidth + 20
            radius: 12
            color: actionMouse.containsMouse ? root.hover : "#1F1F24"
            border.color: root.border
            border.width: 1
            opacity: dh.actionEnabled ? 1 : 0.45
            Text {
                id: actionLabel
                anchors.centerIn: parent
                text: dh.actionText
                color: root.textColor
                font.pixelSize: 11
                font.family: root.fontFamily
            }
            MouseArea {
                id: actionMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: dh.actionEnabled
                cursorShape: Qt.PointingHandCursor
                onClicked: dh.action()
            }
        }
    }

    component PowerRow: Rectangle {
        id: pr
        property string iconName: ""
        property string labelText: ""
        property string action: ""
        property bool armed: false
        Layout.fillWidth: true
        Layout.preferredHeight: 40
        radius: 14
        color: pr.armed ? root.accent : (prMouse.containsMouse ? root.hover : root.card)
        border.color: pr.armed ? root.accent : root.border
        border.width: 1
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 10
            spacing: 8
            Rectangle {
                width: 26; height: 26; radius: 13
                color: pr.armed ? "#0A0A0C" : "#1F1F24"
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: root._icon + pr.iconName
                    iconSize: 14
                    iconColor: "#E4E4E8"
                }
            }
            Text {
                Layout.fillWidth: true
                text: pr.labelText
                color: pr.armed ? "#0A0A0C" : root.textColor
                font.pixelSize: 12
                font.bold: pr.armed
                font.family: root.fontFamily
                elide: Text.ElideRight
            }
            Text {
                visible: pr.armed
                text: "Emin misin?"
                color: "#0A0A0C"
                font.pixelSize: 10
                font.bold: true
                font.family: root.fontFamily
            }
        }
        MouseArea {
            id: prMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root._power(pr.action)
        }
    }

    // ---- kapsül + sayfa tuvali --------------------------------
    Rectangle {
        id: capsule
        x: 4
        width: 304
        height: root.pageHeight
        radius: 20
        color: "#0A0A0C"
        border.color: root.border
        border.width: 1
        clip: true
        transformOrigin: Item.TopRight
        scale: 0.82
        opacity: 1
        y: -8

        Behavior on height {
            NumberAnimation {
                duration: 400
                easing.type: Easing.OutBack
                easing.overshoot: 1.4
            }
        }

        Item {
            id: pageClip
            x: 0
            y: 0
            width: parent.width
            height: root.pageHeight
        }
    }

    ParallelAnimation {
        id: capsuleOpenAnim
        NumberAnimation {
            target: capsule
            property: "scale"
            from: 0.82
            to: 1
            duration: 400
            easing.type: Easing.OutBack
            easing.overshoot: 1.4
        }
        NumberAnimation {
            target: capsule
            property: "y"
            from: -8
            to: 0
            duration: 400
            easing.type: Easing.OutBack
            easing.overshoot: 1.4
        }
    }

    SequentialAnimation {
        id: contentOpenAnim
        PauseAnimation { duration: 60 }
        NumberAnimation {
            target: pageClip
            property: "opacity"
            from: 0
            to: 1
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    ParallelAnimation {
        id: capsuleCloseAnim
        NumberAnimation {
            target: capsule
            property: "scale"
            from: 1
            to: 0.88
            duration: 160
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: capsule
            property: "opacity"
            from: 1
            to: 0
            duration: 160
            easing.type: Easing.InCubic
        }
    }

    // ============================================================
    // HOME — Bento Grid
    // ============================================================
    Item {
        parent: pageClip
        anchors.fill: parent
        visible: root.page === "home"

        // Üst sol: Wi-Fi / Bluetooth / Rahatsız Etme
        Rectangle {
            x: 10; y: 12; width: 140; height: 136
            radius: 16
            color: root.card
            border.color: root.border
            border.width: 1

            Column {
                x: 5; y: 5
                width: parent.width - 10
                spacing: 0

                BentoRow {
                    width: parent.width
                    iconKind: "wifi"
                    wifiEnabled: NetworkService.wifiEnabled
                    wifiConnected: !!NetworkService.connectedWifi
                    wifiStrength: NetworkService.connectedSignal
                    title: "Wi-Fi"
                    status: NetworkService.wifiStatusText
                    active: NetworkService.wifiEnabled
                    onToggled: {
                        NetworkService.toggleWifi()
                        root._cancelWifiPassword()
                    }
                    onOpened: root._gotoPage("wifi")
                }

                BentoRow {
                    width: parent.width
                    iconKind: "bluetooth"
                    btEnabled: NetworkService.btEnabled
                    btConnected: NetworkService.btConnectedCount > 0
                    title: "Bluetooth"
                    status: NetworkService.btStatusText
                    active: NetworkService.btEnabled
                    onToggled: NetworkService.toggleBt()
                    onOpened: root._gotoPage("bluetooth")
                }

                BentoRow {
                    width: parent.width
                    iconKind: "bell"
                    dnd: AppState.dndEnabled
                    title: "Rahatsız Etme"
                    status: AppState.dndEnabled ? "Sessiz" : "Kapalı"
                    active: AppState.dndEnabled
                    onToggled: root.toggleDnd()
                    onOpened: root._gotoPage("notifications")
                }
            }
        }

        // Üst sağ: 2x2 tam kare
        Column {
            x: 158; y: 12
            width: 136
            spacing: 8

            Row {
                spacing: 8
                BentoTile {
                    tileKind: "battery"
                    primary: PowerService.batteryPercentText
                    caption: PowerService.onBatteryPower ? "Pilde" : "Prizde"
                    primarySize: 12
                    onClicked: root._gotoPage("battery")
                }
                BentoTile {
                    tileKind: "profile"
                    primary: PowerService.modeLabel
                    primarySize: 10
                    onClicked: PowerService.setMode(PowerService.nextMode())
                }
            }
            Row {
                spacing: 8
                BentoTile {
                    tileKind: "notifications"
                    primary: AppState.dndEnabled
                        ? "Sessiz"
                        : (AppState.notifCount > 0 ? AppState.notifCount + " Yeni" : "Temiz")
                    primarySize: 11
                    onClicked: root._gotoPage("notifications")
                }
                BentoTile {
                    tileKind: "power"
                    primary: "Güç"
                    primarySize: 11
                    onClicked: root._gotoPage("power")
                }
            }
        }

        // Parlaklık
        CapsuleSlider {
            x: 10; y: 164
            width: 242; height: 34
            value: BrightnessService.value
            holdWhileDragging: true
            iconType: "brightness"
            onMoved: (v) => BrightnessService.setValue(v)
            onReleased: BrightnessService.flushValue()
        }
        Rectangle {
            x: 260; y: 164; width: 34; height: 34; radius: 17
            color: brightDetail.containsMouse ? root.hover : root.card
            border.color: root.border
            border.width: 1
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + "chevron_right.svg"
                iconSize: 15
                iconColor: "#E4E4E8"
            }
            MouseArea {
                id: brightDetail
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root._gotoPage("brightness")
            }
        }

        // Ses
        CapsuleSlider {
            x: 10; y: 206
            width: 242; height: 34
            value: AudioService.volume
            iconType: "volume"
            iconMuted: AudioService.muted
            onMoved: (v) => AudioService.setVolume(v)
        }
        Rectangle {
            x: 260; y: 206; width: 34; height: 34; radius: 17
            color: volumeDetail.containsMouse ? root.hover : root.card
            border.color: root.border
            border.width: 1
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + "chevron_right.svg"
                iconSize: 15
                iconColor: "#E4E4E8"
            }
            MouseArea {
                id: volumeDetail
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root._gotoPage("volume")
            }
        }
    }

    // ============================================================
    // DETAY SAYFALARI
    // ============================================================
    Item {
        parent: pageClip
        anchors.fill: parent
        visible: root.page !== "home"

        DetailHeader {
            x: 10; y: 12; width: 284
            title: root.page === "wifi" ? "Wi-Fi"
                : root.page === "bluetooth" ? "Bluetooth"
                : root.page === "notifications" ? "Bildirimler"
                : root.page === "volume" ? "Ses"
                : root.page === "brightness" ? "Parlaklık"
                : root.page === "battery" ? "Pil"
                : root.page === "power" ? "Güç" : "Kontrol Merkezi"
            onBack: root._gotoPage("home")
            showBack: !AppState.standalonePage
            actionText: root.page === "notifications" ? "Tümünü Temizle" : ""
            actionEnabled: root._notifCount > 0
            onAction: root.clearAll()
        }

        // ---- Wi-Fi ----
        ColumnLayout {
            visible: root.page === "wifi"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 52
            anchors.bottomMargin: 10
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ColorizedIcon {
                    iconSize: 16
                    source: root._icon + NetworkService.wifiSignalName(
                        NetworkService.connectedSignal,
                        !!NetworkService.connectedWifi,
                        NetworkService.wifiEnabled)
                    iconColor: NetworkService.wifiEnabled && NetworkService.connectedWifi
                        ? root.accent : (NetworkService.wifiEnabled ? "#52525B" : root.mutedColor)
                }
                Text {
                    Layout.fillWidth: true
                    text: NetworkService.wifiStatusText
                    color: root.brightColor
                    font.pixelSize: 11
                    font.bold: true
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
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 0.4
                    font.family: root.fontFamily
                }
                Rectangle {
                    implicitWidth: scanWifiText.implicitWidth + 16
                    implicitHeight: 22
                    radius: 11
                    color: NetworkService.wifiScanning ? root.accent : "#1F1F24"
                    border.color: root.border
                    border.width: 1
                    Text {
                        id: scanWifiText
                        anchors.centerIn: parent
                        text: NetworkService.wifiScanning ? "Durdur" : "Tara"
                        color: NetworkService.wifiScanning ? "#0A0A0C" : root.textColor
                        font.pixelSize: 10
                        font.family: root.fontFamily
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NetworkService.setWifiScanning(!NetworkService.wifiScanning)
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: wifiList
                    anchors.fill: parent
                    clip: true
                    spacing: 6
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
                        height: 52
                        radius: 14
                        color: wifiRowMouse.containsMouse ? root.hover : root.card
                        border.color: root.border
                        border.width: 1
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            ColorizedIcon {
                                iconSize: 16
                                source: root._icon + NetworkService.wifiSignalName(
                                    modelData.signalStrength, modelData.connected, true)
                                iconColor: modelData.connected ? "#E4E4E8" : "#52525B"
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name || "?"
                                    color: root.textColor
                                    font.pixelSize: 11
                                    font.bold: true
                                    font.family: root.fontFamily
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.connected ? "Bağlı"
                                        : NetworkService.wifiIsSecured(modelData) ? "Kilitli" : "Açık"
                                    color: modelData.connected ? root.accent : root.mutedColor
                                    font.pixelSize: 10
                                    font.family: root.fontFamily
                                }
                            }
                            Rectangle {
                                height: 24
                                radius: 12
                                width: wifiAction.implicitWidth + 16
                                color: "#1F1F24"
                                border.color: root.border
                                border.width: 1
                                Text {
                                    id: wifiAction
                                    anchors.centerIn: parent
                                    text: modelData.connected ? "Kes" : "Bağlan"
                                    color: root.textColor
                                    font.pixelSize: 10
                                    font.family: root.fontFamily
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (modelData.connected)
                                            NetworkService.disconnectWifi()
                                        else
                                            root._wifiClick(modelData)
                                    }
                                }
                            }
                            ColorizedIcon {
                                visible: modelData.known
                                source: root._icon + "delete.svg"
                                iconSize: 14
                                iconColor: "#9A9AA2"
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.forgetWifi(modelData)
                                }
                            }
                        }
                        MouseArea {
                            id: wifiRowMouse
                            anchors.fill: parent
                            anchors.rightMargin: 86
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!modelData.connected)
                                    root._wifiClick(modelData)
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: wifiList.count === 0
                    text: NetworkService.wifiScanning ? "Ağ taranıyor…" : "Ağ bulunamadı"
                    color: root.mutedColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
                }
            }

            RowLayout {
                visible: root.wifiPasswordMode
                Layout.fillWidth: true
                spacing: 5
                TextField {
                    id: wifiPassword
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    leftPadding: 8; rightPadding: 8
                    placeholderText: "Wi-Fi şifresi"
                    echoMode: TextInput.Password
                    color: root.brightColor
                    placeholderTextColor: root.mutedColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
                    background: Rectangle {
                        radius: 7
                        color: "#1F1F24"
                        border.color: wifiPassword.activeFocus ? root.accent : root.border
                        border.width: 1
                    }
                    onAccepted: root._submitWifi()
                }
                Rectangle {
                    width: 54; height: 30; radius: 7
                    color: root.accent
                    Text {
                        anchors.centerIn: parent
                        text: "Bağlan"
                        color: "#0A0A0C"
                        font.pixelSize: 10
                        font.bold: true
                        font.family: root.fontFamily
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._submitWifi()
                    }
                }
                Rectangle {
                    width: 30; height: 30; radius: 7
                    color: "#1F1F24"
                    border.color: root.border
                    border.width: 1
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
                font.pixelSize: 10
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
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 52
            anchors.bottomMargin: 10
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ColorizedIcon {
                    source: root._icon + (NetworkService.btEnabled ? "bluetooth.svg" : "bluetooth_disabled.svg")
                    iconSize: 16
                    iconColor: NetworkService.btEnabled ? "#E4E4E8" : "#9A9AA2"
                }
                Text {
                    Layout.fillWidth: true
                    text: NetworkService.btStatusText
                    color: root.brightColor
                    font.pixelSize: 11
                    font.bold: true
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
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 0.4
                    font.family: root.fontFamily
                }
                Rectangle {
                    implicitWidth: scanBtText.implicitWidth + 16
                    implicitHeight: 22
                    radius: 11
                    color: NetworkService.btDiscovering ? root.accent : "#1F1F24"
                    border.color: root.border
                    border.width: 1
                    Text {
                        id: scanBtText
                        anchors.centerIn: parent
                        text: NetworkService.btDiscovering ? "Durdur" : "Tara"
                        color: NetworkService.btDiscovering ? "#0A0A0C" : root.textColor
                        font.pixelSize: 10
                        font.family: root.fontFamily
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NetworkService.setBtScanning(!NetworkService.btDiscovering)
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: btList
                    anchors.fill: parent
                    clip: true
                    spacing: 6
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
                        height: 52
                        radius: 14
                        color: btRowMouse.containsMouse ? root.hover : root.card
                        border.color: root.border
                        border.width: 1
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            ColorizedIcon {
                                source: root._icon + NetworkService.btIconName(modelData)
                                iconSize: 16
                                iconColor: modelData.connected ? "#E4E4E8" : "#E4E4E8"
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: NetworkService.btDisplayName(modelData)
                                    color: root.textColor
                                    font.pixelSize: 11
                                    font.bold: true
                                    font.family: root.fontFamily
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: {
                                        var pct = NetworkService.btBatteryPct(modelData)
                                        if (modelData.connected)
                                            return pct >= 0 ? "Bağlı · %" + pct : "Bağlı"
                                        return modelData.paired ? "Eşleşmiş" : "Eşleşmemiş"
                                    }
                                    color: modelData.connected ? root.accent : root.mutedColor
                                    font.pixelSize: 10
                                    font.family: root.fontFamily
                                }
                            }
                            Rectangle {
                                height: 24
                                radius: 12
                                width: btAction.implicitWidth + 16
                                color: "#1F1F24"
                                border.color: root.border
                                border.width: 1
                                Text {
                                    id: btAction
                                    anchors.centerIn: parent
                                    text: modelData.connected ? "Kes" : "Bağlan"
                                    color: root.textColor
                                    font.pixelSize: 10
                                    font.family: root.fontFamily
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.connectBt(modelData)
                                }
                            }
                            ColorizedIcon {
                                visible: modelData.paired
                                source: root._icon + "delete.svg"
                                iconSize: 14
                                iconColor: "#9A9AA2"
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.forgetBt(modelData)
                                }
                            }
                        }
                        MouseArea {
                            id: btRowMouse
                            anchors.fill: parent
                            anchors.rightMargin: 86
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!modelData.connected)
                                    NetworkService.connectBt(modelData)
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: btList.count === 0
                    text: NetworkService.btDiscovering ? "Cihaz taranıyor…" : "Cihaz bulunamadı"
                    color: root.mutedColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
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
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 52
            anchors.bottomMargin: 12
            spacing: 8

            // Rahatsız Etme kapsülü
            Rectangle {
                Layout.fillWidth: true
                height: 40
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8
                    ColorizedIcon {
                        iconSize: 16
                        source: root._icon + (AppState.dndEnabled ? "notifications_off.svg" : "notifications.svg")
                        iconColor: "#E4E4E8"
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Rahatsız Etme"
                        color: root.textColor
                        font.pixelSize: 11
                        font.family: root.fontFamily
                    }
                    Toggle {
                        checked: AppState.dndEnabled
                        onToggled: root.toggleDnd()
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: notifList
                    anchors.fill: parent
                    clip: true
                    spacing: 8
                    model: root.notificationModel
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: 3
                        contentItem: Rectangle {
                            implicitWidth: 3; radius: 1.5
                            color: root.mutedColor; opacity: 0.55
                        }
                    }
                    delegate: NotificationCard {
                        width: notifList.width
                        theme: root.theme
                        summary: model.summary || ""
                        body: model.body || ""
                        urgency: model.urgency || 0
                        cardColor: root.card
                        cornerRadius: 16
                        hoverHighlight: true
                        bodyMaxLines: 2
                        closeAlwaysVisible: false
                        onCloseRequested: root.dismissNotif(model.id)
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: root._notifCount === 0
                    text: "Bildirim yok"
                    color: root.mutedColor
                    font.pixelSize: 10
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
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 52
            anchors.bottomMargin: 10
            spacing: 8

            // Çıkış kartı
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 88
                radius: 16
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 3

                    Text {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16
                        text: root._shortDeviceName(AudioService.defaultOutput, false)
                        color: root.brightColor
                        font.pixelSize: 12
                        font.bold: true
                        font.family: root.fontFamily
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        spacing: 6

                        CapsuleSlider {
                            Layout.fillWidth: true
                            height: 28
                            valueRightMargin: 12
                            value: AudioService.volume
                            iconType: "volume"
                            iconMuted: AudioService.muted
                            onMoved: (v) => AudioService.setVolume(v)
                        }

                        Rectangle {
                            width: 28; height: 28; radius: 14
                            color: AudioService.muted ? root.accent : "#1F1F24"
                            border.color: AudioService.muted ? root.accent : root.border
                            border.width: 1
                            ColorizedIcon {
                                anchors.centerIn: parent
                                iconSize: 15
                                source: root._icon + (AudioService.muted ? "volume_off.svg" : "volume_up.svg")
                                iconColor: AudioService.muted ? "#0A0A0C" : "#E4E4E8"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AudioService.toggleMute()
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        Flickable {
                            anchors.fill: parent
                            contentWidth: outRow.width
                            contentHeight: height
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            Row {
                                id: outRow
                                spacing: 5
                                Repeater {
                                    model: AudioService.outputDevices
                                    delegate: Rectangle {
                                        height: 22
                                        radius: 11
                                        width: chipLabel.implicitWidth + 16
                                        color: AudioService.defaultOutput === modelData
                                            ? root.accent : "#1F1F24"
                                        border.color: root.border
                                        border.width: 1
                                        Text {
                                            id: chipLabel
                                            anchors.centerIn: parent
                                            text: root._shortDeviceName(modelData, false)
                                            color: AudioService.defaultOutput === modelData
                                                ? "#0A0A0C" : root.textColor
                                            font.pixelSize: 10
                                            font.family: root.fontFamily
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: AudioService.setDefaultOutput(modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Giriş kartı
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 88
                radius: 16
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 3

                    Text {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16
                        text: root._shortDeviceName(AudioService.defaultInput, true)
                        color: root.brightColor
                        font.pixelSize: 12
                        font.bold: true
                        font.family: root.fontFamily
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        spacing: 6

                        CapsuleSlider {
                            Layout.fillWidth: true
                            height: 28
                            valueRightMargin: 12
                            value: AudioService.micVolume
                            iconType: "microphone"
                            iconMuted: AudioService.micMuted
                            onMoved: (v) => AudioService.setMicVolume(v)
                        }

                        Rectangle {
                            width: 28; height: 28; radius: 14
                            color: AudioService.micMuted ? root.accent : "#1F1F24"
                            border.color: AudioService.micMuted ? root.accent : root.border
                            border.width: 1
                            ColorizedIcon {
                                anchors.centerIn: parent
                                iconSize: 15
                                source: root._icon + (AudioService.micMuted ? "mic_off.svg" : "mic.svg")
                                iconColor: AudioService.micMuted ? "#0A0A0C" : "#E4E4E8"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AudioService.toggleMicMute()
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        Flickable {
                            anchors.fill: parent
                            contentWidth: inRow.width
                            contentHeight: height
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            Row {
                                id: inRow
                                spacing: 5
                                Repeater {
                                    model: AudioService.inputDevices
                                    delegate: Rectangle {
                                        height: 22
                                        radius: 11
                                        width: chipLabel2.implicitWidth + 16
                                        color: AudioService.defaultInput === modelData
                                            ? root.accent : "#1F1F24"
                                        border.color: root.border
                                        border.width: 1
                                        Text {
                                            id: chipLabel2
                                            anchors.centerIn: parent
                                            text: root._shortDeviceName(modelData, true)
                                            color: AudioService.defaultInput === modelData
                                                ? "#0A0A0C" : root.textColor
                                            font.pixelSize: 10
                                            font.family: root.fontFamily
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: AudioService.setDefaultInput(modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Uygulamalar kartı
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 16
                color: root.card
                border.color: root.border
                border.width: 1

                ListView {
                    id: appList
                    anchors.fill: parent
                    anchors.margins: 8
                    clip: true
                    spacing: 4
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
                        height: 28
                        Text {
                            width: 76
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData ? String(modelData.name) : ""
                            color: root.textColor
                            font.pixelSize: 11
                            font.family: root.fontFamily
                            elide: Text.ElideRight
                        }
                        CapsuleSlider {
                            x: 82
                            width: parent.width - 82
                            height: 28
                            showIcon: false
                            valueRightMargin: 12
                            value: modelData && modelData.audio ? modelData.audio.volume : 0
                            onMoved: (v) => AudioService.setAppVolume(modelData, v)
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: AudioService.appStreams.length === 0
                    text: "Aktif uygulama sesi yok"
                    color: root.mutedColor
                    font.pixelSize: 10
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
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 52
            anchors.bottomMargin: 4
            spacing: 4

            Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        text: "Tüm Ekranları Birlikte Ayarla"
                        color: root.brightColor
                        font.pixelSize: 11
                        font.family: root.fontFamily
                        elide: Text.ElideRight
                    }
                    Toggle {
                        checked: root.brightSync
                        onToggled: root.brightSync = !root.brightSync
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 72
                radius: 16
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18
                        spacing: 7
                        ColorizedIcon {
                            source: root._icon + "monitor.svg"
                            iconSize: 15
                            iconColor: "#E4E4E8"
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Dahili Ekran"
                            color: root.brightColor
                            font.pixelSize: 11
                            font.bold: true
                            font.family: root.fontFamily
                            elide: Text.ElideRight
                        }
                        Text {
                            text: "%" + Math.round(BrightnessService.value * 100)
                            color: root.brightColor
                            font.pixelSize: 11
                            font.bold: true
                            font.family: root.fontFamily
                        }
                    }

                    CapsuleSlider {
                        Layout.fillWidth: true
                        height: 28
                        showIcon: false
                        showValue: false
                        value: BrightnessService.value
                        holdWhileDragging: true
                        onMoved: (v) => {
                            if (root.brightSync && BrightnessService.externalAvailable)
                                BrightnessService.setBoth(v)
                            else
                                BrightnessService.setValue(v)
                        }
                        onReleased: {
                            if (root.brightSync && BrightnessService.externalAvailable)
                                BrightnessService.flushBoth()
                            else
                                BrightnessService.flushValue()
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 72
                radius: 16
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18
                        spacing: 7
                        ColorizedIcon {
                            source: root._icon + "monitor.svg"
                            iconSize: 15
                            iconColor: BrightnessService.externalAvailable ? "#E4E4E8" : "#9A9AA2"
                        }
                        Text {
                            Layout.fillWidth: true
                            text: BrightnessService.externalName || "Harici Monitör"
                            color: BrightnessService.externalAvailable ? root.brightColor : root.mutedColor
                            font.pixelSize: 11
                            font.bold: true
                            font.family: root.fontFamily
                            elide: Text.ElideRight
                        }
                        Text {
                            text: BrightnessService.externalAvailable
                                ? "%" + Math.round(BrightnessService.externalValue * 100) : "—"
                            color: BrightnessService.externalAvailable ? root.brightColor : root.mutedColor
                            font.pixelSize: 11
                            font.bold: true
                            font.family: root.fontFamily
                        }
                    }

                    CapsuleSlider {
                        Layout.fillWidth: true
                        height: 28
                        showIcon: false
                        showValue: false
                        enabled: BrightnessService.externalAvailable
                        value: BrightnessService.externalValue
                        holdWhileDragging: true
                        onMoved: (v) => {
                            if (root.brightSync) BrightnessService.setBoth(v)
                            else BrightnessService.setExternal(v)
                        }
                        onReleased: {
                            if (root.brightSync) BrightnessService.flushBoth()
                            else BrightnessService.flushExternal()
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
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 52
            anchors.bottomMargin: 10
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                ColorizedIcon {
                    source: root._icon + PowerService.batteryIconName(
                        (PowerService.battery?.percentage || 0) * 100,
                        PowerService.battery ? (PowerService.battery.state === 1 || PowerService.battery.state === 4) : false)
                    iconSize: 22
                    iconColor: PowerService.battery && PowerService.battery.state === 1
                        ? "#34C759"
                        : (PowerService.battery?.percentage || 0) * 100 <= 20 ? "#EF4444" : "#E4E4E8"
                }
                Text {
                    text: PowerService.batteryPercentText
                    color: root.brightColor
                    font.pixelSize: 20
                    font.bold: true
                    font.family: root.fontFamily
                }
                Rectangle {
                    width: statusLabel.implicitWidth + 16
                    height: 20
                    radius: 10
                    color: "#1F1F24"
                    border.color: root.border
                    border.width: 1
                    Text {
                        id: statusLabel
                        anchors.centerIn: parent
                        text: PowerService.onBatteryPower ? "Pilde" : "Prizde"
                        color: root.textColor
                        font.pixelSize: 10
                        font.family: root.fontFamily
                    }
                }
                Item { Layout.fillWidth: true }
            }

            Text {
                Layout.fillWidth: true
                text: "GÜÇ PROFİLİ"
                color: root.mutedColor
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.4
                font.family: root.fontFamily
            }

            Item {
                id: segment
                Layout.fillWidth: true
                height: 32
                readonly property real segW: (width - 12) / 3
                readonly property int idx: Math.max(0, PowerService.profileOrder.indexOf(PowerService.displayMode))

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: root.card
                }

                Rectangle {
                    x: 3 + segment.idx * (segment.segW + 3)
                    y: 3
                    width: segment.segW
                    height: 26
                    radius: 13
                    color: root.accent
                    Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                }

                Row {
                    x: 3
                    y: 3
                    spacing: 3
                    Repeater {
                        model: PowerService.profileOrder
                        delegate: Item {
                            width: segment.segW
                            height: 26
                            Text {
                                anchors.centerIn: parent
                                text: PowerService.profileLabel(modelData)
                                color: PowerService.displayMode === modelData ? "#0A0A0C" : root.textColor
                                font.pixelSize: 10
                                font.bold: true
                                font.family: root.fontFamily
                                Behavior on color { ColorAnimation { duration: 150 } }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: PowerService.setMode(modelData)
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: "transparent"
                    border.color: root.border
                    border.width: 1
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 48
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.topMargin: 10
                    anchors.bottomMargin: 10
                    spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: PowerService.chargeLimitEnabled
                                ? "Şarj Sınırı (%" + PowerService.chargeThreshold + ")"
                                : "Şarj Sınırı"
                            color: root.textColor
                            font.pixelSize: 11
                            font.bold: true
                            font.family: root.fontFamily
                        }
                        Text {
                            Layout.fillWidth: true
                            text: PowerService.chargeLimitEnabled
                                ? "Pil %" + PowerService.chargeThreshold + "'de şarjı durdurur"
                                : "Kapalı — pil tam şarj olur"
                            color: root.mutedColor
                            font.pixelSize: 10
                            font.family: root.fontFamily
                            elide: Text.ElideRight
                        }
                    }
                    Toggle {
                        checked: PowerService.chargeLimitEnabled
                        onToggled: PowerService.setChargeLimit(!PowerService.chargeLimitEnabled)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 60
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.topMargin: 10
                    anchors.bottomMargin: 10
                    spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: "Pilde Otomatik Tasarruf"
                            color: root.textColor
                            font.pixelSize: 11
                            font.bold: true
                            font.family: root.fontFamily
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Pilden çıkınca otomatik Tasarruf moduna geçer"
                            color: root.mutedColor
                            font.pixelSize: 10
                            font.family: root.fontFamily
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                        }
                    }
                    Toggle {
                        checked: PowerService.autoBatterySaver
                        onToggled: PowerService.setAutoBatterySaver(!PowerService.autoBatterySaver)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 64
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18
                        spacing: 8
                        Text {
                            Layout.fillWidth: true
                            text: "Uyku Zamanlayıcı"
                            color: root.textColor
                            font.pixelSize: 11
                            font.family: root.fontFamily
                            elide: Text.ElideRight
                        }
                        Text {
                            text: PowerService.sleepMinutes === 0
                                ? "Kapalı" : PowerService.sleepMinutes + " dk"
                            color: root.mutedColor
                            font.pixelSize: 10
                            font.family: root.fontFamily
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        spacing: 3
                        Repeater {
                            model: PowerService.sleepOptions
                            delegate: Rectangle {
                                Layout.fillWidth: true
                                height: 22
                                radius: 11
                                color: PowerService.sleepMinutes === modelData ? root.accent : "#1F1F24"
                                border.color: root.border
                                border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData === 0 ? "Kapalı" : modelData
                                    color: PowerService.sleepMinutes === modelData ? "#0A0A0C" : root.textColor
                                    font.pixelSize: 10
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
                }
            }
        }

        // ---- Güç ----
        ColumnLayout {
            visible: root.page === "power"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 52
            anchors.bottomMargin: 10
            spacing: 5

            PowerRow {
                iconName: "lock.svg"
                labelText: "Ekranı Kilitle"
                action: "lock"
            }
            PowerRow {
                iconName: "bedtime.svg"
                labelText: "Uyku Modu"
                action: "suspend"
            }
            PowerRow {
                iconName: "logout.svg"
                labelText: "Oturumu Kapat"
                action: "logout"
                armed: root.armedAction === "logout"
            }
            PowerRow {
                iconName: "restart_alt.svg"
                labelText: "Yeniden Başlat"
                action: "reboot"
                armed: root.armedAction === "reboot"
            }
            PowerRow {
                iconName: "power_settings_new.svg"
                labelText: "Bilgisayarı Kapat"
                action: "poweroff"
                armed: root.armedAction === "poweroff"
            }
        }
    }
}
