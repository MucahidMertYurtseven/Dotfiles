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

        height: 32
    implicitWidth: row.implicitWidth + 16
    visible: SystemService.ramUsed > 0

    color: theme ? theme.bgBar : "#0A0A0C"
    radius: 14
    border.color: theme ? theme.border : "#26262B"
    border.width: 1
    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8

        // CPU yükü
        Row {
            spacing: 4
            NerdIcon {
                glyph: Icons.cpu
                iconSize: 16
                iconColor: SystemService.cpuLoad > 80 ? (theme ? theme.warn : "#E4E4E8") : (theme ? theme.accentBright : "#E4E4E8")
                theme: theme
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: Math.round(SystemService.cpuLoad) + "%"
                color: SystemService.cpuLoad > 80 ? (theme ? theme.warn : "#E4E4E8") : (theme ? theme.text : "#c2c5c6")
                font.pixelSize: 14; font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }

        // RAM kullanımı
        Row {
            spacing: 4
            NerdIcon {
                glyph: Icons.memory
                iconSize: 16
                iconColor: SystemService.ramUsed > 0.8 ? (theme ? theme.warn : "#E4E4E8") : (theme ? theme.accentBright : "#E4E4E8")
                theme: theme
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: Math.round(SystemService.ramUsed * 100) + "%"
                color: SystemService.ramUsed > 0.8 ? (theme ? theme.warn : "#E4E4E8") : (theme ? theme.text : "#c2c5c6")
                font.pixelSize: 14; font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }

        // Sıcaklık
        Row {
            spacing: 4
            visible: SystemService.temp > 0
            NerdIcon {
                glyph: Icons.thermometer
                iconSize: 16
                iconColor: SystemService.temp > 80 ? (theme ? theme.warn : "#E4E4E8") : (theme ? theme.accentBright : "#E4E4E8")
                theme: theme
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: SystemService.temp + "\u00B0"
                color: SystemService.temp > 80 ? (theme ? theme.warn : "#E4E4E8") : (theme ? theme.text : "#c2c5c6")
                font.pixelSize: 14; font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }
    }
}
