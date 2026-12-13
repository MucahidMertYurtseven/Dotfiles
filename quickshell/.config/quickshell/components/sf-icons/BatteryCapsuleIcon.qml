import qs.components
import QtQuick

Item {
    id: root
    property real percent: 0
    property bool charging: false
    property bool showLabel: true
    property color labelColor: "#E4E4E8"
    property int iconSize: 15
    readonly property real ratio: Math.max(0, Math.min(1, percent / 100))
    readonly property color fillColor: charging ? "#34C759"
        : percent <= 20 ? "#EF4444" : "#E4E4E8"

    width: 22 + 2 + 4 + (showLabel ? 6 + label.implicitWidth : 0)
    height: 18

    Rectangle {
        id: body
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        width: 22
        height: 11
        radius: 3
        color: "transparent"
        border.color: "#9A9AA2"
        border.width: 1.5

        Rectangle {
            x: 2
            y: 2
            width: Math.max(0, (body.width - 4) * root.ratio)
            height: 7
            radius: 1.5
            color: root.fillColor
        }

        SfIcon {
            visible: root.charging
            anchors.centerIn: parent
            name: "bolt.svg"
            iconColor: "#0A0A0C"
            iconSize: 8
        }
    }

    Rectangle {
        x: body.width
        anchors.verticalCenter: parent.verticalCenter
        width: 2
        height: 4
        radius: 1
        color: "#9A9AA2"
    }

    Text {
        id: label
        visible: root.showLabel
        x: body.width + 2 + 4 + 6
        anchors.verticalCenter: parent.verticalCenter
        text: "%" + Math.round(root.percent)
        color: root.labelColor
        font.pixelSize: 12
        font.weight: Font.Medium
        font.family: "Inter"
    }
}
