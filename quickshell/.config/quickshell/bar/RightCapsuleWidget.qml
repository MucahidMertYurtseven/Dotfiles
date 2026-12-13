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
        default property alias content: iconSlot.data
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

        Item {
            id: iconSlot
            anchors.centerIn: parent
            width: 20
            height: 20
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
            BellIcon {
                anchors.centerIn: parent
                iconSize: 16
                dnd: AppState.dndEnabled
                iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
                dndColor: root.theme ? root.theme.textMuted : "#9A9AA2"
            }
            onClicked: root.notifyClicked()
        }

        CapsuleButton {
            WifiSignalIcon {
                anchors.centerIn: parent
                iconSize: 16
                strength: NetworkService.connectedSignal
                connected: !!NetworkService.connectedWifi
                enabled: NetworkService.wifiEnabled
                activeColor: root.theme ? root.theme.accentBright : "#E4E4E8"
                passiveColor: "#3A3A42"
                inactiveColor: "#52525B"
            }
            onClicked: root.wifiClicked()
        }

        CapsuleButton {
            SfIcon {
                anchors.centerIn: parent
                iconSize: 16
                name: NetworkService.btEnabled ? "bluetooth.svg" : "bluetooth-slash.svg"
                iconColor: !NetworkService.btEnabled ? "#52525B"
                    : NetworkService.btConnectedCount > 0
                        ? (root.theme ? root.theme.accentBright : "#E4E4E8")
                        : "#9A9AA2"
            }
            onClicked: root.bluetoothClicked()
        }

        Item {
            width: batteryIcon.width + 10
            height: 32

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 7
                color: batHover.containsMouse ? (root.theme ? root.theme.hover : "#1A1A1F") : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            BatteryCapsuleIcon {
                id: batteryIcon
                anchors.centerIn: parent
                percent: root._batPct
                charging: root._charging
                showLabel: true
                labelColor: root.theme ? root.theme.text : "#E4E4E8"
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
            BrightnessSunIcon {
                anchors.centerIn: parent
                iconSize: 16
                value: BrightnessService.value
                iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
            }
            onClicked: root.brightnessClicked()
            onWheeled: (delta) => {
                var v = Math.max(0.01, Math.min(1, BrightnessService.value + (delta > 0 ? 0.05 : -0.05)))
                BrightnessService.setValue(v)
                AppState.showOsd("brightness", v)
            }
        }

        CapsuleButton {
            VolumeWaveIcon {
                anchors.centerIn: parent
                iconSize: 16
                value: AudioService.volume
                muted: AudioService.muted
                iconColor: AudioService.muted
                    ? (root.theme ? root.theme.warn : "#E4E4E8")
                    : (root.theme ? root.theme.accentBright : "#E4E4E8")
                passiveColor: "#3A3A42"
            }
            onClicked: root.volumeClicked()
            onWheeled: (delta) => {
                var v = Math.max(0, Math.min(1, AudioService.volume + (delta > 0 ? 0.05 : -0.05)))
                AudioService.setVolume(v)
                AppState.showOsd("volume", v)
            }
        }

        CapsuleButton {
            SfIcon {
                anchors.centerIn: parent
                iconSize: 16
                name: "control-center.svg"
                iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
            }
            onClicked: root.controlCenterClicked()
        }

        Rectangle {
            width: 1; height: 16; radius: 1
            anchors.verticalCenter: parent.verticalCenter
            color: root.theme ? root.theme.border : "#26262B"
        }

        CapsuleButton {
            SfIcon {
                anchors.centerIn: parent
                iconSize: 16
                name: "power.svg"
                iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
            }
            onClicked: root.powerClicked()
        }
    }
}
