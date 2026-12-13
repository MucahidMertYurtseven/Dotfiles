import QtQuick

Item {
    id: slider

    property Item theme: null
    property real value: 0
    property bool muted: false
    property bool showValue: false
    property string valueText: ""

    signal moved(real v)

    width: parent ? parent.width : 0
    height: showValue ? 34 : 24

    readonly property real _ratio: Math.max(0, Math.min(1, value))
    readonly property bool _hovered: sliderMouse.containsMouse || sliderMouse.pressed

    function _set(mx) {
        slider.moved(Math.max(0, Math.min(1, mx / Math.max(1, width))))
    }

    Text {
        visible: slider.showValue
        anchors.top: parent.top
        anchors.right: parent.right
        text: slider.valueText !== ""
            ? slider.valueText
            : Math.round(slider._ratio * 100) + "%"
        color: slider.theme ? slider.theme.textMuted : "#8E8E96"
        font.pixelSize: 9
        font.family: slider.theme ? slider.theme.fontFamily : "Inter"
    }

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: slider.showValue ? 6 : 0
        height: slider._hovered ? 8 : 6
        radius: height / 2
        color: slider.theme ? slider.theme.border : "#26262B"
        Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: parent.width * slider._ratio
            radius: parent.radius
            color: slider.muted
                ? (slider.theme ? slider.theme.textMuted : "#8E8E96")
                : (slider.theme ? slider.theme.accentBright : "#E4E4E8")
        }
    }

    Rectangle {
        width: slider._hovered ? 14 : 12
        height: width
        radius: width / 2
        anchors.verticalCenter: track.verticalCenter
        x: Math.max(0, Math.min(parent.width - width, parent.width * slider._ratio - width / 2))
        color: slider.theme ? slider.theme.textBright : "#F0F0F4"
        border.color: slider.theme ? slider.theme.bgPopup : "#0A0A0C"
        border.width: 1
        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        id: sliderMouse
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.top: parent.top
        anchors.topMargin: slider.showValue ? 18 : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: (mouse) => slider._set(mouse.x)
        onPositionChanged: (mouse) => { if (pressed) slider._set(mouse.x) }
    }
}
