import qs.components
import QtQuick

Item {
    id: root
    property real value: 0
    property bool muted: false
    property color iconColor: "#E4E4E8"
    property color passiveColor: "#3A3A42"
    property int iconSize: 15
    width: iconSize
    height: iconSize

    SfIcon {
        visible: root.muted || root.value <= 0
        anchors.fill: parent
        name: "volume-slash.svg"
        iconColor: root.iconColor
        iconSize: root.iconSize
    }

    SfIcon {
        visible: !root.muted && root.value > 0
        anchors.fill: parent
        name: "speaker-fill.svg"
        iconColor: root.iconColor
        iconSize: root.iconSize
    }
    SfIcon {
        visible: !root.muted && root.value > 0
        anchors.fill: parent
        name: "wave-1.svg"
        iconColor: root.value > 0.0 ? root.iconColor : root.passiveColor
        iconSize: root.iconSize
    }
    SfIcon {
        visible: !root.muted && root.value > 0
        anchors.fill: parent
        name: "wave-2.svg"
        iconColor: root.value > 0.33 ? root.iconColor : root.passiveColor
        iconSize: root.iconSize
    }
    SfIcon {
        visible: !root.muted && root.value > 0
        anchors.fill: parent
        name: "wave-3.svg"
        iconColor: root.value > 0.66 ? root.iconColor : root.passiveColor
        iconSize: root.iconSize
    }
}
