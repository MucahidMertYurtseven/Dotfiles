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
        property string glyph: ""
        property int iconSize: 15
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

        NerdIcon {
            anchors.centerIn: parent
            glyph: btn.glyph
            iconSize: btn.iconSize
            iconColor: btn.iconColor
            theme: root.theme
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
            glyph: AppState.notifGlyph
            iconSize: 15
            iconColor: AppState.dndEnabled
                ? (root.theme ? root.theme.textMuted : "#8E8E96")
                : (root.theme ? root.theme.accentBright : "#E4E4E8")
            dot: !AppState.dndEnabled && AppState.hasNotifs
            onClicked: root.notifyClicked()
        }

        CapsuleButton {
            glyph: NetworkService.wifiEnabled
                ? (NetworkService.connectedWifi
                    ? NetworkService.wifiSignalGlyph(NetworkService.connectedSignal, true)
                    : Icons.wifiOff)
                : Icons.wifiOff
            iconSize: 15
            iconColor: !NetworkService.wifiEnabled
                ? (root.theme ? root.theme.textMuted : "#8E8E96")
                : NetworkService.connectedWifi
                    ? (root.theme ? root.theme.accentBright : "#E4E4E8")
                    : (root.theme ? root.theme.text : "#D4D4DA")
            dot: NetworkService.wifiEnabled && !!NetworkService.connectedWifi
            onClicked: root.wifiClicked()
        }

        CapsuleButton {
            glyph: !NetworkService.btEnabled
                ? Icons.bluetoothOff
                : (NetworkService.btConnectedCount > 0
                    ? Icons.bluetoothConnect : Icons.bluetooth)
            iconSize: 15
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
                NerdIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: {
                        if (PowerService.chargeLimitReached) return Icons.batteryAlert
                        if (root._charging) return Icons.batteryCharging
                        if (root._batPct > 90) return Icons.battery
                        if (root._batPct > 70) return Icons.battery90
                        if (root._batPct > 50) return Icons.battery70
                        if (root._batPct > 30) return Icons.battery50
                        if (root._batPct > 10) return Icons.battery30
                        return Icons.battery10
                    }
                    iconSize: 16
                    theme: root.theme
                    iconColor: PowerService.chargeLimitReached || root._charging
                        ? (root.theme ? root.theme.accentBright : "#E4E4E8")
                        : root._batPct <= 10
                            ? (root.theme ? root.theme.warn : "#E4E4E8")
                            : (root.theme ? root.theme.accentBright : "#E4E4E8")
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "%" + root._batPct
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
            glyph: {
                var pct = Math.round((BrightnessService.value ?? 1) * 100)
                return pct > 60 ? Icons.sun : Icons.brightness6
            }
            iconSize: 15
            iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
            onClicked: root.brightnessClicked()
            onWheeled: (delta) => {
                var v = Math.max(0.01, Math.min(1, BrightnessService.value + (delta > 0 ? 0.05 : -0.05)))
                BrightnessService.setValue(v)
                AppState.showOsd("brightness", v)
            }
        }

        CapsuleButton {
            glyph: AudioService.muted
                ? Icons.volumeOff
                : (AudioService.volume === 0
                    ? Icons.volumeOff
                    : (AudioService.volume >= 0.50
                        ? Icons.volumeHigh
                        : AudioService.volume >= 0.20
                            ? Icons.volumeMedium : Icons.volumeLow))
            iconSize: 16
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
            glyph: Icons.viewGrid
            iconSize: 15
            iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
            onClicked: root.controlCenterClicked()
        }

        Rectangle {
            width: 1; height: 16; radius: 1
            anchors.verticalCenter: parent.verticalCenter
            color: root.theme ? root.theme.border : "#26262B"
        }

        CapsuleButton {
            glyph: Icons.power
            iconSize: 15
            iconColor: root.theme ? root.theme.accentBright : "#E4E4E8"
            onClicked: root.powerClicked()
        }
    }
}
