// ============================================================
// BAR SAĞ KAPSÜL — bildirim, Wi-Fi, Bluetooth, pil, parlaklık,
// ses ve güç. Tıklamalar Kontrol Merkezi'nde ilgili bölümü açar.
// ============================================================
import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Services.UPower
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property string screenName: ""
    property bool showNotifications: true

    readonly property string activeSection: (AppState.activePopup === "controlcenter"
        && AppState.popupScreen === screenName) ? AppState.controlCenterPage : ""

    signal notifyClicked()
    signal wifiClicked()
    signal bluetoothClicked()
    signal batteryClicked()
    signal brightnessClicked()
    signal volumeClicked()
    signal controlCenterClicked()
    signal powerClicked()

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"

    function _volumeIconName(volume, maxVolume, muted) {
        var v = Number(volume) || 0
        var m = Number(maxVolume) || 1
        var pct = Math.max(0, Math.min(1, v / Math.max(0.001, m)))
        if (muted || v <= 0) return "audio-volume-muted-symbolic.svg"
        if (pct <= 0.33) return "audio-volume-low-symbolic.svg"
        if (pct <= 0.66) return "audio-volume-medium-symbolic.svg"
        return "audio-volume-high-symbolic.svg"
    }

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
        interval: 30000; running: true; repeat: true
        onTriggered: root._updateBat()
    }

    height: 32
    width: capsuleRow.width + 28

    component CapsuleButton: Item {
        id: btn
        property string iconFile: ""
        property int iconSize: 17
        property color iconColor: "#E6E6E6"
        property bool badge: false
        property bool active: false
        signal clicked()
        signal wheeled(real delta)

        width: 28
        height: 32

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: Math.min(width, height) / 2
            color: btn.active
                ? "#1FFFFFFF"
                : (btnHover.containsMouse ? (root.theme ? root.theme.hover : "#1C1C1E") : "transparent")
            Behavior on color { ColorAnimation { duration: 120 } }
        }

        // İkonu tam piksele oturt; yarım piksel merkezleme bulanıklığını önler.
        Item {
            id: iconBox
            width: btn.iconSize
            height: btn.iconSize
            x: Math.round((btn.width - width) / 2)
            y: Math.round((btn.height - height) / 2)

            ColorizedIcon {
                anchors.fill: parent
                source: btn.iconFile.indexOf("/") >= 0 ? btn.iconFile : root._icon + btn.iconFile
                iconColor: btn.iconColor
            }

            // Okunmamış bildirim: zilin sağ üstünde 5x5 mercan-kırmızı nokta.
            Rectangle {
                visible: btn.badge
                width: 5
                height: 5
                radius: 2.5
                color: "#F87171"
                x: Math.round(parent.width - width + 1)
                y: -1
            }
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
        color: "#000000"
        radius: height / 2
        border.color: "#2a2a2e"
        border.width: 1
    }

    Row {
        id: capsuleRow
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        spacing: 1

        CapsuleButton {
            visible: root.showNotifications
            width: root.showNotifications ? 28 : 0
            iconFile: AppState.dndEnabled
                ? "notifications-disabled-symbolic.svg"
                : "notifications-symbolic.svg"
            iconSize: 17
            iconColor: AppState.dndEnabled ? "#6E6E77" : "#E6E6E6"
            badge: AppState.hasNotifs
            active: root.activeSection === "notifications"
            onClicked: root.notifyClicked()
        }

        CapsuleButton {
            iconFile: NetworkService.wifiSignalIcon(
                NetworkService.connectedSignal,
                NetworkService.wifiEnabled && !!NetworkService.connectedWifi)
            iconSize: 17
            iconColor: NetworkService.wifiEnabled && NetworkService.connectedWifi
                ? "#68D391" : "#6E6E77"
            active: root.activeSection === "wifi"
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
                ? "#6E6E77"
                : NetworkService.btConnectedCount > 0 ? "#63B3ED" : "#E6E6E6"
            active: root.activeSection === "bluetooth"
            onClicked: root.bluetoothClicked()
        }

        // Pil (ikon + yüzde)
        Item {
            width: 58; height: 32

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: Math.min(width, height) / 2
                color: root.activeSection === "battery"
                    ? "#1FFFFFFF"
                    : (batHover.containsMouse ? (root.theme ? root.theme.hover : "#1C1C1E") : "transparent")
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            Row {
                x: Math.round((parent.width - width) / 2)
                y: Math.round((parent.height - height) / 2)
                spacing: 3
                ColorizedIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: {
                        if (PowerService.batteryCharging) return root._icon + "battery-android-frame-charging.svg"
                        if (root._batPct > 90) return root._icon + "battery-android-frame-full.svg"
                        if (root._batPct > 70) return root._icon + "battery-android-frame-6.svg"
                        if (root._batPct > 50) return root._icon + "battery-android-frame-5.svg"
                        if (root._batPct > 30) return root._icon + "battery-android-frame-4.svg"
                        if (root._batPct > 10) return root._icon + "battery-android-frame-3.svg"
                        return root._icon + "battery-android-frame-2.svg"
                    }
                    iconSize: 18
                    iconColor: "#E6E6E6"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root._batPct + "%"
                    color: root.theme ? root.theme.text : "#D4D4D4"
                    font.pixelSize: 11
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.bold: true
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
            iconFile: {
                var pct = Math.round((BrightnessService.value ?? 1) * 100)
                return pct > 60 ? "brightness-high-symbolic.svg"
                    : pct > 20 ? "brightness-medium-symbolic.svg"
                    : pct > 0 ? "brightness-low-symbolic.svg"
                    : "brightness-empty-symbolic.svg"
            }
            iconSize: 17
            iconColor: "#E6E6E6"
            active: root.activeSection === "brightness"
            onClicked: root.brightnessClicked()
            onWheeled: (delta) => {
                var v = Math.max(0.01, Math.min(1, BrightnessService.value + (delta > 0 ? 0.05 : -0.05)))
                BrightnessService.setValue(v)
                AppState.showOsd("brightness", v)
            }
        }

        CapsuleButton {
            iconFile: root._volumeIconName(AudioService.volume, AudioService.maxVolume, AudioService.muted)
            iconSize: 18
            iconColor: (AudioService.muted || AudioService.volume <= 0) ? "#7A7A80" : "#E6E6E6"
            active: root.activeSection === "volume"
            onClicked: root.volumeClicked()
            onWheeled: (delta) => {
                var v = Math.max(0, Math.min(AudioService.maxVolume, AudioService.volume + (delta > 0 ? 0.05 : -0.05)))
                AudioService.setVolume(v)
                AppState.showOsd("volume", v)
            }
        }

        // Kontrol Merkezi (4 kare) butonu. Adwaita grid ikonu koyu
        // dolgulu (#2e3436) geldiği için ColorizedIcon'un çarpma
        // tabanlı renklendirmesinde sönük kalır. Bu tek ikon için
        // önce beyaza çekilip tam #E6E6E6'e boyanır.
        Item {
            width: 28
            height: 32

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: Math.min(width, height) / 2
                color: root.activeSection === "home"
                    ? "#1FFFFFFF"
                    : (ccHover.containsMouse ? (root.theme ? root.theme.hover : "#1C1C1E") : "transparent")
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            ColorizedIcon {
                id: ccIcon
                anchors.centerIn: parent
                source: "/usr/share/icons/Adwaita/symbolic/actions/view-grid-symbolic.svg"
                iconSize: 16
                iconColor: "#E6E6E6"
            }

            ColorOverlay {
                anchors.fill: ccIcon
                source: ccIcon
                color: "#E6E6E6"
                opacity: 1.0
            }

            MouseArea {
                id: ccHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.controlCenterClicked()
            }
        }

        Rectangle {
            width: 1; height: 16; radius: 1
            anchors.verticalCenter: parent.verticalCenter
            color: root.theme ? root.theme.border : "#262628"
        }

        CapsuleButton {
            iconFile: "system-shutdown-symbolic.svg"
            iconSize: 16
            iconColor: "#E6E6E6"
            active: root.activeSection === "power"
            onClicked: root.powerClicked()
        }
    }
}
