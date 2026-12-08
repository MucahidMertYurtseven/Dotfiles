import QtQuick

Rectangle {
    id: chip

    property Item theme: null
    property string label: ""
    property bool selected: false

    signal clicked()

    height: 24
    width: Math.min(150, chipText.implicitWidth + 26)
    radius: 6
    color: selected
        ? (theme ? theme.active : "#a6cadd")
        : (theme ? theme.empty : "#336279")
    border.color: theme ? theme.border : "#66376075"
    border.width: 1

    Text {
        id: chipText
        anchors.centerIn: parent
        width: parent.width - 18
        text: chip.label
        color: chip.selected
            ? (theme ? theme.activeText : "#272727")
            : (theme ? theme.text : "#c2c5c6")
        font.pixelSize: 9
        font.family: theme ? theme.fontFamily : "monospace"
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
}
