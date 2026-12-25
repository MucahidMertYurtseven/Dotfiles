// ============================================================
// DİNAMİK PİL İKONU — gerçek doluluk oranlı, keskin çizgili
// ============================================================
import QtQuick
import Quickshell
import Quickshell.Widgets

Item {
    id: root
    property real percent: 0.8       // 0..1
    property bool charging: false
    property bool plugged: false
    property color tint: "#E6E6E6"
    property color lowColor: "#FF453A"
    property color chargeColor: "#2FB356"
    property color boltColor: "#F2F2F2"

    readonly property real pct: Math.max(0, Math.min(1, percent))
    readonly property color levelColor: pct <= 0.2
        ? lowColor : ((charging || plugged) ? chargeColor : tint)
    readonly property real bodyGap: Math.max(0.8, height * 0.05)
    readonly property real nubW: Math.max(2, height * 0.16)
    readonly property real bodyW: width - nubW - bodyGap
    readonly property real borderW: Math.max(1, height * 0.11)
    readonly property real innerPad: Math.max(1.5, height * 0.17)

    implicitWidth: 24
    implicitHeight: 12

    Rectangle {
        id: body
        x: 0; y: 0
        width: root.bodyW
        height: root.height
        radius: Math.min(3.5, root.height * 0.24)
        color: "transparent"
        border.color: root.tint
        border.width: root.borderW
    }

    Rectangle {
        x: body.width + root.bodyGap
        anchors.verticalCenter: body.verticalCenter
        width: root.nubW
        height: Math.max(4, root.height * 0.42)
        radius: Math.min(1.2, height * 0.35)
        color: root.tint
    }

    ClippingRectangle {
        anchors.fill: body
        anchors.margins: root.innerPad
        radius: Math.max(1, body.radius - root.innerPad * 0.45)
        antialiasing: true
        color: "transparent"

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: parent.width * root.pct
            radius: parent.radius
            color: root.levelColor
        }
    }

    Canvas {
        id: bolt
        visible: root.charging
        anchors.centerIn: body
        width: Math.max(5, root.height * 0.5)
        height: Math.max(7, root.height * 0.68)
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.fillStyle = root.boltColor
            ctx.beginPath()
            ctx.moveTo(width * 0.58, 0)
            ctx.lineTo(width * 0.10, height * 0.56)
            ctx.lineTo(width * 0.44, height * 0.56)
            ctx.lineTo(width * 0.34, height)
            ctx.lineTo(width * 0.90, height * 0.40)
            ctx.lineTo(width * 0.55, height * 0.40)
            ctx.closePath()
            ctx.fill()
        }
        Connections {
            target: root
            function onChargingChanged() { bolt.requestPaint() }
            function onWidthChanged() { bolt.requestPaint() }
            function onHeightChanged() { bolt.requestPaint() }
        }
    }
}
