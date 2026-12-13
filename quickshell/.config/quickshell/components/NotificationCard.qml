// ============================================================
// BİLDİRİM KARTI — toast ve Bildirimler sayfası için ortak görsel
// Opak #141418 / #0A0A0C kart, aciliyet şeridi, hover kapatma.
// ============================================================
import QtQuick
import QtQuick.Layouts

Item {
    id: card
    property Item theme: null
    property string summary: ""
    property string body: ""
    property int urgency: 0
    property color cardColor: theme ? theme.empty : "#141418"
    property int cornerRadius: 16
    property bool hoverHighlight: false
    property int bodyMaxLines: 2
    property bool closeAlwaysVisible: true
    signal clicked()
    signal closeRequested()

    readonly property bool hovered: cardMouse.containsMouse || closeMouse.containsMouse

    implicitHeight: Math.max(58, content.implicitHeight + 20)
    height: implicitHeight
    width: parent ? parent.width : 0

    Rectangle {
        anchors.fill: parent
        radius: card.cornerRadius
        color: card.hoverHighlight && card.hovered
            ? (card.theme ? card.theme.hover : "#1A1A1F")
            : card.cardColor
        border.color: card.theme ? card.theme.border : "#26262B"
        border.width: 1
    }

    MouseArea {
        id: cardMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: card.clicked()
    }

    RowLayout {
        id: content
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        spacing: 8

        Rectangle {
            width: 3
            Layout.fillHeight: true
            radius: 1.5
            color: card.urgency === 2
                ? (card.theme ? card.theme.warn : "#E4E4E8")
                : card.urgency === 1
                    ? (card.theme ? card.theme.text : "#D4D4DA")
                    : (card.theme ? card.theme.textMuted : "#8E8E96")
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: card.summary
                color: card.theme ? card.theme.textBright : "#F0F0F4"
                font.pixelSize: 11
                font.bold: true
                font.family: card.theme ? card.theme.fontFamily : "Inter"
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: card.body !== ""
                text: card.body
                color: card.theme ? card.theme.text : "#D4D4DA"
                font.pixelSize: 10
                font.family: card.theme ? card.theme.fontFamily : "Inter"
                wrapMode: Text.WordWrap
                maximumLineCount: card.bodyMaxLines
                elide: Text.ElideRight
            }
        }

        Item {
            width: 22
            height: 22
            Layout.alignment: Qt.AlignVCenter
            opacity: card.closeAlwaysVisible || card.hovered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                radius: 11
                color: closeMouse.containsMouse
                    ? (card.theme ? card.theme.hover : "#26262B")
                    : "#1F1F24"
                border.color: card.theme ? card.theme.border : "#26262B"
                border.width: 1

                Rectangle {
                    width: 8; height: 1.5; radius: 0.75
                    anchors.centerIn: parent
                    rotation: 45
                    color: card.theme ? card.theme.text : "#D4D4DA"
                }
                Rectangle {
                    width: 8; height: 1.5; radius: 0.75
                    anchors.centerIn: parent
                    rotation: -45
                    color: card.theme ? card.theme.text : "#D4D4DA"
                }
            }

            MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: card.closeAlwaysVisible || card.hovered
                cursorShape: Qt.PointingHandCursor
                onClicked: card.closeRequested()
            }
        }
    }
}
