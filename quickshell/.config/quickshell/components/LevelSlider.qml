import QtQuick

Item {
    id: slider

    property Item theme: null
    property real value: 0
    property bool muted: false

    signal moved(real v)

    width: parent ? parent.width : 0
    height: 24

    readonly property real _ratio: Math.max(0, Math.min(1, value))

    function _set(mx) {
        slider.moved(Math.max(0, Math.min(1, mx / Math.max(1, width))))
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 6
        radius: 3
        color: slider.theme ? slider.theme.border : "#66376075"

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: parent.width * slider._ratio
            radius: parent.radius
            color: slider.muted
                ? (slider.theme ? slider.theme.textMuted : "#7fa8bc")
                : (slider.theme ? slider.theme.active : "#a6cadd")
        }
    }

    Rectangle {
        width: 12; height: 12; radius: 6
        anchors.verticalCenter: parent.verticalCenter
        x: Math.max(0, Math.min(parent.width - width, parent.width * slider._ratio - width / 2))
        color: slider.theme ? slider.theme.textBright : "#f7f7f7"
        border.color: slider.theme ? slider.theme.bgPopup : "#143545"
        border.width: 1
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: (mouse) => slider._set(mouse.x)
        onPositionChanged: (mouse) => { if (pressed) slider._set(mouse.x) }
    }
}
