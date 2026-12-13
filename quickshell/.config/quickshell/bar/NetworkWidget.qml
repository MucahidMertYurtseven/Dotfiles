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

            // Wi-Fi ikonu
            Item {
                width: 24; height: 32
                WifiSignalIcon {
                    anchors.centerIn: parent
                    iconSize: 16
                    strength: NetworkService.connectedSignal
                    connected: !!NetworkService.connectedWifi
                    enabled: NetworkService.wifiEnabled
                    activeColor: NetworkService.connectedWifi ? (theme ? theme.green : "#E4E4E8") : (theme ? theme.text : "#E4E4E8")
                    passiveColor: "#3A3A42"
                    inactiveColor: "#52525B"
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.wifiClicked()
                }
            }

            // Ayraç
            Item { width: 8; height: 32
                Rectangle { anchors.centerIn: parent; width: 1; height: 18; color: theme ? theme.border : "#26262B"; opacity: 0.5 }
            }

            // Bluetooth ikonu
            Item {
                width: 28; height: 32
                SfIcon {
                    anchors.centerIn: parent
                    iconSize: 16
                    name: NetworkService.btEnabled ? "bluetooth.svg" : "bluetooth-slash.svg"
                    iconColor: !NetworkService.btEnabled ? "#52525B"
                        : NetworkService.btConnectedCount > 0 ? (theme ? theme.green : "#E4E4E8") : "#9A9AA2"
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                    onClicked: root.bluetoothClicked()
                }
            }
        }
    }
}
