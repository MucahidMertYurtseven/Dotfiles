// ============================================================
// SF ICON — 48 px kaynaktan keskin SVG render + renklendirme
// ============================================================
import QtQuick
import Quickshell
import QtQuick.Effects

Item {
    id: root
    property string name: ""
    property url source: name !== "" ? Quickshell.shellDir + "/assets/sf-icons/" + name : ""
    property color iconColor: "#E4E4E8"
    property int iconSize: 15
    width: iconSize
    height: iconSize

    Image {
        id: img
        anchors.fill: parent
        source: root.source
        sourceSize: Qt.size(48, 48)
        smooth: true
        antialiasing: true
        fillMode: Image.PreserveAspectFit
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        source: img
        colorization: 1.0
        colorizationColor: root.iconColor
    }
}
