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
    readonly property string _icon: Quickshell.shellDir + "/assets/icons/"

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
                width: 62
                height: 32

                Row {
                    anchors.centerIn: parent
                    spacing: 3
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
                        color: theme ? theme.text : "#E4E4E8"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.family: theme ? theme.fontFamily : "Inter"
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
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: root._icon + BrightnessService.brightnessIconName(BrightnessService.value)
                    iconSize: 18
                    iconColor: "#E4E4E8"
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
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: root._icon + AudioService.volumeIconName(AudioService.volume, AudioService.muted)
                    iconSize: 20
                    iconColor: "#E4E4E8"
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
