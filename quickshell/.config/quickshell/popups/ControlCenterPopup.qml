// ============================================================
// KONTROL MERKEZİ — 380 px, opak siyah modüler panel
// Hızlı kontroller + Wi-Fi/Bluetooth + ses + parlaklık + pil
// + bildirimler + güç/oturum aksiyonları.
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
    property string targetSection: "wifi"
    property int request: 0
    property int maxHeight: 720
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
    readonly property int pad: 14
    readonly property int headerH: 34
    readonly property int _notifCount: notificationModel ? notificationModel.count : 0
    readonly property real preferredHeight: Math.min(maxHeight,
        Math.ceil(headerH + 10 + contentColumn.implicitHeight + pad * 2))

    property string expandedSection: "wifi"
    property bool wifiPasswordMode: false
    property var pendingWifi: null
    property string wifiError: ""
    property bool brightSync: true
    property string armedAction: ""

    onPreferredHeightChanged: _syncHeight()
    Component.onCompleted: if (visible) _syncHeight()

    function _syncHeight() {
        if (!visible || width < 200 || preferredHeight < 240)
            return
        AppState.controlCenterHeight = preferredHeight
    }

    onVisibleChanged: {
        if (visible) {
            AppState.controlCenterKeyboard = false
            BrightnessService.detectExternal()
            _syncHeight()
            _focusSection(targetSection)
        } else {
            _cancelWifiPassword()
            armedAction = ""
            AppState.controlCenterKeyboard = false
        }
    }
    onTargetSectionChanged: if (visible) _focusSection(targetSection)
    onRequestChanged: if (visible) _focusSection(targetSection)

    function closePanel() {
        armedAction = ""
        AppState.controlCenterKeyboard = false
        AppState.activePopup = ""
    }

    function _focusSection(section) {
        if (expandedSection === "wifi" && section !== "wifi")
            _cancelWifiPassword()
        if (section === "wifi" || section === "bluetooth") {
            expandedSection = section
        } else if (expandedSection === "wifi" || expandedSection === "bluetooth") {
            expandedSection = ""
        }
        sectionScrollTimer.restart()
    }

    Timer {
        id: sectionScrollTimer
        interval: 90
        repeat: false
        onTriggered: {
            // Wi-Fi/Bluetooth açılışında hızlı kontroller görünür kalsın.
            if (targetSection === "wifi" || targetSection === "bluetooth") {
                scroll.contentY = 0
                return
            }
            var target = targetSection === "audio" ? audioCard
                : targetSection === "brightness" ? brightnessCard
                : targetSection === "battery" ? batteryCard
                : targetSection === "notifications" ? notificationsCard
                : targetSection === "power" ? powerCard
                : connectivityCard
            if (!target) return
            var y = Math.max(0, Math.min(scroll.contentHeight - scroll.height, target.y))
            scroll.contentY = y
        }
    }

    function _cancelWifiPassword() {
        wifiPasswordMode = false
        pendingWifi = null
        wifiError = ""
        AppState.controlCenterKeyboard = false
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
            passwordScrollTimer.restart()
        }
    }

    function _submitWifi() {
        if (!pendingWifi || !wifiPassword) return
        NetworkService.connectWifi(pendingWifi, wifiPassword.text)
        _cancelWifiPassword()
    }

    function _startScan() {
        if (!visible) return
        if (NetworkService.wifiEnabled) {
            NetworkService.setWifiScanning(true)
            wifiScanTimer.restart()
        }
        if (NetworkService.btEnabled) {
            NetworkService.setBtScanning(true)
            btScanTimer.restart()
        }
    }

    function _power(action) {
        if (action === "reboot" || action === "poweroff") {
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

    Timer {
        id: focusTimer
        interval: 160
        repeat: false
        onTriggered: if (root.wifiPasswordMode && wifiPassword) wifiPassword.forceActiveFocus()
    }
    Timer {
        id: passwordScrollTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (!root.wifiPasswordMode || !wifiPasswordRow)
                return
            var p = wifiPasswordRow.mapToItem(contentColumn, 0, 0)
            var y = Math.max(0, Math.min(scroll.contentHeight - scroll.height, p.y - 8))
            scroll.contentY = y
        }
    }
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
    Timer {
        id: powerArmTimer
        interval: 3000; repeat: false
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
        color: checked ? (root.theme ? root.theme.active : "#E4E4E8")
            : (root.theme ? root.theme.empty : "#141418")
        border.color: checked ? (root.theme ? root.theme.active : "#E4E4E8")
            : (root.theme ? root.theme.border : "#26262B")
        border.width: 1
        Rectangle {
            x: toggle.checked ? parent.width - width - 2 : 2
            y: 2; width: 18; height: 18; radius: 9
            color: toggle.checked ? "#0A0A0C" : (root.theme ? root.theme.text : "#D4D4DA")
            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: toggle.toggled()
        }
    }

    component SectionLabel: Text {
        text: ""
        color: root.mutedColor
        font.pixelSize: 10
        font.bold: true
        font.letterSpacing: 0.5
        font.family: root.fontFamily
        Layout.fillWidth: true
    }

    component QuickTile: Rectangle {
        id: tile
        property string iconFile: ""
        property string labelText: ""
        property string statusText: ""
        property bool active: false
        signal clicked()
        Layout.fillWidth: true
        Layout.preferredHeight: 66
        radius: 12
        color: tile.active ? root.accent : root.card
        border.color: tile.active ? root.accent : root.border
        border.width: 1
        Behavior on color { ColorAnimation { duration: 140 } }

        Column {
            anchors.centerIn: parent
            spacing: 3
            ColorizedIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                source: tile.iconFile.indexOf("/") >= 0 ? tile.iconFile : root._icon + tile.iconFile
                iconSize: 20
                iconColor: tile.active ? "#0A0A0C" : root.mutedColor
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tile.labelText
                color: tile.active ? "#0A0A0C" : root.textColor
                font.pixelSize: 10
                font.bold: true
                font.family: root.fontFamily
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: tile.width - 12
                text: tile.statusText
                color: tile.active ? "#0A0A0C" : root.mutedColor
                opacity: tile.active ? 0.65 : 1
                font.pixelSize: 8
                font.family: root.fontFamily
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }

    component ConnectionRow: Rectangle {
        id: conn
        property string iconFile: ""
        property string title: ""
        property string status: ""
        property bool checked: false
        property bool expanded: false
        signal toggled()
        signal rowClicked()
        Layout.fillWidth: true
        Layout.preferredHeight: 40
        radius: 8
        color: connMouse.containsMouse ? root.hover : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8; anchors.rightMargin: 8
            spacing: 8
            ColorizedIcon {
                source: conn.iconFile.indexOf("/") >= 0 ? conn.iconFile : root._icon + conn.iconFile
                iconSize: 17
                iconColor: conn.checked ? root.accent : root.mutedColor
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 0
                Text {
                    text: conn.title
                    color: root.brightColor
                    font.pixelSize: 11; font.bold: true
                    font.family: root.fontFamily
                }
                Text {
                    text: conn.status
                    color: root.mutedColor
                    font.pixelSize: 8
                    font.family: root.fontFamily
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
            Toggle {
                checked: conn.checked
                onToggled: conn.toggled()
            }
            Text {
                text: "›"
                color: root.mutedColor
                font.pixelSize: 15
                rotation: conn.expanded ? 90 : 0
                Behavior on rotation { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }
        }
        MouseArea {
            id: connMouse
            anchors.fill: parent
            anchors.rightMargin: 20
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: conn.rowClicked()
        }
    }

    component PowerButton: Rectangle {
        id: pwr
        property string iconFile: ""
        property string labelText: ""
        property string action: ""
        property bool armed: false
        Layout.fillWidth: true
        Layout.preferredHeight: 54
        radius: 10
        color: pwrMouse.containsMouse || pwr.armed ? root.hover : root.card
        border.color: pwr.armed ? root.accent : root.border
        border.width: 1
        Behavior on color { ColorAnimation { duration: 120 } }

        Column {
            anchors.centerIn: parent
            spacing: 3
            ColorizedIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                source: root._icon + pwr.iconFile
                iconSize: 18
                iconColor: pwr.armed ? root.accent : root.textColor
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: pwr.armed ? "Emin misin?" : pwr.labelText
                color: pwr.armed ? root.accent : root.textColor
                font.pixelSize: pwr.armed ? 8 : 9
                font.bold: pwr.armed
                font.family: root.fontFamily
            }
        }
        MouseArea {
            id: pwrMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root._power(pwr.action)
        }
    }

    // ---- zemin -------------------------------------------------
    Rectangle {
        anchors.fill: parent
        radius: theme ? theme.popupRadius : 20
        color: theme ? theme.bgPopup : "#0A0A0C"
        border.color: root.border
        border.width: 1
    }

    // ---- sabit başlık ------------------------------------------
    Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: root.pad
        anchors.leftMargin: root.pad
        anchors.rightMargin: root.pad
        height: root.headerH

        Column {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            Text {
                text: "Kontrol Merkezi"
                color: root.brightColor
                font.pixelSize: 13
                font.bold: true
                font.family: root.fontFamily
            }
            Text {
                text: "Sistem ve bağlantılar"
                color: root.mutedColor
                font.pixelSize: 8
                font.family: root.fontFamily
            }
        }

        Rectangle {
            width: 26; height: 26; radius: 7
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            color: closeMouse.containsMouse ? root.hover : "transparent"
            Text {
                anchors.centerIn: parent
                text: "×"
                color: root.textColor
                font.pixelSize: 15
                font.family: root.fontFamily
            }
            MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closePanel()
            }
        }
    }

    // ---- kaydırılabilir içerik ---------------------------------
    Flickable {
        id: scroll
        anchors.top: header.bottom
        anchors.topMargin: 10
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.pad
        anchors.rightMargin: root.pad
        anchors.bottomMargin: root.pad
        clip: true
        contentWidth: width
        contentHeight: contentColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
            id: contentColumn
            width: scroll.width
            spacing: 10

            // Hızlı kontroller
            RowLayout {
                width: parent.width
                spacing: 8
                QuickTile {
                    iconFile: NetworkService.wifiEnabled
                        ? (NetworkService.connectedWifi
                            ? NetworkService.wifiSignalIcon(NetworkService.connectedSignal, true)
                            : "network-wireless-signal-none-symbolic.svg")
                        : "network-wireless-signal-none-symbolic.svg"
                    labelText: "Wi-Fi"
                    statusText: NetworkService.wifiEnabled
                        ? (NetworkService.connectedSsid || "Açık")
                        : "Kapalı"
                    active: NetworkService.wifiEnabled
                    onClicked: {
                        NetworkService.toggleWifi()
                        root._cancelWifiPassword()
                    }
                }
                QuickTile {
                    iconFile: NetworkService.btEnabled
                        ? (NetworkService.btConnectedCount > 0
                            ? "network-bluetooth-connected-symbolic.svg"
                            : "network-bluetooth-activated-symbolic.svg")
                        : "network-bluetooth-inactive-symbolic.svg"
                    labelText: "Bluetooth"
                    statusText: NetworkService.btEnabled
                        ? (NetworkService.btConnectedDevice
                            ? NetworkService.btDisplayName(NetworkService.btConnectedDevice)
                            : "Açık")
                        : "Kapalı"
                    active: NetworkService.btEnabled
                    onClicked: NetworkService.toggleBt()
                }
                QuickTile {
                    iconFile: AppState.dndEnabled
                        ? "notifications-disabled-symbolic.svg"
                        : "notifications-symbolic.svg"
                    labelText: "Rahatsız Etme"
                    statusText: AppState.dndEnabled ? "Açık" : "Kapalı"
                    active: AppState.dndEnabled
                    onClicked: root.toggleDnd()
                }
            }

            // Bağlantı kartı
            Rectangle {
                id: connectivityCard
                width: parent.width
                implicitHeight: connectivityCol.implicitHeight + 24
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    id: connectivityCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    SectionLabel { text: "BAĞLANTI" }

                    ConnectionRow {
                        iconFile: NetworkService.wifiEnabled
                            ? (NetworkService.connectedWifi
                                ? NetworkService.wifiSignalIcon(NetworkService.connectedSignal, true)
                                : "network-wireless-signal-none-symbolic.svg")
                            : "network-wireless-signal-none-symbolic.svg"
                        title: "Wi-Fi"
                        status: NetworkService.wifiEnabled
                            ? (NetworkService.connectedSsid || "Ağ seçilmedi")
                            : "Kapalı"
                        checked: NetworkService.wifiEnabled
                        expanded: root.expandedSection === "wifi"
                        onToggled: {
                            NetworkService.toggleWifi()
                            root._cancelWifiPassword()
                        }
                        onRowClicked: {
                            if (!NetworkService.wifiEnabled) return
                            if (root.expandedSection === "wifi") {
                                root.expandedSection = ""
                                root._cancelWifiPassword()
                            } else {
                                root.expandedSection = "wifi"
                            }
                        }
                    }

                    ColumnLayout {
                        visible: root.expandedSection === "wifi"
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            SectionLabel { text: "AĞLAR" }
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
                                    onClicked: {
                                        if (NetworkService.wifiScanning)
                                            NetworkService.setWifiScanning(false)
                                        else
                                            NetworkService.setWifiScanning(true)
                                    }
                                }
                            }
                        }

                        ListView {
                            id: wifiList
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(180, Math.max(36,
                                NetworkService.wifiNetworksSorted.length * 36))
                            clip: true
                            spacing: 2
                            model: NetworkService.wifiNetworksSorted
                            boundsBehavior: Flickable.StopAtBounds
                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AsNeeded
                                width: 3
                                contentItem: Rectangle {
                                    implicitWidth: 3; radius: 1.5
                                    color: root.border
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
                                    anchors.leftMargin: 7; anchors.rightMargin: 7
                                    spacing: 7
                                    ColorizedIcon {
                                        source: NetworkService.wifiSignalIcon(modelData.signalStrength, modelData.connected)
                                        iconSize: 15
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

                        Text {
                            visible: NetworkService.wifiEnabled && NetworkService.wifiNetworksSorted.length === 0
                            text: NetworkService.wifiScanning ? "Ağ taranıyor…" : "Ağ bulunamadı"
                            color: root.mutedColor
                            font.pixelSize: 9
                            font.family: root.fontFamily
                        }

                        RowLayout {
                            id: wifiPasswordRow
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
                                    color: root.hover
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
                                color: root.hover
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

                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: root.border
                        opacity: 0.7
                    }

                    ConnectionRow {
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
                        checked: NetworkService.btEnabled
                        expanded: root.expandedSection === "bluetooth"
                        onToggled: NetworkService.toggleBt()
                        onRowClicked: {
                            if (!NetworkService.btEnabled) return
                            root._cancelWifiPassword()
                            root.expandedSection = root.expandedSection === "bluetooth" ? "" : "bluetooth"
                        }
                    }

                    ColumnLayout {
                        visible: root.expandedSection === "bluetooth"
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            SectionLabel { text: "CİHAZLAR" }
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
                                    onClicked: {
                                        if (NetworkService.btDiscovering)
                                            NetworkService.setBtScanning(false)
                                        else
                                            NetworkService.setBtScanning(true)
                                    }
                                }
                            }
                        }

                        ListView {
                            id: btList
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(180, Math.max(36,
                                NetworkService.btDevicesSorted.length * 38))
                            clip: true
                            spacing: 2
                            model: NetworkService.btEnabled ? NetworkService.btDevicesSorted : []
                            boundsBehavior: Flickable.StopAtBounds
                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AsNeeded
                                width: 3
                                contentItem: Rectangle {
                                    implicitWidth: 3; radius: 1.5
                                    color: root.border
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
                                    anchors.leftMargin: 7; anchors.rightMargin: 7
                                    spacing: 7
                                    ColorizedIcon {
                                        source: NetworkService.btIconSource(modelData)
                                        iconSize: 15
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
                                    anchors.rightMargin: 34
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.connectBt(modelData)
                                }
                            }
                        }

                        Text {
                            visible: NetworkService.btEnabled && NetworkService.btDevicesSorted.length === 0
                            text: NetworkService.btDiscovering ? "Cihaz taranıyor…" : "Cihaz bulunamadı"
                            color: root.mutedColor
                            font.pixelSize: 9
                            font.family: root.fontFamily
                        }
                    }
                }
            }

            // Ses kartı
            Rectangle {
                id: audioCard
                width: parent.width
                implicitHeight: audioCol.implicitHeight + 24
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    id: audioCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "SES" }
                        Text {
                            text: AudioService.deviceName
                            color: root.mutedColor
                            font.pixelSize: 8
                            font.family: root.fontFamily
                            elide: Text.ElideRight
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        ColorizedIcon {
                            source: AudioService.muted ? root._icon + "audio-volume-muted-symbolic.svg"
                                : (AudioService.volume === 0 ? root._icon + "audio-volume-off-symbolic.svg"
                                    : AudioService.volume >= 0.5 ? root._icon + "audio-volume-high-symbolic.svg"
                                    : root._icon + "audio-volume-medium-symbolic.svg")
                            iconSize: 20
                            iconColor: AudioService.muted ? root.mutedColor : root.accent
                        }
                        Text {
                            Layout.fillWidth: true
                            text: AudioService.muted ? "Sessiz" : "Çıkış"
                            color: root.brightColor
                            font.pixelSize: 13; font.bold: true
                            font.family: root.fontFamily
                        }
                        Rectangle {
                            width: 34; height: 26; radius: 7
                            color: root.hover
                            ColorizedIcon {
                                anchors.centerIn: parent
                                source: AudioService.muted ? root._icon + "audio-volume-muted-symbolic.svg"
                                    : root._icon + "audio-volume-high-symbolic.svg"
                                iconSize: 14
                                iconColor: AudioService.muted ? root.mutedColor : root.textColor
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
                        showValue: true
                        theme: root.theme
                        value: AudioService.volume
                        muted: AudioService.muted
                        onMoved: function(v) { AudioService.setVolume(v) }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        ColorizedIcon {
                            source: AudioService.micMuted
                                ? root._icon + "microphone-sensitivity-muted-symbolic.svg"
                                : root._icon + "microphone-sensitivity-high-symbolic.svg"
                            iconSize: 17
                            iconColor: AudioService.micMuted ? root.mutedColor : root.accent
                        }
                        Text {
                            Layout.fillWidth: true
                            text: AudioService.micName
                            color: root.textColor
                            font.pixelSize: 10
                            font.family: root.fontFamily
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            width: 30; height: 24; radius: 6
                            color: root.hover
                            ColorizedIcon {
                                anchors.centerIn: parent
                                source: AudioService.micMuted
                                    ? root._icon + "microphone-sensitivity-muted-symbolic.svg"
                                    : root._icon + "microphone-sensitivity-high-symbolic.svg"
                                iconSize: 13
                                iconColor: AudioService.micMuted ? root.mutedColor : root.textColor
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

                    Rectangle { Layout.fillWidth: true; height: 1; color: root.border; opacity: 0.7 }

                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "ÇIKIŞ" }
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        spacing: 4
                        Repeater {
                            model: AudioService.outputDevices
                            DeviceChip {
                                theme: root.theme
                                label: AudioService._label(modelData)
                                selected: AudioService.defaultOutput === modelData
                                onClicked: AudioService.setDefaultOutput(modelData)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "GİRİŞ" }
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        spacing: 4
                        Repeater {
                            model: AudioService.inputDevices
                            DeviceChip {
                                theme: root.theme
                                label: AudioService._label(modelData)
                                selected: AudioService.defaultInput === modelData
                                onClicked: AudioService.setDefaultInput(modelData)
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 32
                        radius: 8
                        color: appsMouse.containsMouse ? root.hover : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8; anchors.rightMargin: 8
                            Text {
                                Layout.fillWidth: true
                                text: "Uygulama sesleri"
                                color: root.textColor
                                font.pixelSize: 10
                                font.family: root.fontFamily
                            }
                            Text {
                                text: AudioService.appStreams.length
                                color: root.mutedColor
                                font.pixelSize: 9
                                font.family: root.fontFamily
                            }
                            Text {
                                text: "›"
                                color: root.mutedColor
                                font.pixelSize: 14
                                rotation: root.expandedSection === "apps" ? 90 : 0
                                Behavior on rotation { NumberAnimation { duration: 140 } }
                            }
                        }
                        MouseArea {
                            id: appsMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.expandedSection = root.expandedSection === "apps" ? "" : "apps"
                        }
                    }

                    ColumnLayout {
                        visible: root.expandedSection === "apps"
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: AudioService.appStreams
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData ? String(modelData.name) : ""
                                        color: root.textColor
                                        font.pixelSize: 10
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
                                        width: 26; height: 22; radius: 5
                                        color: root.hover
                                        ColorizedIcon {
                                            anchors.centerIn: parent
                                            source: modelData && modelData.audio && modelData.audio.muted
                                                ? root._icon + "audio-volume-muted-symbolic.svg"
                                                : root._icon + "audio-volume-high-symbolic.svg"
                                            iconSize: 12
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
                                    Layout.fillWidth: true
                                    showValue: false
                                    theme: root.theme
                                    value: modelData && modelData.audio ? modelData.audio.volume : 0
                                    muted: modelData && modelData.audio ? modelData.audio.muted : false
                                    onMoved: function(v) { AudioService.setAppVolume(modelData, v) }
                                }
                            }
                        }
                        Text {
                            visible: AudioService.appStreams.length === 0
                            text: "Aktif uygulama sesi yok"
                            color: root.mutedColor
                            font.pixelSize: 9
                            font.family: root.fontFamily
                        }
                    }
                }
            }

            // Parlaklık kartı
            Rectangle {
                id: brightnessCard
                width: parent.width
                implicitHeight: brightnessCol.implicitHeight + 24
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    id: brightnessCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "PARLAKLIK" }
                        Text {
                            text: "Birlikte"
                            color: root.mutedColor
                            font.pixelSize: 8
                            font.family: root.fontFamily
                        }
                        Toggle {
                            checked: root.brightSync
                            onToggled: root.brightSync = !root.brightSync
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        ColorizedIcon {
                            source: root._icon + "computer-symbolic.svg"
                            iconSize: 16
                            iconColor: root.accent
                        }
                        Text {
                            Layout.fillWidth: true
                            text: BrightnessService.deviceName
                            color: root.textColor
                            font.pixelSize: 10
                            font.family: root.fontFamily
                            elide: Text.ElideRight
                        }
                        Text {
                            text: Math.round(BrightnessService.value * 100) + "%"
                            color: root.mutedColor
                            font.pixelSize: 9; font.bold: true
                            font.family: root.fontFamily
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
                            source: root._icon + "computer-symbolic.svg"
                            iconSize: 16
                            iconColor: BrightnessService.externalAvailable ? root.accent : root.mutedColor
                        }
                        Text {
                            Layout.fillWidth: true
                            text: BrightnessService.externalName
                            color: BrightnessService.externalAvailable ? root.textColor : root.mutedColor
                            font.pixelSize: 10
                            font.family: root.fontFamily
                            elide: Text.ElideRight
                        }
                        Text {
                            text: BrightnessService.externalAvailable
                                ? Math.round(BrightnessService.externalValue * 100) + "%" : "yok"
                            color: root.mutedColor
                            font.pixelSize: 9; font.bold: true
                            font.family: root.fontFamily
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
                }
            }

            // Pil kartı
            Rectangle {
                id: batteryCard
                width: parent.width
                implicitHeight: batteryCol.implicitHeight + 24
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    id: batteryCol
                    anchors.fill: parent
                    anchors.margins: 12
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
                                if (p > 70) return root._icon + "battery-android-frame-6.svg"
                                if (p > 50) return root._icon + "battery-android-frame-5.svg"
                                if (p > 30) return root._icon + "battery-android-frame-4.svg"
                                if (p > 10) return root._icon + "battery-android-frame-3.svg"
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
                        SectionLabel { text: "ŞARJ SINIRI (%" + PowerService.chargeThreshold + ")" }
                        Toggle {
                            checked: PowerService.chargeLimitEnabled
                            onToggled: PowerService.setChargeLimit(!PowerService.chargeLimitEnabled)
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "OTOMATİK PİL TASARRUFU" }
                        Toggle {
                            checked: PowerService.autoBatterySaver
                            onToggled: PowerService.setAutoBatterySaver(!PowerService.autoBatterySaver)
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: root.border; opacity: 0.7 }
                    SectionLabel { text: "GÜÇ MODU" }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Repeater {
                            model: PowerService.modes
                            delegate: Rectangle {
                                Layout.fillWidth: true
                                height: 26
                                radius: 6
                                color: PowerService.mode === modelData ? root.accent : root.hover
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

                    SectionLabel { text: "UYKU ZAMANLAYICI" }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Repeater {
                            model: PowerService.sleepOptions
                            delegate: Rectangle {
                                Layout.fillWidth: true
                                height: 24
                                radius: 5
                                color: PowerService.sleepMinutes === modelData ? root.accent : root.hover
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData === 0 ? "Kapalı" : modelData + " dk"
                                    color: PowerService.sleepMinutes === modelData ? "#0A0A0C" : root.textColor
                                    font.pixelSize: 9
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

            // Bildirimler kartı
            Rectangle {
                id: notificationsCard
                width: parent.width
                implicitHeight: notificationsCol.implicitHeight + 24
                radius: 14
                color: root.card
                border.color: root.border
                border.width: 1

                ColumnLayout {
                    id: notificationsCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "BİLDİRİMLER" }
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

                    ListView {
                        id: notifList
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(200, Math.max(0, root._notifCount * 46))
                        visible: root._notifCount > 0
                        clip: true
                        spacing: 2
                        model: root.notificationModel
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            width: notifList.width
                            height: 44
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
                        visible: root._notifCount === 0
                        text: "Bildirim yok"
                        color: root.mutedColor
                        font.pixelSize: 9
                        font.family: root.fontFamily
                    }
                }
            }

            // Güç çubuğu
            RowLayout {
                id: powerCard
                width: parent.width
                spacing: 8
                PowerButton {
                    iconFile: "system-lock-screen-symbolic.svg"
                    labelText: "Kilit"
                    action: "lock"
                }
                PowerButton {
                    iconFile: "system-suspend-symbolic.svg"
                    labelText: "Uyku"
                    action: "suspend"
                }
                PowerButton {
                    iconFile: "system-reboot-symbolic.svg"
                    labelText: "Yeniden Başlat"
                    action: "reboot"
                    armed: root.armedAction === "reboot"
                }
                PowerButton {
                    iconFile: "system-shutdown-symbolic.svg"
                    labelText: "Kapat"
                    action: "poweroff"
                    armed: root.armedAction === "poweroff"
                }
            }

            Item { width: 1; height: 1 }
        }
    }

    // İnce scroll göstergesi
    Rectangle {
        parent: scroll
        visible: scroll.contentHeight > scroll.height
        width: 3
        radius: 1.5
        x: scroll.width - width
        height: Math.max(24,
            scroll.height * scroll.height / Math.max(1, scroll.contentHeight))
        y: Math.max(0, Math.min(scroll.height - height,
            (scroll.contentY / Math.max(1, scroll.contentHeight - scroll.height))
                * (scroll.height - height)))
        color: root.mutedColor
        opacity: 0.55
        z: 20
    }
}
