// ============================================================
// SAĞ BAR KÜMESİ — bildirim, ağ, pil, ses ve güç tek kapsülde
// Tıklanınca Kontrol Merkezi popup'ı açılır.
// ============================================================
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null

    signal clicked()

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"

    property int batPct: -1
    property bool charging: false

    function _updateBat() {
        var dev = UPower.displayDevice
        if (dev?.ready) {
            charging = (dev.state === 1 || dev.state === 4)
            batPct = Math.round((dev.percentage || 0) * 100)
        }
    }
    Component.onCompleted: _updateBat()
    Connections {
        target: UPower
        function onOnBatteryChanged() { root._updateBat() }
    }
    Connections {
        target: UPower.displayDevice
        function onPercentageChanged() { root._updateBat() }
        function onStateChanged() { root._updateBat() }
        function onReadyChanged() { root._updateBat() }
    }
    Timer {
        interval: 10000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: root._updateBat()
    }

    height: 32
    implicitWidth: row.implicitWidth + 20

    Rectangle {
        id: pill
        anchors.fill: parent
        radius: 14
        color: mouse.containsMouse
            ? (root.theme ? Qt.rgba(1, 1, 1, 0.09) : "#141414")
            : (root.theme ? root.theme.bgBar : "#000000")
        border.color: mouse.containsMouse
            ? (root.theme ? Qt.rgba(1, 1, 1, 0.20) : "#3a3a3a")
            : (root.theme ? root.theme.border : "#2a2a2a")
        border.width: 1
        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on border.color { ColorAnimation { duration: 150 } }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8

            // ---- bildirim ----
            Item {
                width: 18; height: 18
                anchors.verticalCenter: parent.verticalCenter

                ColorizedIcon {
                    anchors.centerIn: parent
                    source: AppState.dndEnabled ? root._icon + "notifications-disabled-symbolic.svg"
                        : AppState.hasNotifs ? root._icon + "notifications-unread-symbolic.svg"
                        : root._icon + "notifications-symbolic.svg"
                    iconSize: 17
                    iconColor: AppState.dndEnabled ? (root.theme ? root.theme.warn : "#ff9aa2")
                        : (root.theme ? root.theme.text : "#e6e6e6")
                }

                Rectangle {
                    width: 5; height: 5; radius: 2.5
                    anchors.top: parent.top
                    anchors.right: parent.right
                    color: root.theme ? root.theme.warn : "#ff9aa2"
                    visible: AppState.hasNotifs && !AppState.dndEnabled
                }
            }

            Rectangle {
                width: 1; height: 14; radius: 0.5
                color: root.theme ? root.theme.border : "#2a2a2a"
                anchors.verticalCenter: parent.verticalCenter
            }

            // ---- wi-fi ----
            ColorizedIcon {
                anchors.verticalCenter: parent.verticalCenter
                source: NetworkService.wifiEnabled
                    ? NetworkService.wifiSignalIcon(NetworkService.connectedSignal, NetworkService.connectedWifi !== null)
                    : root._icon + "network-wireless-signal-none-symbolic.svg"
                iconSize: 17
                iconColor: NetworkService.wifiEnabled && NetworkService.connectedWifi !== null
                    ? (root.theme ? root.theme.text : "#e6e6e6")
                    : (root.theme ? root.theme.textMuted : "#9a9a9a")
            }

            // ---- bluetooth ----
            ColorizedIcon {
                anchors.verticalCenter: parent.verticalCenter
                source: NetworkService.btConnectedCount > 0
                    ? root._icon + "network-bluetooth-connected-symbolic.svg"
                    : (NetworkService.btEnabled ? root._icon + "network-bluetooth-activated-symbolic.svg"
                        : root._icon + "network-bluetooth-inactive-symbolic.svg")
                iconSize: 17
                iconColor: NetworkService.btEnabled
                    ? (root.theme ? root.theme.text : "#e6e6e6")
                    : (root.theme ? root.theme.textMuted : "#9a9a9a")
            }

            Rectangle {
                width: 1; height: 14; radius: 0.5
                color: root.theme ? root.theme.border : "#2a2a2a"
                anchors.verticalCenter: parent.verticalCenter
            }

            // ---- pil ----
            Row {
                spacing: 4
                anchors.verticalCenter: parent.verticalCenter

                ColorizedIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: {
                        if (root.charging) return root._icon + "battery-android-frame-charging.svg"
                        if (root.batPct > 90) return root._icon + "battery-android-frame-full.svg"
                        if (root.batPct > 70) return root._icon + "battery-android-frame-6.svg"
                        if (root.batPct > 50) return root._icon + "battery-android-frame-5.svg"
                        if (root.batPct > 30) return root._icon + "battery-android-frame-4.svg"
                        if (root.batPct > 10) return root._icon + "battery-android-frame-3.svg"
                        return root._icon + "battery-android-frame-2.svg"
                    }
                    iconSize: 18
                    iconColor: (root.batPct < 0) ? (root.theme ? root.theme.textMuted : "#9a9a9a")
                        : (root.batPct <= 10 ? (root.theme ? root.theme.warn : "#ff9aa2")
                            : (root.theme ? root.theme.text : "#e6e6e6"))
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.batPct >= 0 ? root.batPct + "%" : "--%"
                    color: (root.batPct < 0) ? (root.theme ? root.theme.textMuted : "#9a9a9a")
                        : (root.batPct <= 10 ? (root.theme ? root.theme.warn : "#ff9aa2")
                            : (root.theme ? root.theme.text : "#e6e6e6"))
                    font.pixelSize: 12
                    font.bold: true
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                }
            }

            // ---- ses ----
            ColorizedIcon {
                anchors.verticalCenter: parent.verticalCenter
                source: AudioService.muted ? root._icon + "audio-volume-muted-symbolic.svg"
                    : (AudioService.volume <= 0 ? root._icon + "audio-volume-off-symbolic.svg"
                        : (AudioService.volume >= 0.5 ? root._icon + "audio-volume-high-symbolic.svg"
                            : root._icon + "audio-volume-medium-symbolic.svg"))
                iconSize: 17
                iconColor: AudioService.muted ? (root.theme ? root.theme.warn : "#ff9aa2")
                    : (root.theme ? root.theme.text : "#e6e6e6")
            }

            Rectangle {
                width: 1; height: 14; radius: 0.5
                color: root.theme ? root.theme.border : "#2a2a2a"
                anchors.verticalCenter: parent.verticalCenter
            }

            // ---- güç ----
            ColorizedIcon {
                anchors.verticalCenter: parent.verticalCenter
                source: root._icon + "system-shutdown-symbolic.svg"
                iconSize: 14
                iconColor: root.theme ? root.theme.text : "#e6e6e6"
            }
        }

    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
