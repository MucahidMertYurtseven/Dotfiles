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
    readonly property string _icon: Quickshell.shellDir + "/assets/icons/"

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
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + (AppState.dndEnabled ? "notifications_off.svg" : "notifications.svg")
                iconSize: 16
                iconColor: AppState.dndEnabled ? "#9A9AA2" : "#E4E4E8"
            }
            onClicked: root.notifyClicked()
        }

        CapsuleButton {
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + NetworkService.wifiSignalName(
                    NetworkService.connectedSignal,
                    !!NetworkService.connectedWifi,
                    NetworkService.wifiEnabled)
                iconSize: 16
                iconColor: !NetworkService.wifiEnabled || !NetworkService.connectedWifi
                    ? "#52525B" : "#E4E4E8"
            }
            onClicked: root.wifiClicked()
        }

        CapsuleButton {
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + (!NetworkService.btEnabled
                    ? "bluetooth_disabled.svg"
                    : NetworkService.btConnectedCount > 0 ? "bluetooth_connected.svg" : "bluetooth.svg")
                iconSize: 16
                iconColor: !NetworkService.btEnabled ? "#52525B"
                    : NetworkService.btConnectedCount > 0 ? "#E4E4E8" : "#9A9AA2"
            }
            onClicked: root.bluetoothClicked()
        }

        Item {
            width: 64
            height: 32

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 7
                color: batHover.containsMouse ? (root.theme ? root.theme.hover : "#1A1A1F") : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            Row {
                anchors.centerIn: parent
                spacing: 4
                ColorizedIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: root._icon + PowerService.batteryIconName(root._batPct, root._charging)
                    iconSize: 20
                    iconColor: root._charging ? "#34C759"
                        : root._batPct <= 20 ? "#EF4444" : "#E4E4E8"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "%" + root._batPct
                    color: root.theme ? root.theme.text : "#E4E4E8"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                }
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
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + BrightnessService.brightnessIconName(BrightnessService.value)
                iconSize: 16
                iconColor: "#E4E4E8"
            }
            onClicked: root.brightnessClicked()
            onWheeled: (delta) => {
                var v = Math.max(0.01, Math.min(1, BrightnessService.value + (delta > 0 ? 0.05 : -0.05)))
                BrightnessService.setValue(v)
                AppState.showOsd("brightness", v)
            }
        }

        CapsuleButton {
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + AudioService.volumeIconName(AudioService.volume, AudioService.muted)
                iconSize: 16
                iconColor: "#E4E4E8"
            }
            onClicked: root.volumeClicked()
            onWheeled: (delta) => {
                var v = Math.max(0, Math.min(1, AudioService.volume + (delta > 0 ? 0.05 : -0.05)))
                AudioService.setVolume(v)
                AppState.showOsd("volume", v)
            }
        }

        CapsuleButton {
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + "tune.svg"
                iconSize: 16
                iconColor: "#E4E4E8"
            }
            onClicked: root.controlCenterClicked()
        }

        Rectangle {
            width: 1; height: 16; radius: 1
            anchors.verticalCenter: parent.verticalCenter
            color: root.theme ? root.theme.border : "#26262B"
        }

        CapsuleButton {
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + "power_settings_new.svg"
                iconSize: 16
                iconColor: "#E4E4E8"
            }
            onClicked: root.powerClicked()
        }
    }
}
