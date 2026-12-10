// ============================================================
// BLUETOOTH POPUP'I — native BlueZ (Quickshell.Bluetooth)
// Tarama, eşleştirme, bağlanma/koparma, unutma ve batarya.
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

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"

    anchors.fill: parent

    function _startScan() {
        if (!NetworkService.btEnabled) return
        NetworkService.setBtScanning(true)
    }

    onVisibleChanged: {
        if (visible) {
            _startScan()
        } else {
            NetworkService.setBtScanning(false)
        }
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
                source: NetworkService.btEnabled
                    ? (NetworkService.btConnectedCount > 0
                        ? root._icon + "network-bluetooth-connected-symbolic.svg"
                        : root._icon + "network-bluetooth-activated-symbolic.svg")
                    : root._icon + "network-bluetooth-inactive-symbolic.svg"
                iconSize: 17
                iconColor: NetworkService.btEnabled
                    ? (NetworkService.btConnectedCount > 0 ? (theme ? theme.green : "#78c293") : (theme ? theme.active : "#a6ddd3"))
                    : (theme ? theme.textMuted : "#7fbcb1")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: {
                        if (!NetworkService.btAvailable) return "Bluetooth adaptörü yok"
                        return NetworkService.btEnabled ? "Bluetooth Açık" : "Bluetooth Kapalı"
                    }
                    color: NetworkService.btEnabled
                        ? (theme ? theme.textBright : "#f7f7f7")
                        : (theme ? theme.textMuted : "#7fbcb1")
                    font.pixelSize: 13
                    font.bold: true
                    font.family: theme ? theme.fontFamily : "Inter"
                    Layout.fillWidth: true
                }

                Text {
                    visible: NetworkService.btEnabled && NetworkService.btConnectedCount > 0
                    text: {
                        var d = NetworkService.btConnectedDevice
                        return d ? (NetworkService.btDisplayName(d) + " bağlı") : ""
                    }
                    color: theme ? theme.textMuted : "#7fbcb1"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "Inter"
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            // Bluetooth toggle
            Rectangle {
                width: 44; height: 24; radius: 12
                color: NetworkService.btEnabled
                    ? (theme ? theme.active : "#a6ddd3")
                    : (theme ? theme.empty : "#33796d")
                Rectangle {
                    x: NetworkService.btEnabled ? parent.width - width - 2 : 2; y: 2
                    width: 20; height: 20; radius: 10
                    color: NetworkService.btEnabled ? "#ffffff" : (theme ? theme.text : "#c2c6c5")
                    Behavior on x { NumberAnimation { duration: 150 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        NetworkService.toggleBt()
                        if (!NetworkService.btEnabled) NetworkService.setBtScanning(false)
                    }
                }
            }
        }

        // Ayraç
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: theme ? theme.border : "#6637756a"
            opacity: 0.6
        }

        // Alt başlık + tarama
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: NetworkService.btEnabled ? "Cihazlar" : "Bluetooth kapalı"
                color: theme ? theme.textMuted : "#7fbcb1"
                font.pixelSize: 10
                font.family: theme ? theme.fontFamily : "Inter"
                Layout.fillWidth: true
            }

            Rectangle {
                visible: NetworkService.btEnabled
                implicitWidth: btScanText.implicitWidth + 12
                implicitHeight: 20
                radius: 5
                color: NetworkService.btDiscovering ? (theme ? theme.active : "#a6ddd3") : (theme ? theme.hover : "#53b6a4")
                Text {
                    id: btScanText
                    anchors.centerIn: parent
                    text: NetworkService.btDiscovering ? "Durdur" : "Tara"
                    color: NetworkService.btDiscovering
                        ? (theme ? theme.activeText : "#272727")
                        : (theme ? theme.textBright : "#f7f7f7")
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "Inter"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (NetworkService.btDiscovering) {
                            NetworkService.setBtScanning(false)
                        } else {
                            root._startScan()
                        }
                    }
                }
            }
        }

        // Cihaz listesi
        ScrollView {
            id: btScroll
            Layout.fillHeight: true
            Layout.fillWidth: true
            clip: true
            contentWidth: availableWidth
            ScrollBar.vertical.policy: ScrollBar.AsNeeded
            ScrollBar.vertical.interactive: true

            Column {
                width: btScroll.availableWidth
                spacing: 4

                Repeater {
                    model: NetworkService.btEnabled ? NetworkService.btDevicesSorted : []

                    Column {
                        id: btDelegate
                        width: parent.width
                        spacing: 3
                        property var dev: modelData
                        property int _battery: NetworkService.btBatteryPct(modelData)

                        Rectangle {
                            id: btRow
                            width: parent.width
                            implicitHeight: 44
                            radius: 6
                            color: (btDelegate.dev && btDelegate.dev.connected) || btHover.containsMouse
                                ? (theme ? theme.hover : "#53b6a4")
                                : "transparent"

                            MouseArea {
                                id: btHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkService.connectBt(btDelegate.dev)
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8; anchors.rightMargin: 16
                                spacing: 8

                                ColorizedIcon {
                                    source: NetworkService.btIconSource(btDelegate.dev)
                                    iconSize: 16
                                    iconColor: btDelegate.dev.connected
                                        ? (theme ? theme.green : "#78c293")
                                        : (btDelegate.dev.paired ? (theme ? theme.text : "#c2c6c5") : (theme ? theme.textMuted : "#7fbcb1"))
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        text: NetworkService.btDisplayName(btDelegate.dev)
                                        color: btDelegate.dev.connected
                                            ? (theme ? theme.textBright : "#f7f7f7")
                                            : (theme ? theme.text : "#c2c6c5")
                                        font.pixelSize: 12
                                        font.family: theme ? theme.fontFamily : "Inter"
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }

                                    RowLayout {
                                        spacing: 6
                                        Text {
                                            text: {
                                                if (btDelegate.dev.pairing
                                                    || (NetworkService.btPairState === "pairing"
                                                        && NetworkService._pairingDevice === btDelegate.dev))
                                                    return "Eşleşiyor…"
                                                if (btDelegate.dev.connected) return "Bağlı"
                                                if (btDelegate.dev.paired) return "Eşleşmiş"
                                                return "Eşleştir"
                                            }
                                            color: (!btDelegate.dev.paired && !btDelegate.dev.connected)
                                                ? (theme ? theme.active : "#a6ddd3")
                                                : (theme ? theme.textMuted : "#7fbcb1")
                                            font.pixelSize: 9
                                            font.family: theme ? theme.fontFamily : "Inter"
                                        }
                                        Text {
                                            visible: btDelegate._battery >= 0
                                            text: "· %" + btDelegate._battery
                                            color: btDelegate._battery <= 20 ? (theme ? theme.warn : "#d09caa") : (theme ? theme.textMuted : "#7fbcb1")
                                            font.pixelSize: 9
                                            font.family: theme ? theme.fontFamily : "Inter"
                                        }
                                        Text {
                                            visible: btDelegate.dev.paired && !btDelegate.dev.connected
                                            text: "· Unut"
                                            color: theme ? theme.textMuted : "#7fbcb1"
                                            font.pixelSize: 9
                                            font.family: theme ? theme.fontFamily : "Inter"
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: NetworkService.forgetBt(btDelegate.dev)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: btDelegate.dev.connected
                                    text: "●"
                                    color: theme ? theme.green : "#78c293"
                                    font.pixelSize: 10
                                }
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    visible: NetworkService.btEnabled && NetworkService.btDevicesSorted.length === 0
                    text: NetworkService.btDiscovering ? "Cihazlar taranıyor…" : "Cihaz bulunamadı — Tara'ya bas"
                    color: theme ? theme.textMuted : "#7fbcb1"
                    font.pixelSize: 11
                    font.family: theme ? theme.fontFamily : "Inter"
                    topPadding: 8
                }
            }
        }

        // Eşleştirme hatası geri bildirimi
        Text {
            Layout.fillWidth: true
            visible: NetworkService.btPairState === "failed" && NetworkService.btPairError.length > 0
            text: NetworkService.btPairError
            color: theme ? theme.warn : "#d09caa"
            font.pixelSize: 10
            font.family: theme ? theme.fontFamily : "Inter"
            wrapMode: Text.WordWrap
            topPadding: 2
        }
    }
}
