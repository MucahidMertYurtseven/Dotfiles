// ============================================================
// ORTAK POPUP ÇENTİĞİ — Dynamic Island popup kapatma tutamağı
// Alarm/Etkinlik düzenleyicisindeki referans görünümle birebir:
// 36×3 pill, radius 1.5, dış üst kenardan 12 px, yatay ortalı.
// Hitbox 88×16; tıklama yalnızca `clicked` sinyali yayar.
// ============================================================
import QtQuick

Item {
    id: handleRoot

    signal clicked()

    width: 88
    height: 16
    z: 400

    readonly property color normalColor: Qt.rgba(1, 1, 1, 0.22)
    readonly property color hoverColor: "#5A5A62"
    readonly property color pressedColor: "#71717A"

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 12
        width: 36
        height: 3
        radius: 1.5
        border.width: 0
        color: handleMouse.pressed
            ? handleRoot.pressedColor
            : (handleMouse.containsMouse ? handleRoot.hoverColor : handleRoot.normalColor)
        Behavior on color {
            ColorAnimation { duration: 120; easing.type: Easing.OutCubic }
        }
    }

    MouseArea {
        id: handleMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: handleRoot.clicked()
    }
}
