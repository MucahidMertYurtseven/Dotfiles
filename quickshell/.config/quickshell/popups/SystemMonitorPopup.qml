// ============================================================
// SİSTEM MONİTÖRÜ POPUP'I
// Sol bardaki CPU / RAM / sıcaklık kümesine tıklayınca açılır.
// Canlı sparkline grafikleri + büyük değerler.
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false

    anchors.fill: parent

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"
    readonly property int histLen: 44

    property var cpuHist: []
    property var ramHist: []
    property var tempHist: []

    function _push(arr, v) {
        var a = arr.slice()
        a.push(v)
        while (a.length > root.histLen)
            a.shift()
        return a
    }

    function _seed(v) {
        var a = []
        for (var i = 0; i < root.histLen; i++)
            a.push(v)
        return a
    }

    Component.onCompleted: {
        cpuHist = _seed(SystemService.cpuLoad)
        ramHist = _seed(SystemService.ramUsed * 100)
        tempHist = _seed(SystemService.temp)
    }

    Timer {
        interval: 2000
        running: root.open
        repeat: true
        onTriggered: {
            root.cpuHist = root._push(root.cpuHist, SystemService.cpuLoad)
            root.ramHist = root._push(root.ramHist, SystemService.ramUsed * 100)
            root.tempHist = root._push(root.tempHist, SystemService.temp)
        }
    }

    // ---------- arka plan ----------
    Rectangle {
        anchors.fill: parent
        color: root.theme ? root.theme.bgPopupBlur : "#000000"
        radius: root.theme ? root.theme.popupRadius : 14
        border.color: root.theme ? root.theme.border : "#2a2a2a"
        border.width: 1
    }

    // ince üst ışık
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 1
        height: 1
        radius: 1
        color: Qt.rgba(1, 1, 1, 0.06)
    }

    // ---------- kart bileşeni ----------
    component StatCard: Rectangle {
        id: card
        property string label: ""
        property string value: ""
        property string sub: ""
        property var values: []
        property color accent: "#ffffff"
        property real maxValue: 100
        property real minValue: 0

        Layout.fillWidth: true
        implicitHeight: 104
        radius: 14
        color: Qt.rgba(1, 1, 1, 0.035)
        border.color: root.theme ? Qt.rgba(root.theme.border.r, root.theme.border.g, root.theme.border.b, 0.9) : "#2a2a2a"
        border.width: 1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 13
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: card.label
                    color: root.theme ? root.theme.textMuted : "#9a9a9a"
                    font.pixelSize: 9
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.bold: true
                    font.letterSpacing: 1.2
                    Layout.alignment: Qt.AlignVCenter
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: card.sub
                    color: root.theme ? root.theme.textMuted : "#9a9a9a"
                    font.pixelSize: 10
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    Layout.alignment: Qt.AlignVCenter
                }

                Text {
                    text: card.value
                    color: root.theme ? root.theme.textBright : "#ffffff"
                    font.pixelSize: 24
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.bold: true
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            MiniGraph {
                Layout.fillWidth: true
                Layout.fillHeight: true
                values: card.values
                lineColor: card.accent
                minValue: card.minValue
                maxValue: card.maxValue
            }
        }
    }

    // ---------- içerik ----------
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        // Başlık
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ColorizedIcon {
                source: root._icon + "computer-symbolic.svg"
                iconSize: 18
                iconColor: root.theme ? root.theme.active : "#ffffff"
            }

            ColumnLayout {
                spacing: 0
                Text {
                    text: "Sistem"
                    color: root.theme ? root.theme.textBright : "#ffffff"
                    font.pixelSize: 14
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.bold: true
                }
                Text {
                    text: "canlı izleme"
                    color: root.theme ? root.theme.textMuted : "#9a9a9a"
                    font.pixelSize: 10
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: upText.implicitWidth + 16
                implicitHeight: 22
                radius: 11
                color: Qt.rgba(1, 1, 1, 0.05)
                border.color: root.theme ? root.theme.border : "#2a2a2a"
                border.width: 1
                Text {
                    id: upText
                    anchors.centerIn: parent
                    text: "açık " + SystemService.uptime
                    color: root.theme ? root.theme.textMuted : "#9a9a9a"
                    font.pixelSize: 10
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                }
            }
        }

        StatCard {
            label: "İŞLEMCİ"
            value: Math.round(SystemService.cpuLoad) + "%"
            sub: "CPU"
            values: root.cpuHist
            accent: root.theme ? root.theme.active : "#ffffff"
            maxValue: 100
        }

        StatCard {
            label: "BELLEK"
            value: Math.round(SystemService.ramUsed * 100) + "%"
            sub: SystemService.ramUsedText
            values: root.ramHist
            accent: root.theme ? root.theme.green : "#7ee2a8"
            maxValue: 100
        }

        StatCard {
            label: "SICAKLIK"
            value: SystemService.temp + "\u00B0"
            sub: "paket"
            values: root.tempHist
            accent: SystemService.temp > 80 ? (root.theme ? root.theme.warn : "#ff9aa2")
                : (root.theme ? root.theme.active : "#ffffff")
            minValue: 20
            maxValue: 100
        }

        Item { Layout.fillHeight: true }

        // Alt bilgi
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                width: 6; height: 6; radius: 3
                color: root.theme ? root.theme.green : "#7ee2a8"
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                text: "2 sn'de bir güncelleniyor"
                color: root.theme ? root.theme.textMuted : "#9a9a9a"
                font.pixelSize: 9
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                text: "CPU · RAM · Sıcaklık"
                color: root.theme ? root.theme.textMuted : "#9a9a9a"
                font.pixelSize: 9
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }
}
