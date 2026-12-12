// ============================================================
// BAR AĞ WIDGET'I — Wi-Fi ve Bluetooth ikonları
// Tıklanınca ilgili popup'ı açar
// ============================================================
import QtQuick
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null

    signal wifiClicked()
    signal bluetoothClicked()

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"

    height: 32
    width: innerRow.width + 16

    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgBar : "#7f102935"
        radius: 14
        border.color: theme ? theme.border : "#66376075"
        border.width: 1
        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

        Row {
            id: innerRow
            anchors.centerIn: parent
            spacing: 0

            // Wi-Fi ikonu
            Item {
                width: 24; height: 32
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

            // Ayraç
            Item { width: 8; height: 32
                Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: theme ? theme.border : "#66376075"; opacity: 0.5 }
            }

            // Bluetooth ikonu
            Item {
                width: 28; height: 32
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: NetworkService.btEnabled
                        ? (NetworkService.btConnectedCount > 0
                            ? root._icon + "network-bluetooth-connected-symbolic.svg"
                            : root._icon + "network-bluetooth-activated-symbolic.svg")
                        : root._icon + "network-bluetooth-inactive-symbolic.svg"
                    iconSize: 18
                    iconColor: NetworkService.btEnabled
                        ? (NetworkService.btConnectedCount > 0 ? (theme ? theme.green : "#78c293") : (theme ? theme.accentBright : "#a6ddd3"))
                        : (theme ? theme.textMuted : "#7fa8bc")
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.bluetoothClicked()
                }
            }
        }
    }
}
