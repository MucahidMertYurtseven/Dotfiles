import QtQuick
import QtQuick.Layouts
import qs.services

// Yatay güneş/ay döngüsü — ay evresi kartının altında ince çizgi + parlayan nokta.
Item {
    id: root
    property Item theme: null

    Layout.fillWidth: true
    Layout.preferredHeight: 34

    readonly property color _text: theme ? theme.text : "#D4D4DA"
    readonly property color _muted: theme ? theme.textMuted : "#8E8E96"
    readonly property color _bright: theme ? theme.textBright : "#F0F0F4"
    readonly property string _font: theme ? theme.fontFamily : "Inter"
    readonly property real prog: {
        var p = WeatherService.isDay ? WeatherService.sunProgress : WeatherService.nightProgress;
        return Math.max(0, Math.min(1, p))
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 3

        // İnce çizgi + gezegen noktası
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 14
            spacing: 6

            Text {
                text: WeatherService.isDay ? "wb_sunny" : "dark_mode"
                font.family: "Material Symbols Outlined"
                color: root._muted
                font.pixelSize: 10
            }

            Item {
                id: trackArea
                Layout.fillWidth: true
                Layout.fillHeight: true

                Rectangle {
                    id: track
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 2
                    radius: 1
                    color: Qt.rgba(1, 1, 1, 0.10)
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: track.width * root.prog
                    height: 2
                    radius: 1
                    color: Qt.rgba(1, 1, 1, 0.55)
                }

                Rectangle {
                    id: knob
                    width: 8
                    height: 8
                    radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(track.width - width,
                        root.prog * track.width - width / 2))
                    color: root._bright

                    Rectangle {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        radius: 8
                        color: parent.color
                        opacity: 0.18
                        z: -1
                    }
                }
            }

            Text {
                text: WeatherService.isDay ? "dark_mode" : "wb_sunny"
                font.family: "Material Symbols Outlined"
                color: root._muted
                font.pixelSize: 10
            }
        }

        // Gün batımı / gün doğumu saatleri
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: WeatherService.isDay ? WeatherService.sunrise24h : WeatherService.sunset24h
                color: root._muted
                font.pixelSize: 9
                font.family: root._font
            }
            Item { Layout.fillWidth: true }
            Text {
                text: WeatherService.isDay ? WeatherService.sunset24h : WeatherService.sunrise24h
                color: root._muted
                font.pixelSize: 9
                font.family: root._font
            }
        }
    }
}
