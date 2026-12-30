// ============================================================
// BİLDİRİM KARTI — toast ve Bildirimler sayfası için ortak görsel
// Opak #131315 / #0A0A0C kart, aciliyet şeridi, hover kapatma.
// ============================================================
import QtQuick
import QtQuick.Layouts

Item {
    id: card
    property Item theme: null
    property string summary: ""
    property string body: ""
    property int urgency: 0
    property color cardColor: theme ? theme.empty : "#131315"
    property int cornerRadius: 16
    property bool shellOutline: false
    property bool hoverHighlight: false
    property int bodyMaxLines: 2
    property bool closeAlwaysVisible: true
    signal clicked()
    signal closeRequested()

    readonly property bool hovered: cardMouse.containsMouse || closeMouse.containsMouse

    implicitHeight: Math.max(56, content.implicitHeight + 20)
    height: implicitHeight
    width: parent ? parent.width : 0

    Rectangle {
        anchors.fill: parent
        radius: card.cornerRadius
        color: card.hoverHighlight && card.hovered
            ? (card.theme ? card.theme.hover : "#1C1C1E")
            : card.cardColor
        border.color: card.shellOutline
            ? (card.theme && card.theme.shellBorderColor !== undefined ? card.theme.shellBorderColor : "#202024")
            : "transparent"
        border.width: card.shellOutline
            ? (card.theme && card.theme.shellBorderWidth !== undefined ? card.theme.shellBorderWidth : 1)
            : 0
        antialiasing: true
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
                ? (card.theme ? card.theme.warn : "#E6E6E6")
                : card.urgency === 1
                    ? (card.theme ? card.theme.text : "#D4D4D4")
                    : "#9C9C9E"
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: card.summary
                color: card.theme ? card.theme.textBright : "#F2F2F2"
                font.pixelSize: 12
                font.bold: true
                font.family: card.theme ? card.theme.fontFamily : "Inter"
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: card.body !== ""
                text: card.body
                color: "#9C9C9E"
                font.pixelSize: 11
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
                    ? (card.theme ? card.theme.hover : "#262628")
                    : "#1E1E20"
                border.color: card.theme ? card.theme.border : "#262628"
                border.width: 1

                Rectangle {
                    width: 8; height: 1.5; radius: 0.75
                    anchors.centerIn: parent
                    rotation: 45
                    color: "#9C9C9E"
                }
                Rectangle {
                    width: 8; height: 1.5; radius: 0.75
                    anchors.centerIn: parent
                    rotation: -45
                    color: "#9C9C9E"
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
