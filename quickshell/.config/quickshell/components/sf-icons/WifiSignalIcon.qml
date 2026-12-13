import qs.components
import QtQuick

Item {
    id: root
    property real strength: 0
    property bool connected: false
    property bool enabled: true
    property color activeColor: "#E4E4E8"
    property color passiveColor: "#3A3A42"
    property color inactiveColor: "#52525B"
    property int iconSize: 15
    width: iconSize
    height: iconSize

    readonly property int _rings: !root.connected ? 0
        : root.strength > 0.80 ? 3
        : root.strength > 0.55 ? 3
        : root.strength > 0.25 ? 2 : 1
    readonly property bool _nearFull: root.strength > 0.80

    SfIcon {
        visible: !root.enabled
        anchors.fill: parent
        name: "wifi-slash.svg"
        iconColor: root.inactiveColor
        iconSize: root.iconSize
    }

    SfIcon {
        visible: root.enabled
        anchors.fill: parent
        name: "wifi-dot.svg"
        iconColor: !root.connected ? root.inactiveColor : root.activeColor
        iconSize: root.iconSize
    }

    SfIcon {
        visible: root.enabled
        anchors.fill: parent
        name: "wifi-arc-1.svg"
        iconColor: root.connected && root._rings >= 1 ? root.activeColor : (!root.connected ? root.inactiveColor : root.passiveColor)
        iconSize: root.iconSize
    }
    SfIcon {
        visible: root.enabled
        anchors.fill: parent
        name: "wifi-arc-2.svg"
        iconColor: root.connected && root._rings >= 2 ? root.activeColor : (!root.connected ? root.inactiveColor : root.passiveColor)
        iconSize: root.iconSize
    }
    SfIcon {
        visible: root.enabled
        anchors.fill: parent
        name: "wifi-arc-3.svg"
        opacity: root._nearFull ? 1.0 : 0.78
        iconColor: root.connected && root._rings >= 3 ? root.activeColor : (!root.connected ? root.inactiveColor : root.passiveColor)
        iconSize: root.iconSize
    }
}
