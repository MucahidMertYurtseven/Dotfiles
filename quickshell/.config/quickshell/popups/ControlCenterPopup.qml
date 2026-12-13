// ============================================================
// KONTROL MERKEZİ — sağ üstte tek çatı, sabit 360 px genişlik
// Sekmeler: Wi-Fi | Bluetooth | Ses | Parlaklık | Pil | Bildirim | Güç
// Yükseklik aktif içeriğe göre 180 ms OutCubic ile değişir.
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false
    property string tab: "wifi"
    property var notificationModel: null

    signal dismissNotif(int id)
    signal clearAll()
    signal toggleDnd()

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"
    readonly property var tabs: [
        { key: "wifi", label: "Wi-Fi" },
        { key: "bluetooth", label: "Bluetooth" },
        { key: "volume", label: "Ses" },
        { key: "brightness", label: "Parlaklık" },
        { key: "battery", label: "Pil" },
        { key: "notifications", label: "Bildirim" },
        { key: "power", label: "Güç" }
    ]

    property var pendingWifi: null
    property bool passwordMode: false
    property string wifiError: ""
    property bool _scanStarted: false
    property bool brightSync: true

    readonly property int _notifCount: notificationModel ? notificationModel.count : 0
    readonly property int targetHeight: {
        var n = 0
        switch (tab) {
            case "wifi":
                n = Math.min(4, NetworkService.wifiNetworksSorted.length)
                return 132 + n * 42 + (passwordMode ? 56 : 0)
            case "bluetooth":
                n = Math.min(4, NetworkService.btDevicesSorted.length)
                return 132 + n * 42
            case "volume": return 250
            case "brightness": return 208
            case "battery": return 248
            case "notifications":
                return 100 + Math.min(4, _notifCount) * 52
            case "power": return 240
        }
        return 340
    }

    function _startScan() {
        if (!visible) return
        if (tab === "wifi" && NetworkService.wifiEnabled) {
            NetworkService.setWifiScanning(true)
            wifiScanTimer.restart()
        } else if (tab === "bluetooth" && NetworkService.btEnabled) {
            NetworkService.setBtScanning(true)
            btScanTimer.restart()
        }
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
            passwordMode = true
            Qt.callLater(function() { if (wifiPassword) wifiPassword.forceActiveFocus() })
        }
    }

    function _submitWifi() {
        if (!pendingWifi || !wifiPassword) return
        NetworkService.connectWifi(pendingWifi, wifiPassword.text)
        passwordMode = false
        pendingWifi = null
        wifiPassword.text = ""
    }

    function _notifItems() {
        var out = []
        if (!notificationModel) return out
        var n = Math.min(4, notificationModel.count)
        for (var i = 0; i < n; i++) out.push(notificationModel.get(i))
        return out
    }

    anchors.fill: parent

    onTabChanged: {
        wifiError = ""
        passwordMode = false
        pendingWifi = null
        AppState.controlCenterHeight = targetHeight
        if (visible) _startScan()
        if (tab !== "wifi") {
            wifiScanTimer.stop()
            NetworkService.setWifiScanning(false)
        }
        if (tab !== "bluetooth") {
            btScanTimer.stop()
            NetworkService.setBtScanning(false)
        }
    }
    onTargetHeightChanged: AppState.controlCenterHeight = targetHeight
    onVisibleChanged: {
        if (visible) {
            _startScan()
        } else {
            wifiScanTimer.stop()
            btScanTimer.stop()
            NetworkService.setWifiScanning(false)
            NetworkService.setBtScanning(false)
        }
    }
    Component.onCompleted: AppState.controlCenterHeight = targetHeight

    Timer {
        id: wifiScanTimer
        interval: 9000; repeat: false
        onTriggered: NetworkService.setWifiScanning(false)
    }
    Timer {
        id: btScanTimer
        interval: 9000; repeat: false
        onTriggered: NetworkService.setBtScanning(false)
    }

    // ---- ortak küçük bileşenler --------------------------------
    component Toggle: Rectangle {
        id: toggle
        property bool checked: false
        signal toggled()
        width: 40; height: 22; radius: 11
        color: checked ? (theme ? theme.active : "#b0b0b0")
            : (theme ? theme.empty : "#434343")
        Rectangle {
            x: toggle.checked ? parent.width - width - 2 : 2
            y: 2; width: 18; height: 18; radius: 9
            color: "#ffffff"
            Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: toggle.toggled()
        }
    }

    component Label: Text {
        color: theme ? theme.textMuted : "#8d959c"
        font.pixelSize: 9
        font.family: theme ? theme.fontFamily : "Inter"
        font.bold: true
        Layout.fillWidth: true
    }

    component ActionRow: Rectangle {
        id: action
        property string iconFile: ""
        property string labelText: ""
        property string subText: ""
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: 38
        radius: 7
        color: actionMouse.containsMouse ? theme ? theme.hover : "#1A1A1F" : "transparent"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8; anchors.rightMargin: 8
            spacing: 8
            ColorizedIcon {
                source: root._icon + action.iconFile
                iconSize: 16
                iconColor: theme ? theme.text : "#c2c6c8"
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                Text {
                    text: action.labelText
                    color: theme ? theme.text : "#c2c6c8"
                    font.pixelSize: 11; font.bold: true
                    font.family: theme ? theme.fontFamily : "Inter"
                }
                Text {
                    visible: action.subText !== ""
                    text: action.subText
                    color: theme ? theme.textMuted : "#8d959c"
                    font.pixelSize: 8
                    font.family: theme ? theme.fontFamily : "Inter"
                }
            }
            Text {
                text: "›"; color: theme ? theme.textMuted : "#8d959c"
                font.pixelSize: 14
                visible: actionMouse.containsMouse
            }
        }
        MouseArea {
            id: actionMouse
            anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: action.clicked()
        }
    }

    // ---- zemin -------------------------------------------------
    Rectangle {
        anchors.fill: parent
        radius: theme ? theme.popupRadius : 12
        color: theme ? theme.bgPopup : "#0A0A0C"
        border.color: theme ? theme.border : theme ? theme.border : "#26262B"
        border.width: 1
    }

    // ---- sekmeler ----------------------------------------------
    Row {
        id: tabStrip
        anchors.top: parent.top
        anchors.topMargin: 10
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 1

        Repeater {
            model: root.tabs
            delegate: Rectangle {
                id: tabBtn
                width: tabLabel.implicitWidth + 11
                height: 24
                radius: 7
                color: root.tab === modelData.key
                    ? theme ? theme.empty : "#141418"
                    : (tabMouse.containsMouse ? theme ? theme.hover : "#1A1A1F" : "transparent")
                Behavior on color { ColorAnimation { duration: 160 } }
                Text {
                    id: tabLabel
                    anchors.centerIn: parent
                    text: modelData.label
                    color: root.tab === modelData.key
                        ? "#FFFFFF" : (theme ? theme.textMuted : "#9aa0a6")
                    font.pixelSize: 9
                    font.bold: root.tab === modelData.key
                    font.family: theme ? theme.fontFamily : "Inter"
                    Behavior on color { ColorAnimation { duration: 160 } }
                }
                MouseArea {
                    id: tabMouse
                    anchors.fill: parent; hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.tab = modelData.key
                }
            }
        }
    }

    // ---- içerik -------------------------------------------------
    Item {
        anchors.top: tabStrip.bottom
        anchors.topMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 12

        // Wi-Fi
        Item {
            anchors.fill: parent
            opacity: root.tab === "wifi" ? 1 : 0
            visible: opacity > 0
            enabled: root.tab === "wifi"
            Behavior on opacity { NumberAnimation { duration: 160 } }

            ColumnLayout {
                anchors.fill: parent
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    ColorizedIcon {
                        source: NetworkService.wifiEnabled
                            ? (NetworkService.connectedWifi
                                ? NetworkService.wifiSignalIcon(NetworkService.connectedSignal, true)
                                : root._icon + "network-wireless-signal-none-symbolic.svg")
                            : root._icon + "network-wireless-signal-none-symbolic.svg"
                        iconSize: 18
                        iconColor: NetworkService.wifiEnabled
                            ? (NetworkService.connectedWifi ? (theme ? theme.green : "#E4E4E8") : (theme ? theme.text : "#c2c6c8"))
                            : (theme ? theme.textMuted : "#8d959c")
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 0
                        Text {
                            text: NetworkService.wifiEnabled
                                ? (NetworkService.connectedSsid || "Wi-Fi Açık")
                                : "Wi-Fi Kapalı"
                            color: theme ? theme.textBright : "#f7f7f7"
                            font.pixelSize: 12; font.bold: true
                            font.family: theme ? theme.fontFamily : "Inter"
                        }
                        Text {
                            visible: !!NetworkService.connectedSsid
                            text: "Bağlı · %" + Math.round((NetworkService.connectedSignal || 0) * 100)
                            color: theme ? theme.textMuted : "#8d959c"
                            font.pixelSize: 8
                            font.family: theme ? theme.fontFamily : "Inter"
                        }
                    }
                    Toggle {
                        checked: NetworkService.wifiEnabled
                        onToggled: {
                            NetworkService.toggleWifi()
                            if (!NetworkService.wifiEnabled) NetworkService.setWifiScanning(false)
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: theme ? theme.border : "#26262B" }

                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "AĞLAR" }
                    Rectangle {
                        implicitWidth: scanText.implicitWidth + 10
                        implicitHeight: 20; radius: 5
                        color: NetworkService.wifiScanning ? (theme ? theme.active : "#b0b0b0") : theme ? theme.hover : "#1A1A1F"
                        Text {
                            id: scanText
                            anchors.centerIn: parent
                            text: NetworkService.wifiScanning ? "Durdur" : "Tara"
                            color: NetworkService.wifiScanning ? "#0A0A0C" : (theme ? theme.text : "#c2c6c8")
                            font.pixelSize: 8
                            font.family: theme ? theme.fontFamily : "Inter"
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (NetworkService.wifiScanning) NetworkService.setWifiScanning(false)
                                else root._startScan()
                            }
                        }
                    }
                }

                Repeater {
                    model: NetworkService.wifiNetworksSorted.slice(0, 4)
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: 6
                        color: wifiRowMouse.containsMouse ? theme ? theme.hover : "#1A1A1F" : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 7; anchors.rightMargin: 7
                            spacing: 8
                            ColorizedIcon {
                                source: NetworkService.wifiSignalIcon(modelData.signalStrength, modelData.connected)
                                iconSize: 15
                                iconColor: modelData.connected ? (theme ? theme.green : "#E4E4E8")
                                    : (theme ? theme.text : "#c2c6c8")
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name || "?"
                                color: theme ? theme.text : "#c2c6c8"
                                font.pixelSize: 10
                                font.family: theme ? theme.fontFamily : "Inter"
                                elide: Text.ElideRight
                            }
                            Text {
                                text: modelData.connected ? "bağlı"
                                    : NetworkService.wifiIsSecured(modelData) ? "kilitli" : ""
                                color: modelData.connected ? (theme ? theme.green : "#E4E4E8")
                                    : (theme ? theme.textMuted : "#8d959c")
                                font.pixelSize: 8
                                font.family: theme ? theme.fontFamily : "Inter"
                            }
                        }
                        MouseArea {
                            id: wifiRowMouse
                            anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._wifiClick(modelData)
                        }
                    }
                }

                Text {
                    visible: NetworkService.wifiEnabled && NetworkService.wifiNetworksSorted.length === 0
                    text: "Ağ taranıyor…"
                    color: theme ? theme.textMuted : "#8d959c"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "Inter"
                }

                RowLayout {
                    visible: root.passwordMode
                    Layout.fillWidth: true
                    spacing: 6
                    TextField {
                        id: wifiPassword
                        Layout.fillWidth: true
                        height: 28
                        placeholderText: "Wi-Fi şifresi"
                        echoMode: TextInput.Password
                        color: "#ffffff"
                        placeholderTextColor: "#8d959c"
                        font.pixelSize: 10
                        background: Rectangle {
                            radius: 6; color: theme ? theme.border : "#26262B"
                            border.color: theme ? theme.border : "#26262B"; border.width: 1
                        }
                        onAccepted: root._submitWifi()
                    }
                    Rectangle {
                        width: 46; height: 28; radius: 6
                        color: theme ? theme.active : "#b0b0b0"
                        Text {
                            anchors.centerIn: parent; text: "Bağlan"
                            color: "#0A0A0C"; font.pixelSize: 8; font.bold: true
                            font.family: theme ? theme.fontFamily : "Inter"
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: root._submitWifi()
                        }
                    }
                }

                Text {
                    visible: root.wifiError !== ""
                    text: root.wifiError
                    color: theme ? theme.warn : "#E4E4E8"
                    font.pixelSize: 8
                    wrapMode: Text.Wrap
                    font.family: theme ? theme.fontFamily : "Inter"
                }
                Item { Layout.fillHeight: true }
            }
        }

        // Bluetooth
        Item {
            anchors.fill: parent
            opacity: root.tab === "bluetooth" ? 1 : 0
            visible: opacity > 0
            enabled: root.tab === "bluetooth"
            Behavior on opacity { NumberAnimation { duration: 160 } }

            ColumnLayout {
                anchors.fill: parent
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    ColorizedIcon {
                        source: NetworkService.btEnabled
                            ? (NetworkService.btConnectedCount > 0
                                ? root._icon + "network-bluetooth-connected-symbolic.svg"
                                : root._icon + "network-bluetooth-activated-symbolic.svg")
                            : root._icon + "network-bluetooth-inactive-symbolic.svg"
                        iconSize: 17
                        iconColor: NetworkService.btEnabled
                            ? (NetworkService.btConnectedCount > 0 ? (theme ? theme.green : "#E4E4E8") : (theme ? theme.active : "#E4E4E8"))
                            : (theme ? theme.textMuted : "#8d959c")
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 0
                        Text {
                            text: NetworkService.btEnabled ? "Bluetooth Açık" : "Bluetooth Kapalı"
                            color: theme ? theme.textBright : "#f7f7f7"
                            font.pixelSize: 12; font.bold: true
                            font.family: theme ? theme.fontFamily : "Inter"
                        }
                        Text {
                            visible: NetworkService.btConnectedCount > 0
                            text: NetworkService.btConnectedDevice
                                ? NetworkService.btDisplayName(NetworkService.btConnectedDevice) + " bağlı" : ""
                            color: theme ? theme.textMuted : "#8d959c"
                            font.pixelSize: 8
                            font.family: theme ? theme.fontFamily : "Inter"
                        }
                    }
                    Toggle {
                        checked: NetworkService.btEnabled
                        onToggled: {
                            NetworkService.toggleBt()
                            if (!NetworkService.btEnabled) NetworkService.setBtScanning(false)
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: theme ? theme.border : "#26262B" }
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "CİHAZLAR" }
                    Rectangle {
                        implicitWidth: btScanText.implicitWidth + 10
                        implicitHeight: 20; radius: 5
                        color: NetworkService.btDiscovering ? (theme ? theme.active : "#b0b0b0") : theme ? theme.hover : "#1A1A1F"
                        Text {
                            id: btScanText
                            anchors.centerIn: parent
                            text: NetworkService.btDiscovering ? "Durdur" : "Tara"
                            color: NetworkService.btDiscovering ? "#0A0A0C" : (theme ? theme.text : "#c2c6c8")
                            font.pixelSize: 8
                            font.family: theme ? theme.fontFamily : "Inter"
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (NetworkService.btDiscovering) NetworkService.setBtScanning(false)
                                else root._startScan()
                            }
                        }
                    }
                }
                Repeater {
                    model: NetworkService.btEnabled ? NetworkService.btDevicesSorted.slice(0, 4) : []
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: 6
                        color: btRowMouse.containsMouse || modelData.connected ? theme ? theme.hover : "#1A1A1F" : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 7; anchors.rightMargin: 7
                            spacing: 8
                            ColorizedIcon {
                                source: NetworkService.btIconSource(modelData)
                                iconSize: 15
                                iconColor: modelData.connected ? (theme ? theme.green : "#E4E4E8")
                                    : (theme ? theme.text : "#c2c6c8")
                            }
                            Text {
                                Layout.fillWidth: true
                                text: NetworkService.btDisplayName(modelData)
                                color: theme ? theme.text : "#c2c6c8"
                                font.pixelSize: 10
                                font.family: theme ? theme.fontFamily : "Inter"
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: NetworkService.btBatteryPct(modelData) >= 0
                                text: Math.max(0, NetworkService.btBatteryPct(modelData)) + "%"
                                color: theme ? theme.textMuted : "#8d959c"
                                font.pixelSize: 8
                                font.family: theme ? theme.fontFamily : "Inter"
                            }
                            Text {
                                text: modelData.connected ? "bağlı" : "bağlan"
                                color: modelData.connected ? (theme ? theme.green : "#E4E4E8")
                                    : (theme ? theme.textMuted : "#8d959c")
                                font.pixelSize: 8
                                font.family: theme ? theme.fontFamily : "Inter"
                            }
                        }
                        MouseArea {
                            id: btRowMouse
                            anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NetworkService.connectBt(modelData)
                        }
                    }
                }
                Text {
                    visible: NetworkService.btEnabled && NetworkService.btDevicesSorted.length === 0
                    text: NetworkService.btDiscovering ? "Cihaz taranıyor…" : "Cihaz bulunamadı"
                    color: theme ? theme.textMuted : "#8d959c"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "Inter"
                }
                Item { Layout.fillHeight: true }
            }
        }

        // Ses
        Item {
            anchors.fill: parent
            opacity: root.tab === "volume" ? 1 : 0
            visible: opacity > 0
            enabled: root.tab === "volume"
            Behavior on opacity { NumberAnimation { duration: 160 } }
            ColumnLayout {
                anchors.fill: parent
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "SES" }
                    Text {
                        text: AudioService.deviceName || "PipeWire"
                        color: theme ? theme.textMuted : "#8d959c"
                        font.pixelSize: 8; elide: Text.ElideRight
                        font.family: theme ? theme.fontFamily : "Inter"
                    }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    ColorizedIcon {
                        source: AudioService.muted ? root._icon + "audio-volume-muted-symbolic.svg"
                            : (AudioService.volume === 0 ? root._icon + "audio-volume-off-symbolic.svg"
                                : AudioService.volume >= 0.5 ? root._icon + "audio-volume-high-symbolic.svg"
                                : root._icon + "audio-volume-medium-symbolic.svg")
                        iconSize: 22
                        iconColor: AudioService.muted ? (theme ? theme.warn : "#E4E4E8") : (theme ? theme.text : "#c2c6c8")
                    }
                    Text {
                        Layout.fillWidth: true
                        text: AudioService.muted ? "Sessiz" : Math.round(AudioService.volume * 100) + "%"
                        color: theme ? theme.textBright : "#f7f7f7"
                        font.pixelSize: 18; font.bold: true
                        font.family: theme ? theme.fontFamily : "Inter"
                    }
                    Rectangle {
                        width: 44; height: 26; radius: 7
                        color: AudioService.muted ? (theme ? theme.hover : "#626262") : theme ? theme.hover : "#1A1A1F"
                        ColorizedIcon {
                            anchors.centerIn: parent
                            source: AudioService.muted ? root._icon + "audio-volume-muted-symbolic.svg"
                                : root._icon + "audio-volume-high-symbolic.svg"
                            iconSize: 14
                            iconColor: theme ? theme.text : "#c2c6c8"
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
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
                Rectangle { Layout.fillWidth: true; height: 1; color: theme ? theme.border : "#26262B" }
                Label { text: "ÇIKIŞ CİHAZLARI" }
                Flow {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 52
                    spacing: 4
                    Repeater {
                        model: AudioService.outputDevices.slice(0, 4)
                        DeviceChip {
                            theme: root.theme
                            label: AudioService._label(modelData)
                            selected: AudioService.defaultOutput === modelData
                            onClicked: AudioService.setDefaultOutput(modelData)
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        // Parlaklık
        Item {
            anchors.fill: parent
            opacity: root.tab === "brightness" ? 1 : 0
            visible: opacity > 0
            enabled: root.tab === "brightness"
            Behavior on opacity { NumberAnimation { duration: 160 } }
            onVisibleChanged: if (visible) BrightnessService.detectExternal()

            ColumnLayout {
                anchors.fill: parent
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "PARLAKLIK" }
                    Text {
                        text: "Birlikte"; color: theme ? theme.textMuted : "#8d959c"
                        font.pixelSize: 8
                        font.family: theme ? theme.fontFamily : "Inter"
                    }
                    Toggle {
                        checked: root.brightSync
                        onToggled: root.brightSync = !root.brightSync
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    ColorizedIcon {
                        source: root._icon + "computer-symbolic.svg"; iconSize: 16
                        iconColor: theme ? theme.textMuted : "#8d959c"
                    }
                    Text {
                        Layout.fillWidth: true
                        text: BrightnessService.deviceName
                        color: theme ? theme.text : "#c2c6c8"
                        font.pixelSize: 10
                        font.family: theme ? theme.fontFamily : "Inter"
                        elide: Text.ElideRight
                    }
                    Text {
                        text: Math.round(BrightnessService.value * 100) + "%"
                        color: theme ? theme.textBright : "#f7f7f7"
                        font.pixelSize: 11; font.bold: true
                        font.family: theme ? theme.fontFamily : "Inter"
                    }
                }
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
                RowLayout {
                    Layout.fillWidth: true
                    ColorizedIcon {
                        source: root._icon + "computer-symbolic.svg"; iconSize: 16
                        iconColor: BrightnessService.externalAvailable
                            ? (theme ? theme.active : "#E4E4E8") : (theme ? theme.textMuted : "#8d959c")
                    }
                    Text {
                        Layout.fillWidth: true
                        text: BrightnessService.externalName
                        color: BrightnessService.externalAvailable
                            ? (theme ? theme.text : "#c2c6c8") : (theme ? theme.textMuted : "#8d959c")
                        font.pixelSize: 10
                        font.family: theme ? theme.fontFamily : "Inter"
                        elide: Text.ElideRight
                    }
                    Text {
                        text: BrightnessService.externalAvailable
                            ? Math.round(BrightnessService.externalValue * 100) + "%" : "yok"
                        color: theme ? theme.textBright : "#f7f7f7"
                        font.pixelSize: 11; font.bold: true
                        font.family: theme ? theme.fontFamily : "Inter"
                    }
                }
                LevelSlider {
                    Layout.fillWidth: true
                    theme: root.theme
                    enabled: BrightnessService.externalAvailable
                    opacity: BrightnessService.externalAvailable ? 1 : 0.45
                    value: BrightnessService.externalValue
                    onMoved: function(v) {
                        if (root.brightSync) BrightnessService.setBoth(v)
                        else BrightnessService.setExternal(v)
                    }
                }
                Text {
                    visible: !BrightnessService.externalAvailable
                    text: BrightnessService.externalToolAvailable
                        ? "Harici monitör algılanamadı" : "Harici monitör için ddcutil gerekli"
                    color: theme ? theme.warn : "#E4E4E8"
                    font.pixelSize: 8; wrapMode: Text.Wrap
                    font.family: theme ? theme.fontFamily : "Inter"
                }
                Item { Layout.fillHeight: true }
            }
        }

        // Pil
        Item {
            anchors.fill: parent
            opacity: root.tab === "battery" ? 1 : 0
            visible: opacity > 0
            enabled: root.tab === "battery"
            Behavior on opacity { NumberAnimation { duration: 160 } }
            ColumnLayout {
                anchors.fill: parent
                spacing: 5
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    ColorizedIcon {
                        source: root._icon + "battery-android-frame-6.svg"; iconSize: 22
                        iconColor: theme ? theme.active : "#E4E4E8"
                    }
                    Text {
                        Layout.fillWidth: true
                        text: Math.round((PowerService.battery?.percentage || 0) * 100) + "%"
                        color: theme ? theme.textBright : "#f7f7f7"
                        font.pixelSize: 22; font.bold: true
                        font.family: theme ? theme.fontFamily : "Inter"
                    }
                    Text {
                        text: PowerService.onBatteryPower ? "pilde" : "prizde"
                        color: theme ? theme.textMuted : "#8d959c"
                        font.pixelSize: 9
                        font.family: theme ? theme.fontFamily : "Inter"
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "ŞARJ SINIRI (%" + PowerService.chargeThreshold + ")" }
                    Toggle {
                        checked: PowerService.chargeLimitEnabled
                        onToggled: PowerService.setChargeLimit(!PowerService.chargeLimitEnabled)
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "OTOMATİK PİL TASARRUFU" }
                    Toggle {
                        checked: PowerService.autoBatterySaver
                        onToggled: PowerService.setAutoBatterySaver(!PowerService.autoBatterySaver)
                    }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: theme ? theme.border : "#26262B" }
                Label { text: "GÜÇ MODU" }
                RowLayout {
                    Layout.fillWidth: true; spacing: 3
                    Repeater {
                        model: PowerService.modes
                        delegate: Rectangle {
                            Layout.fillWidth: true; height: 26; radius: 6
                            color: PowerService.mode === modelData ? "#E4E4E8" : "#141418"
                            Text {
                                anchors.centerIn: parent
                                text: modelData === "Power Saver" ? "Tasarruf"
                                    : modelData === "Performance" ? "Performans"
                                    : modelData === "Balanced" ? "Dengeli" : modelData
                                color: PowerService.mode === modelData ? "#0A0A0C" : (theme ? theme.text : "#c2c6c8")
                                font.pixelSize: 8; font.bold: true
                                font.family: theme ? theme.fontFamily : "Inter"
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: PowerService.setMode(modelData)
                            }
                        }
                    }
                }
                Label { text: "UYKU ZAMANLAYICI" }
                RowLayout {
                    Layout.fillWidth: true; spacing: 3
                    Repeater {
                        model: PowerService.sleepOptions
                        delegate: Rectangle {
                            Layout.fillWidth: true; height: 23; radius: 5
                            color: PowerService.sleepMinutes === modelData ? "#E4E4E8" : "#141418"
                            Text {
                                anchors.centerIn: parent
                                text: modelData === 0 ? "Kapalı" : modelData + " dk"
                                color: PowerService.sleepMinutes === modelData ? "#0A0A0C" : (theme ? theme.text : "#c2c6c8")
                                font.pixelSize: 7
                                font.family: theme ? theme.fontFamily : "Inter"
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: PowerService.setSleepMinutes(modelData)
                            }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        // Bildirim
        Item {
            anchors.fill: parent
            opacity: root.tab === "notifications" ? 1 : 0
            visible: opacity > 0
            enabled: root.tab === "notifications"
            Behavior on opacity { NumberAnimation { duration: 160 } }
            ColumnLayout {
                anchors.fill: parent
                spacing: 5
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: AppState.dndEnabled ? "RAHATSIZ ETMEYİN AÇIK" : "BİLDİRİMLER" }
                    Toggle {
                        checked: AppState.dndEnabled
                        onToggled: root.toggleDnd()
                    }
                    Text {
                        visible: _notifCount > 0
                        text: "Temizle"
                        color: theme ? theme.textMuted : "#8d959c"
                        font.pixelSize: 8
                        font.family: theme ? theme.fontFamily : "Inter"
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: root.clearAll()
                        }
                    }
                }
                Repeater {
                    model: root._notifItems()
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 44
                        radius: 6
                        color: theme ? theme.hover : "#1A1A1F"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 7; anchors.rightMargin: 5
                            spacing: 6
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.summary || "Bildirim"
                                    color: theme ? theme.text : "#c2c6c8"
                                    font.pixelSize: 10; font.bold: true
                                    font.family: theme ? theme.fontFamily : "Inter"
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: (modelData.body || "") !== ""
                                    text: modelData.body || ""
                                    color: theme ? theme.textMuted : "#8d959c"
                                    font.pixelSize: 8
                                    font.family: theme ? theme.fontFamily : "Inter"
                                    elide: Text.ElideRight
                                }
                            }
                            Text {
                                text: "×"
                                color: theme ? theme.textMuted : "#8d959c"
                                font.pixelSize: 15
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.dismissNotif(modelData.id)
                                }
                            }
                        }
                    }
                }
                Text {
                    visible: _notifCount === 0
                    text: "Bildirim yok"
                    color: theme ? theme.textMuted : "#8d959c"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "Inter"
                }
                Item { Layout.fillHeight: true }
            }
        }

        // Güç
        Item {
            anchors.fill: parent
            opacity: root.tab === "power" ? 1 : 0
            visible: opacity > 0
            enabled: root.tab === "power"
            Behavior on opacity { NumberAnimation { duration: 160 } }
            ColumnLayout {
                anchors.fill: parent
                spacing: 4
                Label { text: "SİSTEM" }
                ActionRow {
                    iconFile: "system-lock-screen-symbolic.svg"; labelText: "Kilit"
                    subText: "Oturumu kilitle"
                    onClicked: Quickshell.execDetached(["sh", "-c",
                        "$HOME/.config/quickshell/lockscreen/lock.sh"])
                }
                ActionRow {
                    iconFile: "system-suspend-symbolic.svg"; labelText: "Uyku"
                    subText: "Sistemi askıya al"
                    onClicked: Quickshell.execDetached(["systemctl", "suspend"])
                }
                ActionRow {
                    iconFile: "system-reboot-symbolic.svg"; labelText: "Yeniden Başlat"
                    subText: "Sistemi yeniden başlat"
                    onClicked: Quickshell.execDetached(["systemctl", "reboot"])
                }
                ActionRow {
                    iconFile: "system-shutdown-symbolic.svg"; labelText: "Kapat"
                    subText: "Sistemi kapat"
                    onClicked: Quickshell.execDetached(["systemctl", "poweroff"])
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}
