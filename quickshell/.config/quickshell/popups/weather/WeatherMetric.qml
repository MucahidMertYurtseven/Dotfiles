// Kare metrik kartı — Lucide line ikon + değer + açıklama (parametrik boyut)
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components

Rectangle {
    id: root
    property Item theme: null
    property real cardSize: 144
    property string icon: ""
    property string label: ""
    property string value: ""
    property string unit: ""
    property string sub: ""
    property bool showBar: false
    property real barProgress: 0
    readonly property color _ice: "#7DD3FC"

    readonly property color _card: theme ? theme.empty : "#141418"
    readonly property color _bright: theme ? theme.accentBright : "#E4E4E8"
    readonly property color _muted: theme ? theme.textMuted : "#9A9AA2"
    readonly property string _font: theme ? theme.fontFamily : "Inter"
    readonly property string _icons: Quickshell.shellDir + "/bar/icons/weather/"

    width: cardSize
    height: cardSize
    radius: 16
    color: _card

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 13
            spacing: 4
            ColorizedIcon {
                visible: root.icon !== ""
                source: root.icon !== "" ? root._icons + root.icon + ".svg" : ""
                iconSize: 13
                iconColor: root._muted
            }
            Text {
                Layout.fillWidth: true
                text: root.label
                color: root._muted
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 0.3
                font.family: root._font
                elide: Text.ElideRight
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 2
            Text {
                text: root.value
                color: root._bright
                font.pixelSize: 21
                font.bold: true
                font.family: root._font
            }
            Text {
                visible: root.unit !== ""
                text: root.unit
                color: root._muted
                font.pixelSize: 10
                font.family: root._font
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 4
                elide: Text.ElideRight
            }
            Item { Layout.fillWidth: true }
        }

        Rectangle {
            visible: root.showBar
            Layout.fillWidth: true
            Layout.topMargin: 6
            Layout.preferredHeight: 3
            radius: 1.5
            color: "#26262B"
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, root.barProgress))
                height: parent.height
                radius: parent.radius
                color: root._ice
                opacity: 0.85
            }
        }

        Item { Layout.fillHeight: true }

        Text {
            Layout.fillWidth: true
            Layout.topMargin: 2
            visible: root.sub !== ""
            text: root.sub
            color: root._muted
            font.pixelSize: 9
            font.family: root._font
            wrapMode: Text.WordWrap
            maximumLineCount: 3
            elide: Text.ElideRight
            lineHeight: 1.05
        }
    }
}
