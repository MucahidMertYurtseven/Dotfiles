// ============================================================
// HAVA DURUMU — dinamik ada içi kompakt bento panel (620×360)
// Sade monokrom tasarım: kartlar #141418, kenarlık #26262B,
// vurgu #E4E4E8. Tüm veriler korunur; süslü göstergeler kaldırıldı.
// Sol: özet + güneş döngüsü + ay evresi
// Sağ: 3 günlük tahmin + 6 metrik kartı
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null

    implicitWidth: 560
    implicitHeight: 316

    readonly property color _card: theme ? theme.empty : "#141418"
    readonly property color _line: theme ? theme.border : "#26262B"
    readonly property color _track: theme ? theme.hover : "#1F1F24"
    readonly property color _text: theme ? theme.text : "#D4D4DA"
    readonly property color _bright: theme ? theme.accentBright : "#E4E4E8"
    readonly property color _muted: theme ? theme.textMuted : "#9A9AA2"
    readonly property string _font: theme ? theme.fontFamily : "Inter"
    readonly property string _icons: Quickshell.shellDir + "/bar/icons/weather/"

    readonly property real forecastMin: {
        var f = WeatherService.forecast || []
        if (f.length === 0) return 0
        var m = 999
        for (var i = 0; i < f.length; i++) m = Math.min(m, Number(f[i].min))
        return m
    }
    readonly property real forecastMax: {
        var f = WeatherService.forecast || []
        if (f.length === 0) return 1
        var m = -999
        for (var i = 0; i < f.length; i++) m = Math.max(m, Number(f[i].max))
        return m
    }
    readonly property real skyProgress: WeatherService.isDay
        ? Math.max(0, Math.min(1, WeatherService.sunProgress))
        : Math.max(0, Math.min(1, WeatherService.nightProgress))
    readonly property string skyLeft: WeatherService.isDay
        ? WeatherService.sunrise24h : WeatherService.sunset24h
    readonly property string skyRight: WeatherService.isDay
        ? WeatherService.sunset24h : WeatherService.sunrise24h

    RowLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // ================= SOL SÜTUN =================
        ColumnLayout {
            Layout.preferredWidth: 196
            Layout.minimumWidth: 196
            Layout.maximumWidth: 196
            Layout.fillHeight: true
            spacing: 10

            // Özet kartı
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 118
                radius: 12
                color: root._card
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: WeatherService.city
                        color: root._bright
                        font.pixelSize: 18
                        font.bold: true
                        font.family: root._font
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: WeatherService.temp + "\u00B0"
                            color: root._bright
                            font.pixelSize: 50
                            font.bold: true
                            font.family: root._font
                            Layout.alignment: Qt.AlignVCenter
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Layout.alignment: Qt.AlignVCenter

                            RowLayout {
                                spacing: 5
                                ColorizedIcon {
                                    source: root._icons + WeatherService.icon
                                    iconSize: 18
                                    iconColor: root._bright
                                    Layout.alignment: Qt.AlignVCenter
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: WeatherService.desc
                                    color: root._text
                                    font.pixelSize: 12
                                    font.bold: true
                                    font.family: root._font
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: WeatherService.forecastMinMax
                                color: root._muted
                                font.pixelSize: 11
                                font.family: root._font
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            // Güneş / gece döngüsü — sade yatay ilerleme
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 80
                radius: 12
                color: root._card
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 4

                    Text {
                        text: WeatherService.isDay ? "GÜNEŞ" : "GECE"
                        color: root._muted
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.6
                        font.family: root._font
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 14

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 3
                            radius: 1.5
                            color: root._track
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width * root.skyProgress
                            height: 3
                            radius: 1.5
                            color: root._bright
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width,
                                parent.width * root.skyProgress - width / 2))
                            width: 9
                            height: 9
                            radius: 4.5
                            color: root._bright
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: root.skyLeft
                            color: root._muted
                            font.pixelSize: 10
                            font.family: root._font
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root.skyRight
                            color: root._muted
                            font.pixelSize: 10
                            font.family: root._font
                        }
                    }
                }
            }

            // Ay evresi
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: root._card
                border.color: root._line
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    Image {
                        source: Quickshell.shellDir + "/bar/images/moon/" + WeatherService.moonPhaseImage
                        sourceSize.width: 80
                        sourceSize.height: 80
                        fillMode: Image.PreserveAspectFit
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        Layout.alignment: Qt.AlignVCenter
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            text: "AY EVRESİ"
                            color: root._muted
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 0.6
                            font.family: root._font
                        }
                        Text {
                            Layout.fillWidth: true
                            text: WeatherService.moonPhaseTR
                            color: root._bright
                            font.pixelSize: 13
                            font.bold: true
                            font.family: root._font
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "aydınlık %" + WeatherService.moonIllum
                            color: root._muted
                            font.pixelSize: 10
                            font.family: root._font
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }

        // ================= SAĞ SÜTUN =================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // 3 günlük tahmin
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 112
                radius: 12
                color: root._card
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 5

                    Text {
                        text: "3 GÜNLÜK TAHMİN"
                        color: root._muted
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.6
                        font.family: root._font
                    }

                    Repeater {
                        model: WeatherService.forecast

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.preferredWidth: 46
                                text: index === 0 ? "Bugün"
                                    : index === 1 ? "Yarın"
                                    : WeatherService.getDayName(modelData.date)
                                color: root._text
                                font.pixelSize: 11
                                font.family: root._font
                                elide: Text.ElideRight
                            }

                            ColorizedIcon {
                                source: root._icons + (modelData.icon || "weather-cloudy.svg")
                                iconSize: 16
                                iconColor: root._bright
                            }

                            Text {
                                Layout.preferredWidth: 24
                                horizontalAlignment: Text.AlignRight
                                text: modelData.min + "\u00B0"
                                color: root._muted
                                font.pixelSize: 11
                                font.family: root._font
                            }

                            Rectangle {
                                id: rangeTrack
                                Layout.fillWidth: true
                                height: 4
                                radius: 2
                                color: root._track

                                Rectangle {
                                    readonly property real span: Math.max(1, root.forecastMax - root.forecastMin)
                                    readonly property real lo: (Number(modelData.min) - root.forecastMin) / span
                                    readonly property real hi: (Number(modelData.max) - root.forecastMin) / span

                                    x: Math.max(0, Math.min(rangeTrack.width, rangeTrack.width * lo))
                                    width: Math.max(4, Math.min(rangeTrack.width - x,
                                        rangeTrack.width * Math.max(0.04, hi - lo)))
                                    height: parent.height
                                    radius: parent.radius
                                    color: root._bright
                                }
                            }

                            Text {
                                Layout.preferredWidth: 24
                                horizontalAlignment: Text.AlignRight
                                text: modelData.max + "\u00B0"
                                color: root._bright
                                font.pixelSize: 11
                                font.bold: true
                                font.family: root._font
                            }
                        }
                    }
                }
            }

            // 6 metrik kartı (3×2)
            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 3
                columnSpacing: 8
                rowSpacing: 8

                WeatherMetric {
                    theme: root.theme
                    label: "HİSSEDİLEN"
                    value: WeatherService.feelsLikeFormatted
                }
                WeatherMetric {
                    theme: root.theme
                    label: "UV"
                    value: WeatherService.uvIndex
                    unit: WeatherService.uvLevel
                }
                WeatherMetric {
                    theme: root.theme
                    label: "RÜZGAR"
                    value: WeatherService.windSpeed
                    unit: "km/s"
                    sub: WeatherService.windDir
                }
                WeatherMetric {
                    theme: root.theme
                    label: "NEM"
                    value: "%" + WeatherService.humidity
                    sub: WeatherService.dewPointFormatted
                }
                WeatherMetric {
                    theme: root.theme
                    label: "GÖRÜŞ"
                    value: WeatherService.visibility
                    unit: "km"
                }
                WeatherMetric {
                    theme: root.theme
                    label: "YAĞIŞ"
                    value: WeatherService.rainChanceFormatted
                    sub: WeatherService.rainLevel
                }
            }
        }
    }
}
