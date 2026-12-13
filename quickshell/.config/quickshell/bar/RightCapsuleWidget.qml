// ============================================================
// BAR SAĞ KAPSÜL — bildirim, Wi-Fi, Bluetooth, pil, parlaklık,
// ses ve güç. Tıklamalar Kontrol Merkezi'nde ilgili bölümü açar.
// ============================================================
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null

    signal notifyClicked()
    signal wifiClicked()
    signal bluetoothClicked()
    signal batteryClicked()
    signal brightnessClicked()
    signal volumeClicked()
    signal controlCenterClicked()
    signal powerClicked()

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"

    property int _batPct: 80
    property bool _charging: false

    function _updateBat() {
        var dev = UPower.displayDevice
        if (dev?.ready) {
            _charging = (dev.state === 1 || dev.state === 4)
            _batPct = Math.round((dev.percentage || 0) * 100)
        }
    }
    Component.onCompleted: _updateBat()
    Connections {
        target: UPower
        function onOnBatteryChanged() { root._updateBat() }
    }
    Timer {
        interval: 10000; running: true; repeat: true
        onTriggered: root._updateBat()
    }

    height: 32
    width: capsuleRow.width + 16

    component CapsuleButton: Item {
        id: btn
        property string iconFile: ""
        property int iconSize: 17
        property color iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
        property bool dot: false
        signal clicked()
        signal wheeled(real delta)

        width: 28
        height: 32

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: 7
            color: btnHover.containsMouse ? (root.theme ? root.theme.hover : "#1A1A1F") : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }

        ColorizedIcon {
            anchors.centerIn: parent
            source: btn.iconFile.indexOf("/") >= 0 ? btn.iconFile : root._icon + btn.iconFile
            iconSize: btn.iconSize
            iconColor: btn.iconColor
        }

        Rectangle {
            visible: btn.dot
            width: 4; height: 4; radius: 2
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3
            color: root.theme ? root.theme.accentBright : "#E4E4E8"
        }

        MouseArea {
            id: btnHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
            onWheel: (wheel) => btn.wheeled(wheel.angleDelta.y)
        }
    }

    Rectangle {
        id: capsule
        anchors.fill: parent
        color: theme ? theme.bgBar : "#0A0A0C"
        radius: 14
        border.color: theme ? theme.border : "#26262B"
        border.width: 1
    }

    Row {
        id: capsuleRow
        anchors.centerIn: parent
        spacing: 1

        CapsuleButton {
            iconFile: AppState.dndEnabled
                ? "notifications-disabled-symbolic.svg"
                : AppState.hasNotifs
                    ? "notifications-unread-symbolic.svg"
                    : "notifications-symbolic.svg"
            iconSize: 17
            iconColor: AppState.dndEnabled
                ? (root.theme ? root.theme.textMuted : "#8E8E96")
                : (root.theme ? root.theme.accentBright : "#E4E4E8")
            dot: !AppState.dndEnabled && AppState.hasNotifs
            onClicked: root.notifyClicked()
        }

        CapsuleButton {
            iconFile: NetworkService.wifiEnabled
                ? (NetworkService.connectedWifi
                    ? NetworkService.wifiSignalIcon(NetworkService.connectedSignal, true)
                    : "network-wireless-signal-none-symbolic.svg")
                : "network-wireless-signal-none-symbolic.svg"
            iconSize: 17
            iconColor: !NetworkService.wifiEnabled
                ? (root.theme ? root.theme.textMuted : "#8E8E96")
                : NetworkService.connectedWifi
                    ? (root.theme ? root.theme.accentBright : "#E4E4E8")
                    : (root.theme ? root.theme.text : "#D4D4DA")
            dot: NetworkService.wifiEnabled && !!NetworkService.connectedWifi
            onClicked: root.wifiClicked()
        }

        CapsuleButton {
            iconFile: NetworkService.btEnabled
                ? (NetworkService.btConnectedCount > 0
                    ? "network-bluetooth-connected-symbolic.svg"
                    : "network-bluetooth-activated-symbolic.svg")
                : "network-bluetooth-inactive-symbolic.svg"
            iconSize: 17
            iconColor: !NetworkService.btEnabled
                ? (root.theme ? root.theme.textMuted : "#8E8E96")
                : NetworkService.btConnectedCount > 0
                    ? (root.theme ? root.theme.accentBright : "#E4E4E8")
                    : (root.theme ? root.theme.text : "#D4D4DA")
            dot: NetworkService.btEnabled && NetworkService.btConnectedCount > 0
            onClicked: root.bluetoothClicked()
        }

        // Pil (ikon + yüzde)
        Item {
            width: 58; height: 32

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 7
                color: batHover.containsMouse ? (root.theme ? root.theme.hover : "#1A1A1F") : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            Row {
                anchors.centerIn: parent
                spacing: 3
                ColorizedIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: {
                        if (PowerService.chargeLimitReached) return root._icon + "battery-limit-symbolic.svg"
                        if (root._charging) return root._icon + "battery-android-frame-charging.svg"
                        if (root._batPct > 90) return root._icon + "battery-android-frame-full.svg"
                        if (root._batPct > 70) return root._icon + "battery-android-frame-6.svg"
                        if (root._batPct > 50) return root._icon + "battery-android-frame-5.svg"
                        if (root._batPct > 30) return root._icon + "battery-android-frame-4.svg"
                        if (root._batPct > 10) return root._icon + "battery-android-frame-3.svg"
                        return root._icon + "battery-android-frame-2.svg"
                    }
                    iconSize: 18
                    iconColor: PowerService.chargeLimitReached || root._charging
                        ? (root.theme ? root.theme.accentBright : "#E4E4E8")
                        : root._batPct <= 10
                            ? (root.theme ? root.theme.warn : "#E4E4E8")
                            : (root.theme ? root.theme.accentBright : "#E4E4E8")
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root._batPct + "%"
                    color: root.theme ? root.theme.text : "#D4D4DA"
                    font.pixelSize: 11
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.bold: true
                }
            }

            Rectangle {
                visible: root._charging
                width: 4; height: 4; radius: 2
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 3
                color: root.theme ? root.theme.accentBright : "#E4E4E8"
            }

            MouseArea {
                id: batHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.batteryClicked()
            }
        }

        CapsuleButton {
            iconFile: {
                var pct = Math.round((BrightnessService.value ?? 1) * 100)
                return pct > 60 ? "brightness-high-symbolic.svg"
                    : pct > 20 ? "brightness-medium-symbolic.svg"
                    : pct > 0 ? "brightness-low-symbolic.svg"
                    : "brightness-empty-symbolic.svg"
            }
            iconSize: 17
            iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
            onClicked: root.brightnessClicked()
            onWheeled: (delta) => {
                var v = Math.max(0.01, Math.min(1, BrightnessService.value + (delta > 0 ? 0.05 : -0.05)))
                BrightnessService.setValue(v)
                AppState.showOsd("brightness", v)
            }
        }

        CapsuleButton {
            iconFile: AudioService.muted
                ? "audio-volume-muted-symbolic.svg"
                : (AudioService.volume === 0
                    ? "audio-volume-off-symbolic.svg"
                    : (AudioService.volume >= 0.50
                        ? "audio-volume-high-symbolic.svg"
                        : "audio-volume-medium-symbolic.svg"))
            iconSize: 18
            iconColor: AudioService.muted
                ? (root.theme ? root.theme.warn : "#E4E4E8")
                : (root.theme ? root.theme.accentBright : "#E4E4E8")
            onClicked: root.volumeClicked()
            onWheeled: (delta) => {
                var v = Math.max(0, Math.min(1, AudioService.volume + (delta > 0 ? 0.05 : -0.05)))
                AudioService.setVolume(v)
                AppState.showOsd("volume", v)
            }
        }

        CapsuleButton {
            iconFile: "/usr/share/icons/Adwaita/symbolic/actions/view-grid-symbolic.svg"
            iconSize: 16
            iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
            onClicked: root.controlCenterClicked()
        }

        Rectangle {
            width: 1; height: 16; radius: 1
            anchors.verticalCenter: parent.verticalCenter
            color: root.theme ? root.theme.border : "#26262B"
        }

        CapsuleButton {
            iconFile: "system-shutdown-symbolic.svg"
            iconSize: 16
            iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
            onClicked: root.powerClicked()
        }
    }
}
