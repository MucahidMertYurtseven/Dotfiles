// Kare metrik kartı (110×110) — Lucide line ikon + değer + açıklama
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components

Rectangle {
    id: root
    property Item theme: null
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

    width: 110
    height: 110
    radius: 16
    color: _card

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 12
            spacing: 4
            ColorizedIcon {
                visible: root.icon !== ""
                source: root.icon !== "" ? root._icons + root.icon + ".svg" : ""
                iconSize: 12
                iconColor: root._muted
            }
            Text {
                Layout.fillWidth: true
                text: root.label
                color: root._muted
                font.pixelSize: 8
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
                font.pixelSize: 18
                font.bold: true
                font.family: root._font
            }
            Text {
                visible: root.unit !== ""
                text: root.unit
                color: root._muted
                font.pixelSize: 8
                font.family: root._font
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 3
                elide: Text.ElideRight
            }
            Item { Layout.fillWidth: true }
        }

        Text {
            Layout.fillWidth: true
            Layout.topMargin: 2
            visible: root.sub !== ""
            text: root.sub
            color: root._muted
            font.pixelSize: 8
            font.family: root._font
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            lineHeight: 1.05
        }
    }
}
