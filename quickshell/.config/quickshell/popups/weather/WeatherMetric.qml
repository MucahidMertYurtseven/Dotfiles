// Tek metrik kartı — sade bento hücresi (etiket + büyük değer + alt bilgi + ince bar)
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    property Item theme: null
    property string label: ""
    property string value: ""
    property string unit: ""
    property string sub: ""
    property real progress: -1

    readonly property color _card: theme ? theme.empty : "#141418"
    readonly property color _bright: theme ? theme.accentBright : "#E4E4E8"
    readonly property color _muted: theme ? theme.textMuted : "#9A9AA2"
    readonly property color _track: "#26262B"
    readonly property string _font: theme ? theme.fontFamily : "Inter"

    Layout.fillWidth: true
    Layout.fillHeight: true
    radius: 16
    color: _card

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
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

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 3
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
            Layout.topMargin: 1
            visible: root.sub !== ""
            text: root.sub
            color: root._muted
            font.pixelSize: 9
            font.family: root._font
            elide: Text.ElideRight
        }

        Item { Layout.fillHeight: true }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 4
            visible: root.progress >= 0

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 3
                radius: 1.5
                color: root._track
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * Math.max(0, Math.min(1, root.progress))
                height: 3
                radius: 1.5
                color: root._bright
            }
        }
    }
}
