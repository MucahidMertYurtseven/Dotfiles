// ============================================================
// KOMPAKT HAVA DURUMU — dinamik ada içi yatay panel
// Sol: şehir, sıcaklık, ay evresi, güneş döngüsü
// Sağ: alt alta 3 günlük tahmin + açıklamalı 6 detay kartı
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services

Item {
    id: root
    property Item theme: null

    function windAngle(dirStr) {
        var map = {
            "Kuzey": 0, "Kuzeydoğu": 45, "Doğu": 90, "Güneydoğu": 135,
            "Güney": 180, "Güneybatı": 225, "Batı": 270, "Kuzeybatı": 315,
            "N": 0, "NE": 45, "E": 90, "SE": 135, "S": 180, "SW": 225, "W": 270, "NW": 315
        };
        return map[dirStr] !== undefined ? map[dirStr] : 0;
    }

    implicitWidth: 620
    implicitHeight: 360

    readonly property color _card: Qt.rgba(1, 1, 1, 0.045)
    readonly property color _line: theme ? theme.border : "#2a2a2a"
    readonly property color _text: theme ? theme.text : "#e6e6e6"
    readonly property color _bright: theme ? theme.textBright : "#ffffff"
    readonly property color _muted: theme ? theme.textMuted : "#9a9a9a"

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

    RowLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 14

        // ================= SOL: ÖZET + AY + GÜNEŞ =================
        ColumnLayout {
            Layout.preferredWidth: 230
            Layout.minimumWidth: 230
            Layout.maximumWidth: 230
            Layout.fillHeight: true
            spacing: 10

            // Şehir + sıcaklık
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: WeatherService.city
                    color: root._bright
                    font.pixelSize: 18
                    font.bold: true
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                RowLayout {
                    spacing: 8

                    Text {
                        text: WeatherService.temp + "\u00B0"
                        color: root._bright
                        font.pixelSize: 44
                        font.bold: true
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                    }

                    ColumnLayout {
                        spacing: 0
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            text: WeatherService.desc
                            color: root._text
                            font.pixelSize: 12
                            font.bold: true
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                            elide: Text.ElideRight
                            Layout.maximumWidth: 110
                        }
                        Text {
                            text: WeatherService.forecastMinMax
                            color: root._muted
                            font.pixelSize: 10
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                        }
                    }
                }
            }

            // Ay evresi — başlık üstte, altında büyük ay görseli
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 104
                radius: 11
                color: root._card
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 1

                    Text {
                        text: "AY EVRESİ"
                        color: root._muted
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.8
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 10

                        Item {
                            Layout.preferredWidth: 58
                            Layout.preferredHeight: 58
                            Layout.alignment: Qt.AlignVCenter

                            Rectangle {
                                anchors.centerIn: parent
                                width: 56; height: 56; radius: 28
                                color: Qt.rgba(1, 1, 1, 0.045)
                            }
                            Image {
                                anchors.centerIn: parent
                                source: Quickshell.shellDir + "/bar/images/moon/" + WeatherService.moonPhaseImage
                                sourceSize.width: 96
                                sourceSize.height: 96
                                fillMode: Image.PreserveAspectFit
                                width: 50; height: 50
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: WeatherService.moonPhaseTR
                                color: root._text
                                font.pixelSize: 13
                                font.bold: true
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "aydınlık %" + WeatherService.moonIllum
                                color: root._muted
                                font.pixelSize: 11
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                            }
                        }
                    }
                }
            }

            // Güneş döngüsü — ay kartıyla aynı çerçeve/yükseklik
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 104
                radius: 11
                color: root._card
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 0

                    WeatherSunCycle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        theme: root.theme
                    }
                }
            }

        }

        // ================= SAĞ: TAHMİN + DETAY =================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 330
            spacing: 8

            // Alt alta 3 günlük tahmin
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 110
                radius: 11
                color: root._card
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 3

                    RowLayout {
                        spacing: 4
                        Text {
                            text: "calendar_month"
                            font.family: "Material Symbols Outlined"
                            color: root._muted
                            font.pixelSize: 11
                        }
                        Text {
                            text: "3 GÜNLÜK TAHMİN"
                            color: root._muted
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 0.8
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                        }
                    }

                    Repeater {
                        model: WeatherService.forecast

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5

                            Text {
                                Layout.preferredWidth: 46
                                text: index === 0 ? "Bugün"
                                    : index === 1 ? "Yarın"
                                    : WeatherService.getDayName(modelData.date)
                                color: root._text
                                font.pixelSize: 11
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                            }

                            Text {
                                text: modelData.materialIcon || "cloud"
                                font.family: "Material Symbols Outlined"
                                color: root.theme ? root.theme.active : "#ffffff"
                                font.pixelSize: 16
                            }

                            Text {
                                Layout.preferredWidth: 26
                                horizontalAlignment: Text.AlignRight
                                text: modelData.min + "\u00B0"
                                color: root._muted
                                font.pixelSize: 11
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                            }

                            Rectangle {
                                id: rangeTrack
                                Layout.fillWidth: true
                                height: 4
                                radius: 2
                                color: Qt.rgba(1, 1, 1, 0.10)

                                // Günün min–max aralığı; tüm 3 güne göre ölçekli.
                                Rectangle {
                                    readonly property real span: Math.max(1, root.forecastMax - root.forecastMin)
                                    readonly property real lo: (Number(modelData.min) - root.forecastMin) / span
                                    readonly property real hi: (Number(modelData.max) - root.forecastMin) / span

                                    x: Math.max(0, Math.min(rangeTrack.width, rangeTrack.width * lo))
                                    width: Math.max(4, Math.min(rangeTrack.width - x,
                                        rangeTrack.width * Math.max(0.04, hi - lo)))
                                    height: parent.height
                                    radius: parent.radius
                                    color: root.theme ? root.theme.active : "#ffffff"
                                }
                            }

                            Text {
                                Layout.preferredWidth: 26
                                horizontalAlignment: Text.AlignRight
                                text: modelData.max + "\u00B0"
                                color: root._bright
                                font.pixelSize: 11
                                font.bold: true
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                            }
                        }
                    }
                }
            }

            // Açıklamalı kare detay kartları (3x2)
            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 3
                columnSpacing: 8
                rowSpacing: 8

                component Detail: Rectangle {
                    property string icon: ""
                    property string label: ""
                    property string value: ""
                    property string unit: ""
                    property string desc: ""
                    property real barProgress: -1
                    property color barColor: root.theme ? root.theme.green : "#7ee2a8"
                    property bool compass: false
                    property real compassAngle: 0
                    property string compassLabel: ""

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: 96
                    radius: 10
                    color: root._card
                    border.color: root._line
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 0

                        // 1) başlık
                        RowLayout {
                            spacing: 4
                            Text {
                                text: icon
                                font.family: "Material Symbols Outlined"
                                color: root._muted
                                font.pixelSize: 11
                            }
                            Text {
                                text: label
                                color: root._muted
                                font.pixelSize: 8
                                font.bold: true
                                font.letterSpacing: 0.5
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        // 2) değer
                        RowLayout {
                            spacing: 3
                            Text {
                                text: value
                                color: root._bright
                                font.pixelSize: 16
                                font.bold: true
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                            }
                            Text {
                                visible: unit !== ""
                                text: unit
                                color: root._muted
                                font.pixelSize: 9
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                                Layout.alignment: Qt.AlignBottom
                                Layout.bottomMargin: 2
                            }
                            Item { Layout.fillWidth: true }
                        }

                        // 3) ortak görsel alan: bar veya pusula
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22

                            RowLayout {
                                anchors.fill: parent
                                visible: compass
                                spacing: 5

                                Item {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 11
                                        color: "transparent"
                                        border.color: root._line
                                        border.width: 1
                                    }
                                    Text {
                                        text: "N"
                                        anchors.top: parent.top
                                        anchors.topMargin: 1
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        color: root._muted
                                        font.pixelSize: 5
                                    }
                                    Text {
                                        text: "navigation"
                                        anchors.centerIn: parent
                                        font.family: "Material Symbols Outlined"
                                        color: root.theme ? root.theme.active : "#ffffff"
                                        font.pixelSize: 13
                                        rotation: compassAngle + 180
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: compassLabel
                                    color: root._muted
                                    font.pixelSize: 9
                                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                                    elide: Text.ElideRight
                                }
                            }

                            Rectangle {
                                visible: barProgress >= 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 4
                                radius: 2
                                color: Qt.rgba(1, 1, 1, 0.08)

                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, barProgress / 100))
                                    height: parent.height
                                    radius: parent.radius
                                    color: barColor
                                }
                            }
                        }

                        // 4) açıklama (altta hizalı)
                        Text {
                            visible: desc !== ""
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            text: desc
                            color: root._muted
                            font.pixelSize: 9
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignBottom
                        }
                    }
                }

                Detail {
                    icon: "thermostat"
                    label: "HİSSEDİLEN"
                    value: WeatherService.feelsLikeFormatted
                    desc: WeatherService.feelsLikeDesc
                }
                Detail {
                    icon: "wb_sunny"
                    label: "UV"
                    value: WeatherService.uvIndex
                    unit: WeatherService.uvLevel
                    desc: WeatherService.uvDesc
                    barProgress: Math.min(100, (parseInt(WeatherService.uvIndex) || 0) / 11 * 100)
                    barColor: (parseInt(WeatherService.uvIndex) || 0) > 5
                        ? (root.theme ? root.theme.warn : "#ff9aa2")
                        : (root.theme ? root.theme.green : "#7ee2a8")
                }
                Detail {
                    icon: "air"
                    label: "RÜZGAR"
                    value: WeatherService.windSpeed
                    unit: "km/s"
                    desc: WeatherService.windDir
                    compass: true
                    compassAngle: root.windAngle(WeatherService.windDir)
                }
                Detail {
                    icon: "water_drop"
                    label: "NEM"
                    value: "%" + WeatherService.humidity
                    desc: WeatherService.humidityDesc
                    barProgress: parseInt(WeatherService.humidity) || 0
                    barColor: root.theme ? root.theme.active : "#ffffff"
                }
                Detail {
                    icon: "visibility"
                    label: "GÖRÜŞ"
                    value: WeatherService.visibility
                    unit: "km"
                    desc: WeatherService.visibilityDesc
                    barProgress: Math.min(100, (parseFloat(WeatherService.visibility) || 0) / 20 * 100)
                    barColor: root.theme ? root.theme.active : "#ffffff"
                }
                Detail {
                    icon: "rainy"
                    label: "YAĞIŞ"
                    value: WeatherService.rainChanceFormatted
                    desc: WeatherService.rainDesc
                    barProgress: parseInt(WeatherService.rainChance) || 0
                    barColor: "#60a5fa"
                }
            }
        }
    }
}
