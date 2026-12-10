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

    implicitWidth: 620
    implicitHeight: 360

    readonly property color _card: Qt.rgba(1, 1, 1, 0.045)
    readonly property color _line: theme ? theme.border : "#2a2a2a"
    readonly property color _text: theme ? theme.text : "#e6e6e6"
    readonly property color _bright: theme ? theme.textBright : "#ffffff"
    readonly property color _muted: theme ? theme.textMuted : "#9a9a9a"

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

                    RowLayout {
                        spacing: 4
                        Text {
                            text: "wb_twilight"
                            font.family: "Material Symbols Outlined"
                            color: root._muted
                            font.pixelSize: 11
                        }
                        Text {
                            text: "GÜNEŞ DÖNGÜSÜ"
                            color: root._muted
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 0.8
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                        }
                    }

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
                                Layout.fillWidth: true
                                height: 3
                                radius: 1.5
                                color: Qt.rgba(1, 1, 1, 0.08)

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width * 0.6
                                    height: 3
                                    radius: 1.5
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

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: 78
                    radius: 10
                    color: root._card
                    border.color: root._line
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 1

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
                            }
                            Item { Layout.fillWidth: true }
                        }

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
                }
                Detail {
                    icon: "air"
                    label: "RÜZGAR"
                    value: WeatherService.windSpeed
                    unit: "km/s"
                    desc: WeatherService.windDir
                }
                Detail {
                    icon: "water_drop"
                    label: "NEM"
                    value: "%" + WeatherService.humidity
                    desc: WeatherService.humidityDesc
                }
                Detail {
                    icon: "visibility"
                    label: "GÖRÜŞ"
                    value: WeatherService.visibility
                    unit: "km"
                    desc: WeatherService.visibilityDesc
                }
                Detail {
                    icon: "rainy"
                    label: "YAĞIŞ"
                    value: WeatherService.rainChanceFormatted
                    desc: WeatherService.rainDesc
                }
            }
        }
    }
}
