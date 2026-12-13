// ============================================================
// NERD FONT IKONU — Material Design Icons glifi
// ============================================================
import QtQuick
import qs.services

Item {
    id: root

    property string glyph: ""
    property color iconColor: "#E4E4E8"
    property int iconSize: 15
    property var theme: null

    readonly property string iconFont: theme && theme.iconFont
        ? theme.iconFont : Icons.fontFamily

    width: iconSize
    height: iconSize

    Text {
        anchors.centerIn: parent
        text: root.glyph
        color: root.iconColor
        font.family: root.iconFont
        font.pixelSize: root.iconSize
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        renderType: Text.NativeRendering
    }
}
