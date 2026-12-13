import QtQuick

Rectangle {
    id: chip

    property Item theme: null
    property string label: ""
    property bool selected: false

    signal clicked()

    height: 26
    width: Math.min(160, chipText.implicitWidth + 24)
    radius: 7
    color: selected
        ? (theme ? theme.accentBright : "#E4E4E8")
        : (chipMouse.containsMouse ? (theme ? theme.hover : "#1A1A1F") : (theme ? theme.empty : "#141418"))
    border.color: theme ? theme.border : "#26262B"
    border.width: 1
    Behavior on color { ColorAnimation { duration: 120 } }

    Text {
        id: chipText
        anchors.centerIn: parent
        width: parent.width - 16
        text: chip.label
        color: chip.selected
            ? (theme ? theme.activeText : "#0A0A0C")
            : (theme ? theme.text : "#D4D4DA")
        font.pixelSize: 9
        font.family: theme ? theme.fontFamily : "Inter"
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
    }

    MouseArea {
        id: chipMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
}
