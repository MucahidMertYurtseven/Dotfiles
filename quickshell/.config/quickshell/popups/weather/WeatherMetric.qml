// Tek metrik kartı — sade bento hücresi (etiket + değer + kısa alt bilgi)
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    property Item theme: null
    property string label: ""
    property string value: ""
    property string unit: ""
    property string sub: ""

    readonly property color _card: theme ? theme.empty : "#141418"
    readonly property color _line: theme ? theme.border : "#26262B"
    readonly property color _bright: theme ? theme.accentBright : "#E4E4E8"
    readonly property color _muted: theme ? theme.textMuted : "#9A9AA2"
    readonly property string _font: theme ? theme.fontFamily : "Inter"

    Layout.fillWidth: true
    Layout.fillHeight: true
    radius: 10
    color: _card
    border.color: _line
    border.width: 1

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 0

        Text {
            Layout.fillWidth: true
            text: root.label
            color: root._muted
            font.pixelSize: 9
            font.bold: true
            font.letterSpacing: 0.5
            font.family: root._font
            elide: Text.ElideRight
        }

        Item { Layout.fillHeight: true }

        RowLayout {
            Layout.fillWidth: true
            spacing: 3
            Text {
                text: root.value
                color: root._bright
                font.pixelSize: 16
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
                Layout.bottomMargin: 2
            }
            Item { Layout.fillWidth: true }
        }

        Text {
            Layout.fillWidth: true
            visible: root.sub !== ""
            text: root.sub
            color: root._muted
            font.pixelSize: 10
            font.family: root._font
            elide: Text.ElideRight
        }
    }
}
