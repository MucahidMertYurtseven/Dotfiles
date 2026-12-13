// ============================================================
// BAR SİSTEM KONTROLLERİ — Pil, parlaklık, ses düğmeleri
// Her biri tıklanınca ilgili popup'ı açar
// Parlaklık/ses üzerinde scroll ile ayar yapılabilir
// ============================================================
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null

    signal batteryClicked()
    signal brightnessClicked()
    signal volumeClicked()

        // -- Pil durumu --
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
    width: innerRow.width + 16

    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgBar : "#0A0A0C"
        radius: 14
        border.color: theme ? theme.border : "#26262B"
        border.width: 1
        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

        Row {
            id: innerRow
            anchors.centerIn: parent
            spacing: 0

            // Pil yüzdesi
            Item {
                width: 62; height: 32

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
                        iconSize: 17
                        theme: theme
                        iconColor: PowerService.chargeLimitReached
                            ? (theme ? theme.green : "#E4E4E8")
                            : (root._batPct <= 10 ? (theme ? theme.warn : "#E4E4E8") : (theme ? theme.accentBright : "#E4E4E8"))
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "%" + root._batPct
                        color: PowerService.chargeLimitReached
                            ? (theme ? theme.green : "#E4E4E8")
                            : (theme ? theme.text : "#c2c5c6")
                        font.pixelSize: 14
                        font.family: theme ? theme.fontFamily : "Inter"
                        font.bold: true
                    }
                }

                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.batteryClicked()
                }
            }

            // Ayraç
            Item { width: 8; height: 32
                Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: theme ? theme.border : "#26262B"; opacity: 0.5 }
            }

            // Parlaklık
            Item {
                width: 26; height: 32
                NerdIcon {
                    anchors.centerIn: parent
                    glyph: {
                        var pct = Math.round((BrightnessService.value ?? 1) * 100)
                        return pct > 60 ? Icons.sun : Icons.brightness6
                    }
                    iconSize: 16
                    theme: theme
                    iconColor: theme ? theme.accentBright : "#E4E4E8"
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.brightnessClicked()
                    onWheel: (wheel) => {
                        var step = 0.05
                        var v = Math.max(0.01, Math.min(1, BrightnessService.value + (wheel.angleDelta.y > 0 ? step : -step)))
                        BrightnessService.setValue(v)
                        AppState.showOsd("brightness", v)
                    }
                }
            }

            // Ayraç
            Item { width: 8; height: 32
                Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: theme ? theme.border : "#26262B"; opacity: 0.5 }
            }

            // Ses
            Item {
                width: 26; height: 32
                NerdIcon {
                    anchors.centerIn: parent
                    glyph: AudioService.muted
                        ? Icons.volumeOff
                        : (AudioService.volume === 0 ? Icons.volumeOff
                            : (AudioService.volume >= 0.50 ? Icons.volumeHigh
                                : AudioService.volume >= 0.20 ? Icons.volumeMedium : Icons.volumeLow))
                    iconSize: 17
                    theme: theme
                    iconColor: AudioService.muted ? (theme ? theme.warn : "#E4E4E8") : (theme ? theme.accentBright : "#E4E4E8")
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.volumeClicked()
                    onWheel: (wheel) => {
                        var step = 0.05
                        var v = Math.max(0, Math.min(1, AudioService.volume + (wheel.angleDelta.y > 0 ? step : -step)))
                        AudioService.setVolume(v)
                        AppState.showOsd("volume", v)
                    }
                }
            }
        }
    }
}
