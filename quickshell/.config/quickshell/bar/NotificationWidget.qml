// ============================================================
// BAR BİLDİRİM İKONU — sağ üstte bildirim çanı
// DND, okunmamış bildirim veya boş durumuna göre ikon değişir
// Tıklanınca bildirim popup'ını açar
// ============================================================
import QtQuick
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    readonly property string _icon: Quickshell.shellDir + "/assets/icons/"

    signal notifyClicked()

        height: 32
    width: notifInner.width + 16

    // Bar modülü arkaplanı
    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgBar : "#0A0A0C"
        radius: 14
        border.color: theme ? theme.border : "#26262B"
        border.width: 1
        Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

        Item {
            id: notifInner
            anchors.centerIn: parent
            width: 28
            height: 32

            // Duruma göre ikon: DND / var / yok
            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icon + (AppState.dndEnabled ? "notifications_off.svg" : "notifications.svg")
                iconSize: 16
                iconColor: AppState.dndEnabled ? "#9A9AA2" : "#E4E4E8"
            }

            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true
                onClicked: root.notifyClicked()
            }
        }
    }
}
