// ============================================================
// BAR SAĞ KAPSÜL — bildirim, Wi-Fi, Bluetooth, pil, parlaklık,
// ses ve güç tek uyumlu kapsülde. Tıklamalar Kontrol Merkezi'ni açar.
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

    Rectangle {
        id: capsule
        anchors.fill: parent
        color: theme ? theme.bgBar : "#7f102935"
        radius: 14
        border.color: theme ? theme.border : "#66376075"
        border.width: 1
        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

        Row {
            id: capsuleRow
            anchors.centerIn: parent
            spacing: 1

            // Bildirim
            Item {
                width: 28; height: 32
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: AppState.dndEnabled ? root._icon + "notifications-disabled-symbolic.svg"
                        : AppState.hasNotifs ? root._icon + "notifications-unread-symbolic.svg"
                        : root._icon + "notifications-symbolic.svg"
                    iconSize: 17
                    iconColor: AppState.dndEnabled
                        ? (theme ? theme.warn : "#d09caa")
                        : (theme ? theme.accentBright : "#a6cadd")
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.notifyClicked()
                }
            }

            // Wi-Fi
            Item {
                width: 25; height: 32
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: NetworkService.wifiEnabled
                        ? (NetworkService.connectedWifi
                            ? NetworkService.wifiSignalIcon(NetworkService.connectedSignal, true)
                            : root._icon + "network-wireless-signal-none-symbolic.svg")
                        : root._icon + "network-wireless-signal-none-symbolic.svg"
                    iconSize: 16
                    iconColor: NetworkService.wifiEnabled
                        ? (NetworkService.connectedWifi ? (theme ? theme.green : "#78c293") : (theme ? theme.text : "#c2c5c6"))
                        : (theme ? theme.textMuted : "#7fa8bc")
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.wifiClicked()
                }
            }

            // Bluetooth
            Item {
                width: 27; height: 32
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: NetworkService.btEnabled
                        ? (NetworkService.btConnectedCount > 0
                            ? root._icon + "network-bluetooth-connected-symbolic.svg"
                            : root._icon + "network-bluetooth-activated-symbolic.svg")
                        : root._icon + "network-bluetooth-inactive-symbolic.svg"
                    iconSize: 17
                    iconColor: NetworkService.btEnabled
                        ? (NetworkService.btConnectedCount > 0 ? (theme ? theme.green : "#78c293") : (theme ? theme.accentBright : "#a6ddd3"))
                        : (theme ? theme.textMuted : "#7fa8bc")
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.bluetoothClicked()
                }
            }

            // Pil
            Item {
                width: 58; height: 32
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
                        iconColor: PowerService.chargeLimitReached
                            ? (theme ? theme.green : "#7ee2a8")
                            : (root._batPct <= 10 ? (theme ? theme.warn : "#d09caa") : (theme ? theme.accentBright : "#a6cadd"))
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root._batPct + "%"
                        color: theme ? theme.text : "#c2c5c6"
                        font.pixelSize: 11
                        font.family: theme ? theme.fontFamily : "Inter"
                        font.bold: true
                    }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.batteryClicked()
                }
            }

            // Parlaklık
            Item {
                width: 25; height: 32
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: {
                        var pct = Math.round((BrightnessService.value ?? 1) * 100)
                        return root._icon + (pct > 60 ? "brightness-high-symbolic.svg"
                            : pct > 20 ? "brightness-medium-symbolic.svg"
                            : pct > 0 ? "brightness-low-symbolic.svg"
                            : "brightness-empty-symbolic.svg")
                    }
                    iconSize: 17
                    iconColor: theme ? theme.accentBright : "#a6cadd"
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.brightnessClicked()
                    onWheel: (wheel) => {
                        var v = Math.max(0.01, Math.min(1, BrightnessService.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)))
                        BrightnessService.setValue(v)
                        AppState.showOsd("brightness", v)
                    }
                }
            }

            // Ses
            Item {
                width: 26; height: 32
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: AudioService.muted ? root._icon + "audio-volume-muted-symbolic.svg"
                        : (AudioService.volume === 0 ? root._icon + "audio-volume-off-symbolic.svg"
                            : (AudioService.volume >= 0.50 ? root._icon + "audio-volume-high-symbolic.svg"
                                : root._icon + "audio-volume-medium-symbolic.svg"))
                    iconSize: 18
                    iconColor: AudioService.muted ? (theme ? theme.warn : "#d09caa") : (theme ? theme.accentBright : "#a6cadd")
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.volumeClicked()
                    onWheel: (wheel) => {
                        var v = Math.max(0, Math.min(1, AudioService.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)))
                        AudioService.setVolume(v)
                        AppState.showOsd("volume", v)
                    }
                }
            }

            // Güç
            Item {
                width: 25; height: 32
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: root._icon + "system-shutdown-symbolic.svg"
                    iconSize: 14
                    iconColor: theme ? theme.accentBright : "#a6cadd"
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.powerClicked()
                }
            }
        }
    }
}
