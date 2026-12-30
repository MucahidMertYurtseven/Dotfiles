// ============================================================
// KONTROL MERKEZİ — 336 px Bento Grid + drill-down sayfalar
// Opak siyah zemin, #131315 kartlar, #262628 çerçeve.
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Widgets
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
    readonly property color card: theme ? theme.empty : "#131315"
    readonly property color hover: theme ? theme.hover : "#1C1C1E"
    readonly property color border: theme ? theme.border : "#262628"
    readonly property color accent: theme ? theme.accentBright : "#E6E6E6"
    readonly property color textColor: "#E6E6E6"
    readonly property color brightColor: theme ? theme.textBright : "#F2F2F2"
    readonly property color mutedColor: "#9C9C9E"
    readonly property string fontFamily: theme ? theme.fontFamily : "Inter"
    readonly property int _notifCount: notificationModel ? notificationModel.count : 0

    property string page: "home"
    property string _pageFrom: "home"
    property int _slideDir: 1
    property real _pageProgress: 1
    property bool _pageAnimating: false
    property bool _opening: false
    property bool _frameTransition: false
    property bool wifiPasswordFocused: false
    readonly property bool textInputFocused: wifiPasswordFocused
    property bool wifiPasswordMode: false
    property var pendingWifi: null
    property string wifiError: ""
    property bool brightSync: true
    property string armedAction: ""

    readonly property int pageHeight: _heightForPage(page)

    // Sağ üst bar ikon sırası (soldan sağa): bildirim, wifi, bluetooth,
    // pil, parlaklık, ses, kontrol merkezi (home), güç.
    function _barOrder(p) {
        switch (p) {
            case "notifications": return 0
            case "wifi": return 1
            case "bluetooth": return 2
            case "battery": return 3
            case "brightness": return 4
            case "volume": return 5
            case "home": return 6
            case "power": return 7
            default: return 6
        }
    }
    function _volumeIconName(volume, maxVolume, muted) {
        var v = Number(volume) || 0
        var m = Number(maxVolume) || 1
        var pct = Math.max(0, Math.min(1, v / Math.max(0.001, m)))
        if (muted || v <= 0) return "audio-volume-muted-symbolic.svg"
        if (pct <= 0.33) return "audio-volume-low-symbolic.svg"
        if (pct <= 0.66) return "audio-volume-medium-symbolic.svg"
        return "audio-volume-high-symbolic.svg"
    }
    function _btDeviceIcon(dev) {
        if (!dev)
            return root._icon + "network-bluetooth-activated-symbolic.svg"
        var ic = String(dev.icon || "").toLowerCase()
        var nm = String(NetworkService.btDisplayName(dev)).toLowerCase()
        if (ic.indexOf("mouse") >= 0 || nm.indexOf("mouse") >= 0 || nm.indexOf("da v2") >= 0)
            return root._icon + "input-mouse-symbolic.svg"
        if (ic.indexOf("keyboard") >= 0 || nm.indexOf("keychron") >= 0 || nm.indexOf("keyboard") >= 0)
            return root._icon + "input-keyboard-symbolic.svg"
        if (ic.indexOf("tv") >= 0 || ic.indexOf("video-display") >= 0
                || nm.indexOf("mibox") >= 0 || nm.indexOf("mi box") >= 0
                || nm.indexOf("chromecast") >= 0 || nm.indexOf("fire tv") >= 0
                || nm.indexOf("apple tv") >= 0 || nm.indexOf("shield") >= 0
                || nm.indexOf("tv") >= 0)
            return root._icon + "device-monitor-symbolic.svg"
        if (ic.indexOf("headset") >= 0 || ic.indexOf("headphone") >= 0 || ic.indexOf("audio") >= 0
                || nm.indexOf("buds") >= 0 || nm.indexOf("qcy") >= 0 || nm.indexOf("melo") >= 0
                || nm.indexOf("headphone") >= 0 || nm.indexOf("kulak") >= 0)
            return root._icon + "audio-headset-symbolic.svg"
        return root._icon + "network-bluetooth-activated-symbolic.svg"
    }
    function _heightForPage(key) {
        if (key === "notifications" && root._notifCount === 0)
            return 214
        if (key === "wifi" || key === "bluetooth") {
            var list = key === "wifi"
                ? NetworkService.wifiNetworksSorted
                : (NetworkService.btEnabled ? NetworkService.btDevicesSorted : [])
            var n = list ? list.length : 0
            var base = 98 + Math.max(1, Math.min(n, 4)) * 52
            if (key === "wifi" && root.wifiPasswordMode)
                base += 38
            return Math.max(200, Math.min(360, base))
        }
        return AppState.controlCenterPageHeight(key)
    }
    function pageX(key) {
        if (_pageAnimating) {
            if (key === page) return _slideDir * pageClip.width * (1 - _pageProgress)
            if (key === _pageFrom) return -_slideDir * pageClip.width * _pageProgress
            return _slideDir * pageClip.width
        }
        return key === page ? 0 : _slideDir * pageClip.width
    }
    function pageOpacity(key) {
        if (_pageAnimating) {
            var p = Math.max(0, Math.min(1, _pageProgress))
            if (key === page) return 0.55 + 0.45 * p
            if (key === _pageFrom) return 1.0 - 0.45 * p
            return 0
        }
        return key === page ? 1 : 0
    }
    function pageVisible(key) {
        return _pageAnimating ? (key === page || key === _pageFrom) : key === page
    }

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
    // Loader ilk kez oluşturulduğunda visible zaten true başlarsa
    // onVisibleChanged sinyali gelmez; açılış akışını burada başlat.
    Component.onCompleted: Qt.callLater(function() {
        if (root.visible && !capsuleOpenAnim.running && !contentOpenAnim.running) {
            root._opening = true
            root._frameTransition = false
            AppState.controlCenterKeyboard = false
            BrightnessService.detectExternal()
            root._gotoPage(root.targetSection || "home")
            root._opening = false
            AppState.controlCenterHeight = root.pageHeight
            root._maybeScan()
            root._animateOpen()
        }
    })

    onVisibleChanged: {
        if (visible) {
            _opening = true
            _frameTransition = false
            AppState.controlCenterKeyboard = false
            BrightnessService.detectExternal()
            _gotoPage(targetSection || "home")
            _opening = false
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
    onTargetSectionChanged: if (visible) _gotoPage(targetSection, true)
    onRequestChanged: if (visible) _gotoPage(targetSection, true)

    function _gotoPage(p, viaBar) {
        var next = (p === undefined || p === null || p === "") ? "home" : String(p)
        if (next === "audio") next = "volume"
        if (next === page) {
            AppState.controlCenterPage = page
            AppState.controlCenterHeight = pageHeight
            return
        }
        var from = page
        if (visible && !_opening) {
            if (viaBar === true) {
                _slideDir = _barOrder(next) > _barOrder(from) ? 1 : -1
            } else if (from === "home" && next !== "home") {
                _slideDir = 1
            } else if (from !== "home" && next === "home") {
                _slideDir = -1
            } else {
                _slideDir = _barOrder(next) >= _barOrder(from) ? 1 : -1
            }
            _pageFrom = from
            _pageProgress = 0
            _pageAnimating = true
            _frameTransition = true
            page = next
            pageAnim.restart()
        } else {
            pageAnim.stop()
            _pageFrom = next
            _pageProgress = 1
            _pageAnimating = false
            _frameTransition = false
            page = next
        }
    }

    function navigateBar(delta) {
        if (!root.visible || delta === 0) return false
        var order = ["notifications", "wifi", "bluetooth", "battery",
            "brightness", "volume", "home", "power"]
        order.sort(function(a, b) { return root._barOrder(a) - root._barOrder(b) })
        var idx = order.indexOf(root.page)
        if (idx < 0) return false
        var nextIdx = (idx + delta + order.length) % order.length
        var next = order[nextIdx]
        if (next === root.page) return false
        root._gotoPage(next, true)
        return true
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
        pageAnim.stop()
        _pageAnimating = false
        _pageProgress = 1
        _pageFrom = page
        _frameTransition = false
        _opening = false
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
                core.send("power_action", { action: action })
            } else {
                armedAction = action
                powerArmTimer.restart()
            }
            return
        }
        if (action === "lock" || action === "suspend")
            core.send("power_action", { action: action })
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

    NumberAnimation {
        id: pageAnim
        target: root
        property: "_pageProgress"
        from: 0; to: 1
        duration: 360
        easing.type: Easing.OutBack
        easing.overshoot: 0.25
        onFinished: {
            root._pageFrom = root.page
            root._pageAnimating = false
            root._pageProgress = 1
        }
    }

    // ---- ortak bileşenler --------------------------------------
    component TrashSlot: Item {
        id: slot
        property bool shown: true
        signal clicked()
        implicitWidth: 20
        implicitHeight: 24
        ColorizedIcon {
            anchors.centerIn: parent
            visible: slot.shown
            source: root._icon + "user-trash-symbolic.svg"
            iconSize: 13
            iconColor: delMouse.pressed ? "#FF453A"
                : (delMouse.containsMouse ? "#E6E6E6" : "#7A7A7E")
        }
        MouseArea {
            id: delMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: slot.shown
            cursorShape: Qt.PointingHandCursor
            onClicked: slot.clicked()
        }
    }

    component ToggleSwitch: Rectangle {
        id: toggle
        property bool checked: false
        signal toggled()
        width: 38; height: 22; radius: 11
        color: checked ? "#2EA043" : "#232327"
        border.color: checked ? "#3FB950" : "#333338"
        border.width: 1
        Rectangle {
            x: toggle.checked ? parent.width - width - 2 : 2
            y: 2; width: 18; height: 18; radius: 9
            color: toggle.checked ? "#F2F2F2" : "#7E7E86"
            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 150 } }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: toggle.toggled()
        }
    }

    component SlimSlider: Item {
        id: sl
        property real value: 0
        property real maxValue: 1
        property bool showValue: true
        property real valueWidth: 40
        property real valueGap: 8
        property string valueText: ""
        property bool holdWhileDragging: false
        property real localValue: 0
        property bool dragging: false
        readonly property real clampedMax: Math.max(0.001, maxValue)
        readonly property real ratio: Math.max(0, Math.min(1, displayValue / clampedMax))
        readonly property real displayValue: (holdWhileDragging && (dragging || holdTimer.running))
            ? localValue : value
        readonly property bool activeHover: railMouse.containsMouse || railMouse.pressed
        signal moved(real v)
        signal released(real v)
        implicitWidth: 120
        implicitHeight: 24

        Timer {
            id: holdTimer
            interval: 400
            repeat: false
        }

        Item {
            id: railArea
            anchors.left: parent.left
            anchors.right: sl.showValue ? valueLabel.left : parent.right
            anchors.rightMargin: sl.showValue ? sl.valueGap : 0
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            opacity: sl.enabled ? 1 : 0.45

            Rectangle {
                id: rail
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: sl.activeHover ? 12 : 10
                radius: height / 2
                color: "#26262A"
                Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                ClippingRectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * sl.ratio
                    radius: parent.radius
                    antialiasing: true
                    color: "#DCDCE2"

                    Rectangle {
                        visible: sl.activeHover
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: 6
                        radius: 1
                        color: "#730A0A0C"
                    }
                }
            }

            MouseArea {
                id: railMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: sl.enabled
                cursorShape: Qt.PointingHandCursor
                function _valueAt(mx) {
                    var w = Math.max(1, rail.width)
                    return Math.max(0, Math.min(1, mx / w)) * sl.clampedMax
                }
                onPressed: (mouse) => {
                    var v = _valueAt(mouse.x)
                    sl.localValue = v
                    sl.dragging = true
                    sl.moved(v)
                }
                onPositionChanged: (mouse) => {
                    if (!pressed) return
                    var v = _valueAt(mouse.x)
                    sl.localValue = v
                    sl.moved(v)
                }
                onReleased: (mouse) => {
                    var v = _valueAt(mouse.x)
                    sl.localValue = v
                    sl.dragging = false
                    sl.released(v)
                    holdTimer.restart()
                }
                onCanceled: {
                    sl.dragging = false
                    sl.released(sl.localValue)
                    holdTimer.restart()
                }
                onWheel: (wheel) => {
                    if (!sl.enabled) {
                        wheel.accepted = true
                        return
                    }
                    var ay = wheel.angleDelta ? wheel.angleDelta.y : 0
                    if (ay === 0) ay = wheel.pixelDelta ? wheel.pixelDelta.y : 0
                    if (ay !== 0) {
                        var step = sl.clampedMax * 0.03
                        var cur = sl.ratio * sl.clampedMax
                        var nv = Math.max(0, Math.min(sl.clampedMax, cur + (ay > 0 ? step : -step)))
                        sl.localValue = nv
                        sl.moved(nv)
                        sl.released(nv)
                        holdTimer.restart()
                    }
                    wheel.accepted = true
                }
            }
        }

        Text {
            id: valueLabel
            visible: sl.showValue
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: sl.valueWidth
            horizontalAlignment: Text.AlignRight
            text: sl.valueText !== "" ? sl.valueText : "%" + Math.round(sl.ratio * 100)
            color: sl.enabled ? "#E6E6E6" : "#7A7A7E"
            font.pixelSize: 10
            font.bold: true
            font.family: root.fontFamily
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
            width: 24; height: 24; radius: 12
            color: row.active ? root.accent : "#1E1E20"

            ColorizedIcon {
                anchors.centerIn: parent
                source: row.iconFile.indexOf("/") >= 0 ? row.iconFile : root._icon + row.iconFile
                iconSize: 12
                iconColor: row.active ? "#0A0A0C" : root.mutedColor
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: row.toggled()
            }
        }

        Column {
            x: 34
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 44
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

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 3
            anchors.verticalCenter: parent.verticalCenter
            text: "›"
            color: root.mutedColor
            font.pixelSize: 13
            font.family: root.fontFamily
        }
    }

    component BentoTile: Rectangle {
        id: tile
        property string iconFile: ""
        property string primary: ""
        property string caption: ""
        property int primarySize: 11
        property bool showBadge: false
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
                anchors.horizontalCenter: parent.horizontalCenter
                width: 14
                height: 14

                ColorizedIcon {
                    anchors.centerIn: parent
                    source: tile.iconFile.indexOf("/") >= 0 ? tile.iconFile : root._icon + tile.iconFile
                    iconSize: 14
                    iconColor: root.accent
                }
                Rectangle {
                    visible: tile.showBadge
                    width: 5; height: 5; radius: 2.5
                    color: "#FF453A"
                    anchors.right: parent.right
                    anchors.rightMargin: -1
                    anchors.top: parent.top
                    anchors.topMargin: -1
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
            color: dh.actionEnabled
                ? (actionMouse.containsMouse ? root.hover : "#1E1E20")
                : "transparent"
            border.color: root.border
            border.width: dh.actionEnabled ? 1 : 0
            opacity: dh.actionEnabled ? 1 : 0.4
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
        property string iconFile: ""
        property string labelText: ""
        property string action: ""
        property bool armed: false
        property bool danger: false
        property bool showSeparator: false
        readonly property bool dangerHover: danger && prMouse.containsMouse && !armed
        width: parent ? parent.width : 100
        height: 40
        radius: 0
        color: pr.armed ? root.accent
            : (pr.dangerHover ? "#1FFF453A"
                : (prMouse.containsMouse ? "#1D1D20" : "transparent"))
        border.width: 0
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 10
            spacing: 8
            Rectangle {
                width: 26; height: 26; radius: 13
                color: pr.armed ? "#0A0A0C" : "#1E1E20"
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: pr.iconFile.indexOf("/") >= 0 ? pr.iconFile : root._icon + pr.iconFile
                    iconSize: 16
                    iconColor: pr.armed ? "#0A0A0C"
                        : (pr.dangerHover ? "#FF6961" : root.textColor)
                }
            }
            Text {
                Layout.fillWidth: true
                text: pr.labelText
                color: pr.armed ? "#0A0A0C"
                    : (pr.dangerHover ? "#FF6961" : root.textColor)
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
        Rectangle {
            visible: pr.showSeparator
            anchors.bottom: parent.bottom
            x: 40
            width: Math.max(0, parent.width - 40 - 10)
            height: 1
            color: "#1F1F22"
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
        color: "transparent"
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

        Rectangle {
            id: panelFrame
            x: 0
            y: 0
            width: parent.width
            height: root.pageHeight
            radius: root.theme && root.theme.islandRadius !== undefined ? root.theme.islandRadius : 28
            color: "#000000"
            border.color: root.theme && root.theme.shellBorderColor !== undefined ? root.theme.shellBorderColor : "#202024"
            border.width: root.theme && root.theme.shellBorderWidth !== undefined ? root.theme.shellBorderWidth : 1
            antialiasing: true
            clip: true

            Behavior on height {
                NumberAnimation {
                    duration: root._frameTransition ? 360 : 400
                    easing.type: Easing.OutBack
                    easing.overshoot: root._frameTransition ? 0.25 : 1.4
                }
            }

            ClippingRectangle {
                id: pageViewport
                anchors.fill: parent
                radius: Math.max(0, panelFrame.radius - panelFrame.border.width)
                antialiasing: true
                color: "transparent"

                Item {
                    id: pageClip
                    anchors.fill: parent
                    clip: true
                }
            }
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
        id: homePage
        parent: pageClip
        width: parent.width
        height: root._heightForPage("home")
        x: root.pageX("home")
        y: 0
        opacity: root.pageOpacity("home")
        visible: root.pageVisible("home")
        enabled: root.page === "home"

        // Üst sol: Wi-Fi / Bluetooth / Rahatsız Etme
        Rectangle {
            x: 14; y: 14; width: 142; height: 136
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
                    iconFile: NetworkService.wifiEnabled
                        ? (NetworkService.connectedWifi
                            ? NetworkService.wifiSignalIcon(NetworkService.connectedSignal, true)
                            : "network-wireless-signal-none-symbolic.svg")
                        : "network-wireless-signal-none-symbolic.svg"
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
                    iconFile: NetworkService.btEnabled
                        ? (NetworkService.btConnectedCount > 0
                            ? "network-bluetooth-connected-symbolic.svg"
                            : "network-bluetooth-activated-symbolic.svg")
                        : "network-bluetooth-inactive-symbolic.svg"
                    title: "Bluetooth"
                    status: NetworkService.btStatusText
                    active: NetworkService.btEnabled
                    onToggled: NetworkService.toggleBt()
                    onOpened: root._gotoPage("bluetooth")
                }

                BentoRow {
                    width: parent.width
                    iconFile: "notifications-disabled-symbolic.svg"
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
            x: 164; y: 14
            width: 126
            spacing: 8

            Row {
                spacing: 8
                BentoTile {
                    width: 59
                    iconFile: PowerService.batteryIcon
                    primary: PowerService.batteryPercentText
                    caption: PowerService.onBatteryPower ? "Pilde" : "Prizde"
                    primarySize: 12
                    onClicked: root._gotoPage("battery")
                }
                BentoTile {
                    width: 59
                    iconFile: PowerService.modeIcon
                    primary: PowerService.modeLabel
                    primarySize: 10
                    onClicked: PowerService.setMode(PowerService.nextMode())
                }
            }
            Row {
                spacing: 8
                BentoTile {
                    width: 59
                    iconFile: "notifications-symbolic.svg"
                    showBadge: AppState.notifCount > 0
                    primary: AppState.dndEnabled
                        ? "Sessiz"
                        : (AppState.notifCount > 0 ? AppState.notifCount + " Yeni" : "Temiz")
                    primarySize: 11
                    onClicked: root._gotoPage("notifications")
                }
                BentoTile {
                    width: 59
                    iconFile: "system-shutdown-symbolic.svg"
                    primary: "Güç"
                    primarySize: 11
                    onClicked: root._gotoPage("power")
                }
            }
        }

        // Parlaklık
        Rectangle {
            x: 14; y: 160; width: 234; height: 38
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
                    source: root._icon + "brightness-high-symbolic.svg"
                    iconSize: 14
                    iconColor: root.accent
                }
                SlimSlider {
                    Layout.fillWidth: true
                    height: 24
                    value: BrightnessService.value
                    holdWhileDragging: true
                    onMoved: (v) => BrightnessService.setValue(v)
                    onReleased: (v) => BrightnessService.flushValue()
                }
            }
        }
        Rectangle {
            x: 256; y: 162; width: 34; height: 34; radius: 17
            color: brightDetail.containsMouse ? root.hover : root.card
            border.color: root.border
            border.width: 1
            Text {
                anchors.centerIn: parent
                text: "›"
                color: root.textColor
                font.pixelSize: 16
                font.family: root.fontFamily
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
        Rectangle {
            x: 14; y: 204; width: 234; height: 38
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
                    source: root._icon + root._volumeIconName(
                        AudioService.volume, AudioService.maxVolume, AudioService.muted)
                    iconSize: 16
                    iconColor: (AudioService.muted || AudioService.volume <= 0)
                        ? "#8E8E93" : root.accent
                }
                SlimSlider {
                    Layout.fillWidth: true
                    height: 24
                    maxValue: AudioService.maxVolume
                    value: AudioService.volume
                    onMoved: (v) => AudioService.setVolume(v)
                }
            }
        }
        Rectangle {
            x: 256; y: 206; width: 34; height: 34; radius: 17
            color: volumeDetail.containsMouse ? root.hover : root.card
            border.color: root.border
            border.width: 1
            Text {
                anchors.centerIn: parent
                text: "›"
                color: root.textColor
                font.pixelSize: 16
                font.family: root.fontFamily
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
        id: wifiPage
        parent: pageClip
        width: parent.width
        height: root._heightForPage("wifi")
        x: root.pageX("wifi")
        y: 0
        opacity: root.pageOpacity("wifi")
        visible: root.pageVisible("wifi")
        enabled: root.page === "wifi"

        DetailHeader {
            x: 14; y: 14; width: 276
            title: "Wi-Fi"
            onBack: root._gotoPage("home")
            showBack: !AppState.standalonePage
            actionText: ""
            actionEnabled: root._notifCount > 0
            onAction: root.clearAll()
        }

        ToggleSwitch {
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.top: parent.top
            anchors.topMargin: 18
            checked: NetworkService.wifiEnabled
            onToggled: {
                NetworkService.toggleWifi()
                root._cancelWifiPassword()
            }
        }

        // ---- Wi-Fi ----
        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 54
            anchors.bottomMargin: 14
            spacing: 8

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
                    width: 28; height: 28; radius: 14
                    color: scanWifiMouse.containsMouse ? "#1F1F23" : "transparent"

                    Item {
                        id: scanWifiIcon
                        anchors.centerIn: parent
                        width: 16; height: 16
                        property real spinAngle: 0
                        rotation: NetworkService.wifiScanning ? spinAngle : 0
                        ColorizedIcon {
                            anchors.fill: parent
                            source: root._icon + "view-refresh-symbolic.svg"
                            iconSize: 16
                            iconColor: scanWifiMouse.containsMouse ? root.accent : "#C6C6CC"
                        }
                        NumberAnimation on spinAngle {
                            running: NetworkService.wifiScanning
                            loops: Animation.Infinite
                            from: 0; to: 360; duration: 900
                        }
                    }
                    MouseArea {
                        id: scanWifiMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NetworkService.setWifiScanning(!NetworkService.wifiScanning)
                        ToolTip.visible: containsMouse
                        ToolTip.text: NetworkService.wifiScanning ? "Taramayı durdur" : "Yenile"
                        ToolTip.delay: 250
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1
                clip: true

                ListView {
                    id: wifiList
                    anchors.fill: parent
                    anchors.margins: 1
                    clip: true
                    spacing: 0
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
                    delegate: Item {
                        id: wifiRow
                        width: wifiList.width
                        height: 52
                        HoverHandler { id: wifiRowHover }

                        Rectangle {
                            anchors.fill: parent
                            color: wifiRowHover.hovered ? "#1D1D20" : "transparent"
                        }
                        Rectangle {
                            x: 34
                            anchors.bottom: parent.bottom
                            width: Math.max(0, parent.width - 34 - 10)
                            height: 1
                            color: "#1F1F22"
                            visible: index < wifiList.count - 1
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            ColorizedIcon {
                                source: NetworkService.wifiNetworkIcon(modelData.signalStrength)
                                iconSize: 16
                                iconColor: modelData.connected ? "#F2F2F2" : root.textColor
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
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    Rectangle {
                                        visible: modelData.connected
                                        width: 5; height: 5; radius: 2.5
                                        color: "#34C759"
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.connected ? "Bağlı"
                                            : NetworkService.wifiIsSecured(modelData) ? "Kilitli" : "Açık"
                                        color: modelData.connected ? "#B8B8BE" : root.mutedColor
                                        font.pixelSize: 10
                                        font.family: root.fontFamily
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                            TrashSlot {
                                Layout.preferredWidth: (wifiRowHover.hovered && modelData.known) ? 20 : 0
                                Layout.preferredHeight: 24
                                Layout.alignment: Qt.AlignVCenter
                                shown: wifiRowHover.hovered && modelData.known
                                onClicked: NetworkService.forgetWifi(modelData)
                            }
                            Rectangle {
                                height: 24
                                radius: 12
                                width: wifiAction.implicitWidth + 16
                                color: "#1A1A1D"
                                border.color: "#303033"
                                border.width: 1
                                Text {
                                    id: wifiAction
                                    anchors.centerIn: parent
                                    text: modelData.connected ? "Kes" : "Bağlan"
                                    color: "#E6E6E6"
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
                        }
                        MouseArea {
                            id: wifiRowMouse
                            anchors.fill: parent
                            anchors.rightMargin: 96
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
                    onActiveFocusChanged: root.wifiPasswordFocused = activeFocus
                    color: root.brightColor
                    placeholderTextColor: root.mutedColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
                    background: Rectangle {
                        radius: 7
                        color: "#1E1E20"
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
                    color: "#1E1E20"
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
    }

    Item {
        id: bluetoothPage
        parent: pageClip
        width: parent.width
        height: root._heightForPage("bluetooth")
        x: root.pageX("bluetooth")
        y: 0
        opacity: root.pageOpacity("bluetooth")
        visible: root.pageVisible("bluetooth")
        enabled: root.page === "bluetooth"

        DetailHeader {
            x: 14; y: 14; width: 276
            title: "Bluetooth"
            onBack: root._gotoPage("home")
            showBack: !AppState.standalonePage
            actionText: ""
            actionEnabled: root._notifCount > 0
            onAction: root.clearAll()
        }

        ToggleSwitch {
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.top: parent.top
            anchors.topMargin: 18
            checked: NetworkService.btEnabled
            onToggled: NetworkService.toggleBt()
        }

        // ---- Bluetooth ----
        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 54
            anchors.bottomMargin: 14
            spacing: 8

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
                    width: 28; height: 28; radius: 14
                    color: scanBtMouse.containsMouse ? "#1F1F23" : "transparent"

                    Item {
                        id: scanBtIcon
                        anchors.centerIn: parent
                        width: 16; height: 16
                        property real spinAngle: 0
                        rotation: NetworkService.btDiscovering ? spinAngle : 0
                        ColorizedIcon {
                            anchors.fill: parent
                            source: root._icon + "view-refresh-symbolic.svg"
                            iconSize: 16
                            iconColor: scanBtMouse.containsMouse ? root.accent : "#C6C6CC"
                        }
                        NumberAnimation on spinAngle {
                            running: NetworkService.btDiscovering
                            loops: Animation.Infinite
                            from: 0; to: 360; duration: 900
                        }
                    }
                    MouseArea {
                        id: scanBtMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NetworkService.setBtScanning(!NetworkService.btDiscovering)
                        ToolTip.visible: containsMouse
                        ToolTip.text: NetworkService.btDiscovering ? "Taramayı durdur" : "Yenile"
                        ToolTip.delay: 250
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1
                clip: true

                ListView {
                    id: btList
                    anchors.fill: parent
                    anchors.margins: 1
                    clip: true
                    spacing: 0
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
                    delegate: Item {
                        id: btRow
                        width: btList.width
                        height: 52
                        HoverHandler { id: btRowHover }

                        Rectangle {
                            anchors.fill: parent
                            color: btRowHover.hovered ? "#1D1D20" : "transparent"
                        }
                        Rectangle {
                            x: 34
                            anchors.bottom: parent.bottom
                            width: Math.max(0, parent.width - 34 - 10)
                            height: 1
                            color: "#1F1F22"
                            visible: index < btList.count - 1
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            ColorizedIcon {
                                source: root._btDeviceIcon(modelData)
                                iconSize: 16
                                iconColor: modelData.connected ? "#F2F2F2" : root.textColor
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
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    Rectangle {
                                        visible: modelData.connected
                                        width: 5; height: 5; radius: 2.5
                                        color: "#34C759"
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            var pct = NetworkService.btBatteryPct(modelData)
                                            if (modelData.connected)
                                                return pct >= 0 ? "Bağlı · %" + pct : "Bağlı"
                                            return modelData.paired ? "Eşleşmiş" : "Eşleşmemiş"
                                        }
                                        color: modelData.connected ? "#B8B8BE" : root.mutedColor
                                        font.pixelSize: 10
                                        font.family: root.fontFamily
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                            TrashSlot {
                                Layout.preferredWidth: (btRowHover.hovered && modelData.paired) ? 20 : 0
                                Layout.preferredHeight: 24
                                Layout.alignment: Qt.AlignVCenter
                                shown: btRowHover.hovered && modelData.paired
                                onClicked: NetworkService.forgetBt(modelData)
                            }
                            Rectangle {
                                height: 24
                                radius: 12
                                width: btAction.implicitWidth + 16
                                color: "#1A1A1D"
                                border.color: "#303033"
                                border.width: 1
                                Text {
                                    id: btAction
                                    anchors.centerIn: parent
                                    text: modelData.connected ? "Kes" : "Bağlan"
                                    color: "#E6E6E6"
                                    font.pixelSize: 10
                                    font.family: root.fontFamily
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.connectBt(modelData)
                                }
                            }
                        }
                        MouseArea {
                            id: btRowMouse
                            anchors.fill: parent
                            anchors.rightMargin: 96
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
    }

    Item {
        id: notificationsPage
        parent: pageClip
        width: parent.width
        height: root._heightForPage("notifications")
        x: root.pageX("notifications")
        y: 0
        opacity: root.pageOpacity("notifications")
        visible: root.pageVisible("notifications")
        enabled: root.page === "notifications"

        DetailHeader {
            x: 14; y: 14; width: 276
            title: "Bildirimler"
            onBack: root._gotoPage("home")
            showBack: !AppState.standalonePage
            actionText: "Tümünü Temizle"
            actionEnabled: root._notifCount > 0
            onAction: root.clearAll()
        }

        // ---- Bildirimler ----
        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 54
            anchors.bottomMargin: 14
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
                        source: root._icon + "notifications-disabled-symbolic.svg"
                        iconSize: 16
                        iconColor: AppState.dndEnabled ? root.accent : "#C6C6CC"
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Rahatsız Etme"
                        color: root.textColor
                        font.pixelSize: 11
                        font.family: root.fontFamily
                    }
                    ToggleSwitch {
                        checked: AppState.dndEnabled
                        onToggled: root.toggleDnd()
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Item {
                    id: notifListViewport
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: OpacityMask { maskSource: notifFadeMask }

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
                }

                // Alt kenarda yumuşak fade-out maskesi
                Item {
                    id: notifFadeMask
                    anchors.fill: parent
                    visible: false
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: parent.height * 0.72
                        color: "#FFFFFFFF"
                    }
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.topMargin: parent.height * 0.72
                        gradient: Gradient {
                            orientation: Gradient.Vertical
                            GradientStop { position: 0.0; color: "#FFFFFFFF" }
                            GradientStop { position: 1.0; color: "#00FFFFFF" }
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    visible: root._notifCount === 0
                    spacing: 6

                    ColorizedIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        source: root._icon + "notifications-symbolic.svg"
                        iconSize: 24
                        iconColor: "#E6E6E6"
                        opacity: 0.35
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Bildirim yok"
                        color: root.mutedColor
                        font.pixelSize: 10
                        font.family: root.fontFamily
                    }
                }
            }
        }
    }

    Item {
        id: volumePage
        parent: pageClip
        width: parent.width
        height: root._heightForPage("volume")
        x: root.pageX("volume")
        y: 0
        opacity: root.pageOpacity("volume")
        visible: root.pageVisible("volume")
        enabled: root.page === "volume"

        DetailHeader {
            x: 14; y: 14; width: 276
            title: "Ses"
            onBack: root._gotoPage("home")
            showBack: !AppState.standalonePage
            actionText: ""
            actionEnabled: root._notifCount > 0
            onAction: root.clearAll()
        }

        // ---- Ses ----
        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 54
            anchors.bottomMargin: 14
            spacing: 8

            // Çıkış kartı
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 80
                radius: 16
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16
                        spacing: 6
                        Text {
                            Layout.fillWidth: true
                            text: root._shortDeviceName(AudioService.defaultOutput, false)
                            color: root.brightColor
                            font.pixelSize: 12
                            font.bold: true
                            font.family: root.fontFamily
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.preferredWidth: 40
                            horizontalAlignment: Text.AlignRight
                            text: "%" + Math.round(Math.max(0, Math.min(1,
                                AudioService.volume / Math.max(0.001, AudioService.maxVolume))) * 100)
                            color: root.brightColor
                            font.pixelSize: 10
                            font.bold: true
                            font.family: root.fontFamily
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        spacing: 8

                        Rectangle {
                            width: 22; height: 22; radius: 11
                            color: AudioService.muted ? "#2A1B1C" : "#1E1E20"
                            border.color: AudioService.muted ? "#66FF453A" : root.border
                            border.width: 1
                            ColorizedIcon {
                                anchors.centerIn: parent
                                source: root._icon + root._volumeIconName(
                                    AudioService.volume, AudioService.maxVolume, AudioService.muted)
                                iconSize: 13
                                iconColor: AudioService.muted ? "#FF453A" : "#C6C6CC"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AudioService.toggleMute()
                            }
                        }

                        SlimSlider {
                            Layout.fillWidth: true
                            height: 22
                            showValue: false
                            maxValue: AudioService.maxVolume
                            value: AudioService.volume
                            onMoved: (v) => AudioService.setVolume(v)
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20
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
                                        height: 20
                                        radius: 10
                                        width: chipLabel.implicitWidth + 16
                                        color: AudioService.defaultOutput === modelData
                                            ? "#2D2D32" : "#1A1A1D"
                                        border.color: AudioService.defaultOutput === modelData
                                            ? "#44444B" : "#262628"
                                        border.width: 1
                                        Text {
                                            id: chipLabel
                                            anchors.centerIn: parent
                                            text: root._shortDeviceName(modelData, false)
                                            color: AudioService.defaultOutput === modelData
                                                ? "#F2F2F2" : "#9A9AA0"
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
                Layout.preferredHeight: 80
                radius: 16
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16
                        spacing: 6
                        Text {
                            Layout.fillWidth: true
                            text: root._shortDeviceName(AudioService.defaultInput, true)
                            color: root.brightColor
                            font.pixelSize: 12
                            font.bold: true
                            font.family: root.fontFamily
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.preferredWidth: 40
                            horizontalAlignment: Text.AlignRight
                            text: "%" + Math.round(Math.max(0, Math.min(1, AudioService.micVolume)) * 100)
                            color: root.brightColor
                            font.pixelSize: 10
                            font.bold: true
                            font.family: root.fontFamily
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        spacing: 8

                        Rectangle {
                            width: 22; height: 22; radius: 11
                            color: AudioService.micMuted ? "#2A1B1C" : "#1E1E20"
                            border.color: AudioService.micMuted ? "#66FF453A" : root.border
                            border.width: 1
                            ColorizedIcon {
                                anchors.centerIn: parent
                                source: root._icon + (AudioService.micMuted
                                    ? "microphone-sensitivity-muted-symbolic.svg"
                                    : "microphone-sensitivity-high-symbolic.svg")
                                iconSize: 13
                                iconColor: AudioService.micMuted ? "#FF453A" : "#C6C6CC"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AudioService.toggleMicMute()
                            }
                        }

                        SlimSlider {
                            Layout.fillWidth: true
                            height: 22
                            showValue: false
                            value: AudioService.micVolume
                            onMoved: (v) => AudioService.setMicVolume(v)
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20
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
                                        height: 20
                                        radius: 10
                                        width: chipLabel2.implicitWidth + 16
                                        color: AudioService.defaultInput === modelData
                                            ? "#2D2D32" : "#1A1A1D"
                                        border.color: AudioService.defaultInput === modelData
                                            ? "#44444B" : "#262628"
                                        border.width: 1
                                        Text {
                                            id: chipLabel2
                                            anchors.centerIn: parent
                                            text: root._shortDeviceName(modelData, true)
                                            color: AudioService.defaultInput === modelData
                                                ? "#F2F2F2" : "#9A9AA0"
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
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    clip: true
                    spacing: 0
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
                        id: appRow
                        width: appList.width
                        height: 48
                        readonly property bool appMuted: modelData && modelData.audio
                            ? modelData.audio.muted === true : false
                        readonly property real appVol: modelData && modelData.audio
                            ? modelData.audio.volume : 0

                        Text {
                            id: appName
                            anchors.left: parent.left
                            anchors.right: appPct.left
                            anchors.rightMargin: 8
                            anchors.top: parent.top
                            height: 16
                            text: modelData ? String(modelData.name) : ""
                            color: root.textColor
                            font.pixelSize: 11
                            font.family: root.fontFamily
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                        Text {
                            id: appPct
                            anchors.right: parent.right
                            anchors.top: parent.top
                            width: 40
                            height: 16
                            horizontalAlignment: Text.AlignRight
                            text: "%" + Math.round(Math.max(0, Math.min(1, appRow.appVol)) * 100)
                            color: root.brightColor
                            font.pixelSize: 10
                            font.bold: true
                            font.family: root.fontFamily
                            verticalAlignment: Text.AlignVCenter
                        }
                        Rectangle {
                            id: appMute
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            width: 22; height: 22; radius: 11
                            color: appRow.appMuted ? "#2A1B1C" : "#1E1E20"
                            border.color: appRow.appMuted ? "#66FF453A" : root.border
                            border.width: 1
                            ColorizedIcon {
                                anchors.centerIn: parent
                                source: root._icon + root._volumeIconName(
                                    appRow.appVol, 1, appRow.appMuted)
                                iconSize: 13
                                iconColor: appRow.appMuted ? "#FF453A" : "#C6C6CC"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AudioService.toggleAppMute(modelData)
                            }
                        }
                        SlimSlider {
                            anchors.left: appMute.right
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 22
                            showValue: false
                            maxValue: 1
                            value: appRow.appVol
                            onMoved: (v) => AudioService.setAppVolume(modelData, v)
                        }
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: "#1F1F22"
                            visible: index < appList.count - 1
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
    }

    Item {
        id: brightnessPage
        parent: pageClip
        width: parent.width
        height: root._heightForPage("brightness")
        x: root.pageX("brightness")
        y: 0
        opacity: root.pageOpacity("brightness")
        visible: root.pageVisible("brightness")
        enabled: root.page === "brightness"

        DetailHeader {
            x: 14; y: 14; width: 276
            title: "Parlaklık"
            onBack: root._gotoPage("home")
            showBack: !AppState.standalonePage
            actionText: ""
            actionEnabled: root._notifCount > 0
            onAction: root.clearAll()
        }

        // ---- Parlaklık ----
        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 54
            anchors.bottomMargin: 14
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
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
                        text: "Tüm Ekranları Eşitle"
                        color: root.brightColor
                        font.pixelSize: 11
                        font.family: root.fontFamily
                        elide: Text.ElideRight
                    }
                    ToggleSwitch {
                        checked: root.brightSync
                        onToggled: root.brightSync = !root.brightSync
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 64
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
                            source: root._icon + "device-laptop-symbolic.svg"
                            iconSize: 14
                            iconColor: root.accent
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
                    }

                    SlimSlider {
                        Layout.fillWidth: true
                        height: 22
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
                Layout.preferredHeight: 64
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
                            source: root._icon + "device-monitor-symbolic.svg"
                            iconSize: 14
                            iconColor: BrightnessService.externalAvailable ? root.accent : root.mutedColor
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
                    }

                    SlimSlider {
                        Layout.fillWidth: true
                        height: 22
                        enabled: BrightnessService.externalAvailable
                        value: BrightnessService.externalValue
                        valueText: BrightnessService.externalAvailable ? "" : "—"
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
    }

    Item {
        id: batteryPage
        parent: pageClip
        width: parent.width
        height: root._heightForPage("battery")
        x: root.pageX("battery")
        y: 0
        opacity: root.pageOpacity("battery")
        visible: root.pageVisible("battery")
        enabled: root.page === "battery"

        DetailHeader {
            x: 14; y: 14; width: 276
            title: "Pil"
            onBack: root._gotoPage("home")
            showBack: !AppState.standalonePage
            actionText: ""
            actionEnabled: root._notifCount > 0
            onAction: root.clearAll()
        }

        // ---- Pil ----
        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 54
            anchors.bottomMargin: 14
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                Layout.topMargin: 3
                Layout.bottomMargin: 2
                spacing: 8
                ColorizedIcon {
                    source: root._icon + PowerService.batteryIcon
                    iconSize: 22
                    iconColor: root.accent
                }
                Text {
                    text: PowerService.batteryPercentText
                    color: root.brightColor
                    font.pixelSize: 20
                    font.bold: true
                    font.family: root.fontFamily
                }
                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: PowerService.batteryStatusText
                    color: root.mutedColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
                    elide: Text.ElideRight
                }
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
                    color: "#2D2D32"
                    border.color: "#44444B"
                    border.width: 1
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
                                color: PowerService.displayMode === modelData ? "#F2F2F2" : "#9A9AA0"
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
                    ToggleSwitch {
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
                    ToggleSwitch {
                        checked: PowerService.autoBatterySaver
                        onToggled: PowerService.setAutoBatterySaver(!PowerService.autoBatterySaver)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 74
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
                            text: "Kilit / Uyku Zamanlayıcı"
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

                    Item {
                        id: sleepSegment
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        readonly property real trackMargin: 4
                        readonly property real segGap: 3
                        readonly property var segWeights: [1.0, 1.0, 1.0, 1.0, 1.0, 1.45]
                        readonly property real totalWeight: 6.45
                        readonly property real usableWidth: Math.max(0,
                            width - trackMargin * 2 - segGap * (segWeights.length - 1))
                        readonly property int idx: Math.max(0,
                            PowerService.sleepOptions.indexOf(PowerService.sleepMinutes))

                        function segWidth(i) {
                            var w = segWeights[i] !== undefined ? segWeights[i] : 1.0
                            return usableWidth * w / totalWeight
                        }
                        function segX(i) {
                            var x = trackMargin
                            for (var j = 0; j < i; j++)
                                x += segWidth(j) + segGap
                            return x
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 16
                            color: root.card
                            border.color: root.border
                            border.width: 1
                        }
                        Rectangle {
                            x: sleepSegment.segX(sleepSegment.idx)
                            y: 4
                            width: sleepSegment.segWidth(sleepSegment.idx)
                            height: 24
                            radius: 12
                            color: "#2D2D32"
                            border.color: "#44444B"
                            border.width: 1
                            Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        }
                        Row {
                            x: sleepSegment.trackMargin
                            y: 4
                            spacing: sleepSegment.segGap
                            Repeater {
                                model: PowerService.sleepOptions
                                delegate: Item {
                                    width: sleepSegment.segWidth(index)
                                    height: 24
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData === 0 ? "Kapalı" : modelData
                                        color: PowerService.sleepMinutes === modelData ? "#F2F2F2" : "#9A9AA0"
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
        }
    }

    Item {
        id: powerPage
        parent: pageClip
        width: parent.width
        height: root._heightForPage("power")
        x: root.pageX("power")
        y: 0
        opacity: root.pageOpacity("power")
        visible: root.pageVisible("power")
        enabled: root.page === "power"

        DetailHeader {
            x: 14; y: 14; width: 276
            title: "Güç"
            onBack: root._gotoPage("home")
            showBack: !AppState.standalonePage
            actionText: ""
            actionEnabled: root._notifCount > 0
            onAction: root.clearAll()
        }

        // ---- Güç ----
        ColumnLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 54
            anchors.bottomMargin: 14
            spacing: 6

            Text {
                text: "OTURUM"
                color: root.mutedColor
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 0.4
                font.family: root.fontFamily
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 120
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1
                clip: true

                Column {
                    anchors.fill: parent
                    spacing: 0

                    PowerRow {
                        iconFile: "system-lock-screen-symbolic.svg"
                        labelText: "Ekranı Kilitle"
                        action: "lock"
                        showSeparator: true
                    }
                    PowerRow {
                        iconFile: "system-suspend-symbolic.svg"
                        labelText: "Uyku Modu"
                        action: "suspend"
                        showSeparator: true
                    }
                    PowerRow {
                        iconFile: "system-log-out-symbolic.svg"
                        labelText: "Oturumu Kapat"
                        action: "logout"
                        armed: root.armedAction === "logout"
                    }
                }
            }

            Text {
                text: "SİSTEM"
                color: root.mutedColor
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 0.4
                font.family: root.fontFamily
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 80
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1
                clip: true

                Column {
                    anchors.fill: parent
                    spacing: 0

                    PowerRow {
                        iconFile: "system-reboot-symbolic.svg"
                        labelText: "Yeniden Başlat"
                        action: "reboot"
                        armed: root.armedAction === "reboot"
                        danger: true
                        showSeparator: true
                    }
                    PowerRow {
                        iconFile: "system-shutdown-symbolic.svg"
                        labelText: "Bilgisayarı Kapat"
                        action: "poweroff"
                        armed: root.armedAction === "poweroff"
                        danger: true
                    }
                }
            }
        }
    }

    CoreClient {
        id: core
    }
}
