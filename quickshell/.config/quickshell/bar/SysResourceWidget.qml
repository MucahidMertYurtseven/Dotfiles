// ============================================================
// BAR SİSTEM KAYNAK WIDGET'I — CPU, RAM, sıcaklık
// Değerler belirli eşiklerin üstündeyse kırmızı renk alır
// ============================================================
import QtQuick
import Quickshell
import qs.services
import qs.components

Rectangle {
    id: root
    property Item theme: null
    property bool moduleEnabled: true

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"

    height: 32
    implicitWidth: row.implicitWidth + 28
    visible: moduleEnabled && SystemService.ramUsed > 0

    color: "#000000"
    radius: height / 2
    border.color: "#2a2a2e"
    border.width: 1
    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

    Row {
        id: row
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        spacing: 8

        // CPU yükü
        Row {
            width: Math.round(implicitWidth)
            spacing: 4
            ColorizedIcon {
                source: root._icon + "computer-symbolic.svg"
                iconSize: 18
                iconColor: "#E6E6E6"
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: Math.round(SystemService.cpuLoad) + "%"
                color: SystemService.cpuLoad > 80 ? (theme ? theme.warn : "#E6E6E6") : (theme ? theme.text : "#c2c5c6")
                font.pixelSize: 14; font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }

        // RAM kullanımı
        Row {
            width: Math.round(implicitWidth)
            spacing: 4
            ColorizedIcon {
                source: root._icon + "drive-harddisk-symbolic.svg"
                iconSize: 18
                iconColor: "#E6E6E6"
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: Math.round(SystemService.ramUsed * 100) + "%"
                color: SystemService.ramUsed > 0.8 ? (theme ? theme.warn : "#E6E6E6") : (theme ? theme.text : "#c2c5c6")
                font.pixelSize: 14; font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }

        // Sıcaklık
        Row {
            width: Math.round(implicitWidth)
            spacing: 4
            visible: SystemService.temp > 0
            ColorizedIcon {
                source: root._icon + "temperature-normal-symbolic.svg"
                iconSize: 18
                iconColor: "#E6E6E6"
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: SystemService.temp + "\u00B0"
                color: SystemService.temp > 80 ? (theme ? theme.warn : "#E6E6E6") : (theme ? theme.text : "#c2c5c6")
                font.pixelSize: 14; font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }
    }
}
