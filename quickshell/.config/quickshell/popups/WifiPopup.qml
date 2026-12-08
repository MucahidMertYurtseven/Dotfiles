// ============================================================
// WI-FI POPUP'I — native NetworkManager (Quickshell.Networking)
// Ağ tarama, bağlanma, şifre girme, unutma ve bağlantı kesme.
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

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"

    // Şifre istemi
    property var _pendingNetwork: null
    property bool _passwordMode: false
    property string _password: ""
    property string _error: ""

    property bool _qrOpen: false
    property int _qrNonce: 0
    property string _qrError: ""

    anchors.fill: parent

    function _showQr() {
        if (!NetworkService.connectedSsid) return
        _qrError = ""
        _qrOpen = true
        qrProc.command = [
            "/bin/sh",
            Quickshell.shellDir + "/scripts/wifi_qr.sh",
            NetworkService.connectedSsid,
            "/tmp/qs_wifi_qr.png"
        ]
        qrProc.running = true
    }

    function _closeQr() {
        _qrOpen = false
    }

    function _startScan() {
        NetworkService.setWifiScanning(true)
        scanStopTimer.restart()
    }

    function _cancelPassword() {
        _passwordMode = false
        _pendingNetwork = null
        _password = ""
    }

    function _submitPassword() {
        if (!_pendingNetwork) return
        NetworkService.connectWifi(_pendingNetwork, _password)
        _passwordMode = false
        _error = ""
        _password = ""
    }

    function _onNetworkClicked(net) {
        if (!net || net.connected) return
        _error = ""
        if (net.known || !NetworkService.wifiIsSecured(net)) {
            NetworkService.connectWifi(net)
        } else if (NetworkService.wifiIsEnterprise(net)) {
            _error = "Kurumsal ağ: terminal veya nm-connection-editor ile bağlanmalı"
        } else {
            _pendingNetwork = net
            _password = ""
            _passwordMode = true
            Qt.callLater(function() { if (passwordInput) passwordInput.forceActiveFocus() })
        }
    }

    onVisibleChanged: {
        if (visible) {
            _error = ""
            _cancelPassword()
            _startScan()
        } else {
            scanStopTimer.stop()
            NetworkService.setWifiScanning(false)
            _cancelPassword()
            _qrOpen = false
        }
    }

    Timer {
        id: scanStopTimer
        interval: 10000
        repeat: false
        onTriggered: NetworkService.setWifiScanning(false)
    }

    Process {
        id: qrProc
        command: []
        running: false
        onExited: root._qrNonce++
    }

    // Popup arkaplanı
    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgPopupBlur : "#b2143630"
        radius: theme ? theme.popupRadius : 12
        border.color: theme ? theme.border : "#6637756a"; border.width: 1
        clip: true
    }

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; margins: theme?.popupPad ?? 12 }
        spacing: 8

        // Header: ikon + durum + toggle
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
                    ? (NetworkService.connectedWifi ? (theme ? theme.green : "#78c293") : (theme ? theme.text : "#c2c6c5"))
                    : (theme ? theme.textMuted : "#7fbcb1")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: {
                        if (!NetworkService.wifiAvailable) return "Wi-Fi bulunamadı"
                        if (!NetworkService.wifiEnabled) return "Wi-Fi Kapalı"
                        if (NetworkService.connectedSsid) return NetworkService.connectedSsid
                        return "Wi-Fi Açık"
                    }
                    color: NetworkService.wifiEnabled
                        ? (theme ? theme.textBright : "#f7f7f7")
                        : (theme ? theme.textMuted : "#7fbcb1")
                    font.pixelSize: 13
                    font.bold: true
                    font.family: theme ? theme.fontFamily : "monospace"
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                Text {
                    visible: NetworkService.wifiEnabled && NetworkService.connectedWifi
                    text: {
                        if (!NetworkService.connectedWifi) return ""
                        var pct = Math.round((NetworkService.connectedSignal || 0) * 100)
                        var sec = NetworkService.wifiSecurityText(NetworkService.connectedWifi)
                        return sec + " · %" + pct
                    }
                    color: theme ? theme.textMuted : "#7fbcb1"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                }
            }

            // Wi-Fi toggle
            Rectangle {
                width: 44; height: 24; radius: 12
                color: NetworkService.wifiEnabled
                    ? (theme ? theme.active : "#a6ddd3")
                    : (theme ? theme.empty : "#33796d")
                Rectangle {
                    x: NetworkService.wifiEnabled ? parent.width - width - 2 : 2; y: 2
                    width: 20; height: 20; radius: 10
                    color: NetworkService.wifiEnabled ? "#ffffff" : (theme ? theme.text : "#c2c6c5")
                    Behavior on x { NumberAnimation { duration: 150 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NetworkService.toggleWifi()
                }
            }
        }

        // Ayraç
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: theme ? theme.border : "#6637756a"
            opacity: 0.6
        }

        // Alt başlık + tarama / bağlantı kes
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: NetworkService.wifiEnabled ? "Ağlar" : "Wi-Fi kapalı"
                color: theme ? theme.textMuted : "#7fbcb1"
                font.pixelSize: 10
                font.family: theme ? theme.fontFamily : "monospace"
                Layout.fillWidth: true
            }

            Rectangle {
                visible: NetworkService.wifiEnabled && NetworkService.connectedWifi
                implicitWidth: qrText.implicitWidth + 12
                implicitHeight: 20
                radius: 5
                color: theme ? theme.hover : "#53b6a4"
                Text {
                    id: qrText
                    anchors.centerIn: parent
                    text: "QR"
                    color: theme ? theme.textBright : "#f7f7f7"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._showQr()
                }
            }

            Rectangle {
                visible: NetworkService.wifiEnabled && NetworkService.connectedWifi
                implicitWidth: disconnectText.implicitWidth + 12
                implicitHeight: 20
                radius: 5
                color: theme ? theme.empty : "#336279"
                Text {
                    id: disconnectText
                    anchors.centerIn: parent
                    text: "Bağlantıyı Kes"
                    color: theme ? theme.text : "#c2c6c5"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NetworkService.disconnectWifi()
                }
            }

            Rectangle {
                visible: NetworkService.wifiEnabled
                implicitWidth: scanText.implicitWidth + 12
                implicitHeight: 20
                radius: 5
                color: theme ? theme.hover : "#53b6a4"
                Text {
                    id: scanText
                    anchors.centerIn: parent
                    text: NetworkService.wifiScanning ? "Tarıyor…" : "Tara"
                    color: theme ? theme.textBright : "#f7f7f7"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._startScan()
                }
            }
        }

        // Hata
        Text {
            Layout.fillWidth: true
            visible: root._error !== ""
            text: root._error
            color: theme ? theme.warn : "#d09caa"
            font.pixelSize: 10
            font.family: theme ? theme.fontFamily : "monospace"
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            maximumLineCount: 2
        }

        // Ağ listesi
        ScrollView {
            id: wifiScroll
            Layout.fillHeight: true
            Layout.fillWidth: true
            clip: true
            contentWidth: availableWidth
            ScrollBar.vertical.policy: ScrollBar.AsNeeded
            ScrollBar.vertical.interactive: true

            Column {
                width: wifiScroll.availableWidth
                spacing: 4

                Repeater {
                    model: NetworkService.wifiEnabled ? NetworkService.wifiNetworksSorted : []

                    Column {
                        id: netDelegate
                        width: parent.width
                        spacing: 3
                        property var net: modelData

                        // Cihaz satırı
                        Rectangle {
                            id: netRow
                            width: parent.width
                            implicitHeight: 38
                            radius: 6
                            color: (netDelegate.net && netDelegate.net.connected) || netHover.containsMouse
                                ? (theme ? theme.hover : "#53b6a4")
                                : "transparent"

                            MouseArea {
                                id: netHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root._onNetworkClicked(netDelegate.net)
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8; anchors.rightMargin: 16
                                spacing: 8

                                ColorizedIcon {
                                    source: NetworkService.wifiSignalIcon(netDelegate.net.signalStrength, netDelegate.net.connected)
                                    iconSize: 16
                                    iconColor: netDelegate.net.connected
                                        ? (theme ? theme.green : "#78c293")
                                        : (theme ? theme.text : "#c2c6c5")
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        text: netDelegate.net.name
                                        color: netDelegate.net.connected
                                            ? (theme ? theme.textBright : "#f7f7f7")
                                            : (theme ? theme.text : "#c2c6c5")
                                        font.pixelSize: 12
                                        font.family: theme ? theme.fontFamily : "monospace"
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: NetworkService.wifiSecurityText(netDelegate.net)
                                        color: theme ? theme.textMuted : "#7fbcb1"
                                        font.pixelSize: 9
                                        font.family: theme ? theme.fontFamily : "monospace"
                                    }
                                }

                                Text {
                                    visible: netDelegate.net.connected
                                    text: "●"
                                    color: theme ? theme.green : "#78c293"
                                    font.pixelSize: 10
                                }

                                Text {
                                    visible: netDelegate.net.known && !netDelegate.net.connected
                                    text: "Unut"
                                    color: theme ? theme.textMuted : "#7fbcb1"
                                    font.pixelSize: 9
                                    font.family: theme ? theme.fontFamily : "monospace"
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: NetworkService.forgetWifi(netDelegate.net)
                                    }
                                }
                            }
                        }

                        // Bağlantı hatası
                        Connections {
                            target: netDelegate.net
                            function onConnectionFailed(reason) {
                                root._error = "Bağlantı başarısız (kod " + reason + ")"
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    visible: NetworkService.wifiEnabled && NetworkService.wifiNetworksSorted.length === 0
                    text: NetworkService.wifiScanning ? "Ağlar taranıyor…" : "Ağ bulunamadı"
                    color: theme ? theme.textMuted : "#7fbcb1"
                    font.pixelSize: 11
                    font.family: theme ? theme.fontFamily : "monospace"
                    topPadding: 8
                }
            }
        }
    }

    // Şifre paneli
    Rectangle {
        id: passwordPanel
        visible: root._passwordMode
        z: 20
        width: parent.width - 28
        height: 126
        anchors.centerIn: parent
        radius: 10
        color: theme ? theme.bgPopup : "#143545"
        border.color: theme ? theme.border : "#66376075"
        border.width: 1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: "Wi-Fi Şifresi"
                color: theme ? theme.textBright : "#f7f7f7"
                font.pixelSize: 12
                font.bold: true
                font.family: theme ? theme.fontFamily : "monospace"
            }

            Text {
                Layout.fillWidth: true
                text: root._pendingNetwork ? root._pendingNetwork.name : ""
                color: theme ? theme.textMuted : "#7fbcb1"
                font.pixelSize: 10
                font.family: theme ? theme.fontFamily : "monospace"
                elide: Text.ElideRight
            }

            TextInput {
                id: passwordInput
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                echoMode: TextInput.Password
                color: theme ? theme.text : "#c2c6c5"
                selectionColor: theme ? theme.active : "#a6ddd3"
                selectedTextColor: theme ? theme.activeText : "#272727"
                font.pixelSize: 13
                font.family: theme ? theme.fontFamily : "monospace"
                verticalAlignment: TextInput.AlignVCenter
                onAccepted: root._submitPassword()

                Rectangle {
                    anchors.fill: parent
                    z: -1
                    radius: 5
                    color: theme ? theme.empty : "#336279"
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: 64; implicitHeight: 24; radius: 5
                    color: theme ? theme.empty : "#336279"
                    Text {
                        anchors.centerIn: parent
                        text: "İptal"
                        color: theme ? theme.text : "#c2c6c5"
                        font.pixelSize: 10
                        font.family: theme ? theme.fontFamily : "monospace"
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._cancelPassword()
                    }
                }

                Rectangle {
                    implicitWidth: 72; implicitHeight: 24; radius: 5
                    color: theme ? theme.active : "#a6ddd3"
                    Text {
                        anchors.centerIn: parent
                        text: "Bağlan"
                        color: theme ? theme.activeText : "#272727"
                        font.pixelSize: 10
                        font.bold: true
                        font.family: theme ? theme.fontFamily : "monospace"
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._submitPassword()
                    }
                }
            }
        }
    }
    // Wi-Fi QR paylaşım paneli
    Rectangle {
        id: qrPanel
        visible: root._qrOpen
        z: 25
        width: parent.width - 28
        height: 266
        anchors.centerIn: parent
        radius: 10
        color: theme ? theme.bgPopup : "#143545"
        border.color: theme ? theme.border : "#66376075"
        border.width: 1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 7

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "Wi-Fi QR"
                    color: theme ? theme.textBright : "#f7f7f7"
                    font.pixelSize: 12
                    font.bold: true
                    font.family: theme ? theme.fontFamily : "monospace"
                }
                Text {
                    text: "×"
                    color: theme ? theme.textMuted : "#7fbcb1"
                    font.pixelSize: 16
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._closeQr()
                    }
                }
            }

            Image {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 168
                Layout.preferredHeight: 168
                source: "file:///tmp/qs_wifi_qr.png?" + root._qrNonce
                sourceSize.width: 336
                sourceSize.height: 336
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                onStatusChanged: {
                    if (status === Image.Error) root._qrError = "QR oluşturulamadı"
                    else if (status === Image.Ready) root._qrError = ""
                }
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: NetworkService.connectedSsid
                color: theme ? theme.text : "#c2c6c5"
                font.pixelSize: 10
                font.family: theme ? theme.fontFamily : "monospace"
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                visible: root._qrError !== ""
                text: root._qrError
                color: theme ? theme.warn : "#d09caa"
                font.pixelSize: 9
                font.family: theme ? theme.fontFamily : "monospace"
            }
        }
    }

}
