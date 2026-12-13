import qs.components
import QtQuick
import Quickshell

Item {
    id: root
    property bool dnd: false
    property color iconColor: "#E4E4E8"
    property color dndColor: "#9A9AA2"
    property int iconSize: 15
    width: iconSize
    height: iconSize

    SfIcon {
        anchors.fill: parent
        name: root.dnd ? "bell-slash.svg" : "bell-fill.svg"
        iconColor: root.dnd ? root.dndColor : root.iconColor
        iconSize: root.iconSize
    }
}
