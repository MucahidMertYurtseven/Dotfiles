// Kare metrik kartı — Lucide line ikon + değer + açıklama (parametrik boyut)
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components

Rectangle {
    id: root
    property Item theme: null
    property real cardSize: 153
    property string icon: ""
    property string label: ""
    property string value: ""
    property string unit: ""
    property string sub: ""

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
        anchors.margins: 14
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 14
            spacing: 5
            ColorizedIcon {
                visible: root.icon !== ""
                source: root.icon !== "" ? root._icons + root.icon + ".svg" : ""
                iconSize: 14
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
            Layout.topMargin: 5
            spacing: 2
            Text {
                text: root.value
                color: root._bright
                font.pixelSize: 23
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

        Text {
            Layout.fillWidth: true
            Layout.topMargin: 3
            visible: root.sub !== ""
            text: root.sub
            color: root._muted
            font.pixelSize: 10
            font.family: root._font
            wrapMode: Text.WordWrap
            maximumLineCount: 3
            elide: Text.ElideRight
            lineHeight: 1.05
        }
    }
}
