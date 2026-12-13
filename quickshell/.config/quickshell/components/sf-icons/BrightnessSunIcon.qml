import qs.components
import QtQuick

Item {
    id: root
    property real value: 0
    property color iconColor: "#E4E4E8"
    property int iconSize: 15
    width: iconSize
    height: iconSize

    readonly property real _t: Math.max(0, Math.min(1, value))

    SfIcon {
        anchors.fill: parent
        name: "sun-core.svg"
        iconColor: root.iconColor
        iconSize: root.iconSize
        opacity: 0.45 + 0.55 * root._t
        scale: 0.8 + 0.2 * root._t
    }
    SfIcon {
        anchors.fill: parent
        name: "sun-rays.svg"
        iconColor: root.iconColor
        iconSize: root.iconSize
        opacity: 0.45 + 0.55 * root._t
        scale: 0.62 + 0.38 * root._t
    }
}
