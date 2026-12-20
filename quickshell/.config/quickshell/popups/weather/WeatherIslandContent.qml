// ============================================================
// KOMPAKT HAVA DURUMU — dinamik ada içi yatay panel (560×316)
// Sol: sıcaklık + hava ikonu + açıklama kapsülü + şehir;
//      altında kartsız, serbest güneş/ay döngüsü kavisi
// Sağ: 3 günlük tahmin kartı + ayrı bloklar halinde 3x2 detay kartları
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
            "Kuzey": 0, "Kuzey Kuzeydoğu": 22.5, "Kuzeydoğu": 45, "Doğu Kuzeydoğu": 67.5,
            "Doğu": 90, "Doğu Güneydoğu": 112.5, "Güneydoğu": 135, "Güney Güneydoğu": 157.5,
            "Güney": 180, "Güney Güneybatı": 202.5, "Güneybatı": 225, "Batı Güneybatı": 247.5,
            "Batı": 270, "Batı Kuzeybatı": 292.5, "Kuzeybatı": 315, "Kuzey Kuzeybatı": 337.5,
            "N": 0, "NNE": 22.5, "NE": 45, "ENE": 67.5,
            "E": 90, "ESE": 112.5, "SE": 135, "SSE": 157.5,
            "S": 180, "SSW": 202.5, "SW": 225, "WSW": 247.5,
            "W": 270, "WNW": 292.5, "NW": 315, "NNW": 337.5
        };
        if (map[dirStr] !== undefined) return map[dirStr];
        var u = String(dirStr || "").toUpperCase();
        return map[u] !== undefined ? map[u] : 0;
    }

    function windShort(dirStr) {
        var map = {
            "Kuzey": "K", "Kuzey Kuzeydoğu": "KKD", "Kuzeydoğu": "KD",
            "Doğu Kuzeydoğu": "DKD", "Doğu": "D", "Doğu Güneydoğu": "DGD",
            "Güneydoğu": "GD", "Güney Güneydoğu": "GGD", "Güney": "G",
            "Güney Güneybatı": "GGB", "Güneybatı": "GB", "Batı Güneybatı": "BGB",
            "Batı": "B", "Batı Kuzeybatı": "BKB", "Kuzeybatı": "KB",
            "Kuzey Kuzeybatı": "KKB"
        };
        return map[dirStr] !== undefined ? map[dirStr] : String(dirStr || "");
    }

    implicitWidth: 560
    implicitHeight: 316

    readonly property color _card: theme ? theme.empty : "#141418"
    readonly property color _cardTop: theme ? theme.hover : "#1A1A1F"
    readonly property color _line: theme ? theme.border : "#26262B"
    readonly property color _pill: Qt.rgba(1, 1, 1, 0.08)
    readonly property color _track: Qt.rgba(1, 1, 1, 0.08)
    readonly property color _text: theme ? theme.text : "#D4D4DA"
    readonly property color _bright: theme ? theme.textBright : "#F0F0F4"
    readonly property color _muted: theme ? theme.textMuted : "#8E8E96"
    readonly property color _accent: theme ? theme.accentBright : "#E4E4E8"
    readonly property string _font: theme ? theme.fontFamily : "Inter"
    readonly property string _iconDir: Quickshell.shellDir + "/bar/icons/weather-color/"
    function timeToMinutes(t) {
        var p = String(t || "").split(":")
        if (p.length !== 2) return -1
        return parseInt(p[0]) * 60 + parseInt(p[1])
    }
    function hourlyIcon(iconName, hour) {
        var ic = iconName || "weather-cloudy.svg"
        var sr = timeToMinutes(WeatherService.sunrise24h)
        var ss = timeToMinutes(WeatherService.sunset24h)
        var m = Number(hour) * 60
        var night = sr >= 0 && ss >= 0 && (m < sr || m >= ss)
        if (night) {
            if (ic === "weather-sunny.svg") return "weather-clear-night.svg"
            if (ic === "weather-partly-cloudy.svg") return "weather-partly-cloudy-night.svg"
        }
        return ic
    }
    readonly property string currentIconFile: {
        var ic = WeatherService.icon || "weather-cloudy.svg"
        if (!WeatherService.isDay) {
            if (ic === "weather-sunny.svg") return "weather-clear-night.svg"
            if (ic === "weather-partly-cloudy.svg") return "weather-partly-cloudy-night.svg"
        }
        return ic
    }

    readonly property var hourlyModel: {
        var h = WeatherService.hourly || []
        var arr = []
        var nowIdx = Math.min(7, Math.max(0, Math.floor(new Date().getHours() / 3)))
        for (var i = 0; i < h.length; i++) {
            var isNow = (i === nowIdx)
            arr.push({
                time: isNow ? "Şimdi" : String(h[i].time).substring(0, 2),
                temp: isNow ? String(WeatherService.temp) : String(h[i].temp),
                icon: isNow ? root.currentIconFile : root.hourlyIcon(h[i].icon, Number(h[i].hour)),
                now: isNow
            })
        }
        return arr
    }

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
        anchors.margins: 14
        spacing: 10

        // ================= SOL: ÖZET + AY EVRESİ / DÖNGÜ =================
        ColumnLayout {
            Layout.preferredWidth: 210
            Layout.minimumWidth: 210
            Layout.maximumWidth: 210
            Layout.fillHeight: true
            spacing: 0

            // Sıcaklık + hava ikonu + konum
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: WeatherService.temp + "\u00B0"
                        color: root._bright
                        font.pixelSize: 44
                        font.bold: true
                        font.family: root._font
                    }
                    Image {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 58
                        Layout.preferredHeight: 58
                        source: root._iconDir + root.currentIconFile
                        sourceSize.width: 116
                        sourceSize.height: 116
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }
                    Item { Layout.fillWidth: true }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Text {
                        text: "location_on"
                        font.family: "Material Symbols Outlined"
                        color: root._muted
                        font.pixelSize: 12
                    }
                    Text {
                        Layout.fillWidth: true
                        text: WeatherService.city
                        color: root._muted
                        font.pixelSize: 11
                        font.family: root._font
                        elide: Text.ElideRight
                    }
                }
            }

            Item { Layout.preferredHeight: 12 }

            // Bugünün saatlik tahmini (Şimdi + 3 saatlik dilimler)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 86
                radius: 12
                color: root._card
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: root._cardTop }
                    GradientStop { position: 1.0; color: root._card }
                }
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    spacing: 3

                    Text {
                        text: "SAATLİK TAHMİN"
                        color: root._muted
                        font.pixelSize: 8
                        font.bold: true
                        font.letterSpacing: 0.8
                        font.family: root._font
                    }

                    Flickable {
                        id: hourlyFlick
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        interactive: true
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.HorizontalFlick
                        contentWidth: hourlyRow.width
                        contentHeight: height

                        Row {
                            id: hourlyRow
                            height: hourlyFlick.height
                            spacing: 0

                            Repeater {
                                model: root.hourlyModel

                                Item {
                                    width: 46
                                    height: hourlyRow.height

                                    Rectangle {
                                        visible: modelData.now
                                        anchors.fill: parent
                                        anchors.margins: 1
                                        radius: 8
                                        color: root._pill
                                    }

                                    ColumnLayout {
                                        anchors.fill: parent
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData.time
                                            color: modelData.now ? root._bright : root._muted
                                            font.pixelSize: 10
                                            font.bold: modelData.now
                                            font.family: root._font
                                        }
                                        Image {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 22
                                            source: root._iconDir + modelData.icon
                                            sourceSize.width: 48
                                            sourceSize.height: 48
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData.temp + "\u00B0"
                                            color: modelData.now ? root._bright : root._text
                                            font.pixelSize: 11
                                            font.bold: modelData.now
                                            font.family: root._font
                                        }
                                    }
                                }
                            }

                            // Son öğenin de sola hizalanabilmesi için sağ boşluk
                            Item { width: Math.max(0, hourlyFlick.width - 46); height: 1 }
                        }

                        function scrollToNow() {
                            var idx = 0
                            for (var i = 0; i < root.hourlyModel.length; i++)
                                if (root.hourlyModel[i].now) { idx = i; break }
                            var maxX = Math.max(0, contentWidth - width)
                            contentX = Math.min(maxX, idx * 46)
                        }
                        Component.onCompleted: Qt.callLater(scrollToNow)
                        onWidthChanged: Qt.callLater(scrollToNow)
                        onContentWidthChanged: Qt.callLater(scrollToNow)

                        Connections {
                            target: WeatherService
                            function onHourlyChanged() { Qt.callLater(hourlyFlick.scrollToNow) }
                        }

                        // Fare tekerleği / touchpad ile yatay kaydırma
                        WheelHandler {
                            onWheel: function(event) {
                                var d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
                                var maxX = Math.max(0, hourlyFlick.contentWidth - hourlyFlick.width)
                                hourlyFlick.contentX = Math.max(0, Math.min(maxX, hourlyFlick.contentX - d))
                                event.accepted = true
                            }
                        }
                    }
                }
            }

            Item { Layout.preferredHeight: 8 }

            WeatherSunCycle {
                Layout.fillWidth: true
                theme: root.theme
            }

            Item { Layout.fillHeight: true }
        }

        // ================= SAĞ: TAHMİN + DETAY =================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            // 3 günlük tahmin kartı
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 112
                radius: 12
                color: root._card
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: root._cardTop }
                    GradientStop { position: 1.0; color: root._card }
                }
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    spacing: 4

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
                            font.family: root._font
                        }
                    }

                    Repeater {
                        model: WeatherService.forecast

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            spacing: 6

                            Text {
                                Layout.preferredWidth: 40
                                text: index === 0 ? "Bugün"
                                    : index === 1 ? "Yarın"
                                    : WeatherService.getDayName(modelData.date)
                                color: root._text
                                font.pixelSize: 11
                                font.family: root._font
                                elide: Text.ElideRight
                            }

                            Image {
                                Layout.preferredWidth: 17
                                Layout.preferredHeight: 17
                                source: root._iconDir + (modelData.icon || "weather-cloudy.svg")
                                sourceSize.width: 40
                                sourceSize.height: 40
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            Text {
                                Layout.preferredWidth: 22
                                horizontalAlignment: Text.AlignRight
                                text: modelData.min + "\u00B0"
                                color: root._muted
                                font.pixelSize: 11
                                font.family: root._font
                            }

                            Rectangle {
                                id: rangeTrack
                                Layout.fillWidth: true
                                height: 3
                                radius: 1.5
                                color: root._track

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
                                    color: root._accent
                                }
                            }

                            Text {
                                Layout.preferredWidth: 22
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

            // 3x2 ayrı detay blokları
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
                    property string pillText: ""
                    property real barProgress: -1
                    property color barColor: root._accent
                    property bool compass: false
                    property real compassAngle: 0
                    property string compassLabel: ""

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: 72
                    radius: 10
                    color: root._card
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: root._cardTop }
                        GradientStop { position: 1.0; color: root._card }
                    }
                    border.color: root._line
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 2

                        // 1) başlık
                        RowLayout {
                            spacing: 4
                            Text {
                                text: icon
                                font.family: "Material Symbols Outlined"
                                color: root._accent
                                font.pixelSize: 11
                            }
                            Text {
                                text: label
                                color: root._muted
                                font.pixelSize: 8
                                font.bold: true
                                font.letterSpacing: 0.5
                                font.family: root._font
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        Item { Layout.fillHeight: true }

                        // 2) değer (+ birim / kapsül / pusula)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: value
                                color: root._bright
                                font.pixelSize: 16
                                font.bold: true
                                font.family: root._font
                            }
                            Text {
                                visible: unit !== ""
                                text: unit
                                color: root._muted
                                font.pixelSize: 9
                                font.family: root._font
                                Layout.alignment: Qt.AlignBottom
                                Layout.bottomMargin: 2
                            }
                            Rectangle {
                                visible: pillText !== ""
                                Layout.leftMargin: 2
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: levelText.implicitWidth + 12
                                implicitHeight: 15
                                radius: 7.5
                                color: root._pill
                                Text {
                                    id: levelText
                                    anchors.centerIn: parent
                                    text: pillText
                                    color: root._text
                                    font.pixelSize: 8
                                    font.family: root._font
                                }
                            }
                            Item { Layout.fillWidth: true }
                            RowLayout {
                                visible: compass
                                spacing: 2
                                Layout.alignment: Qt.AlignVCenter

                                Item {
                                    Layout.preferredWidth: 15
                                    Layout.preferredHeight: 15
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7.5
                                        color: "transparent"
                                        border.color: root._line
                                        border.width: 1
                                    }
                                    Text {
                                        text: "navigation"
                                        anchors.centerIn: parent
                                        font.family: "Material Symbols Outlined"
                                        color: root._accent
                                        font.pixelSize: 9
                                        rotation: compassAngle
                                    }
                                }
                                Text {
                                    text: compassLabel
                                    color: root._muted
                                    font.pixelSize: 8
                                    font.family: root._font
                                }
                            }
                        }

                        // 3) ince bar
                        Rectangle {
                            visible: barProgress >= 0
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            implicitHeight: 3
                            radius: 1.5
                            color: root._track

                            Rectangle {
                                width: parent.width * Math.max(0, Math.min(1, barProgress / 100))
                                height: parent.height
                                radius: parent.radius
                                color: barColor
                            }
                        }

                        Item {
                            visible: barProgress < 0
                            Layout.fillHeight: true
                        }
                    }
                }

                Detail {
                    icon: "thermostat"
                    label: "HİSSEDİLEN"
                    value: WeatherService.feelsLikeFormatted
                }
                Detail {
                    icon: "wb_sunny"
                    label: "UV"
                    value: WeatherService.uvIndex
                    pillText: WeatherService.uvLevel
                }
                Detail {
                    icon: "air"
                    label: "RÜZGAR"
                    value: WeatherService.windSpeed
                    unit: "km/s"
                    compass: true
                    compassAngle: (root.windAngle(WeatherService.windDir) + 180) % 360
                    compassLabel: root.windShort(WeatherService.windDir)
                }
                Detail {
                    icon: "water_drop"
                    label: "NEM"
                    value: "%" + WeatherService.humidity
                    barProgress: parseInt(WeatherService.humidity) || 0
                }
                Detail {
                    icon: "visibility"
                    label: "GÖRÜŞ"
                    value: WeatherService.visibility
                    unit: "km"
                    barProgress: Math.min(100, (parseFloat(WeatherService.visibility) || 0) / 20 * 100)
                }
                Detail {
                    icon: "rainy"
                    label: "YAĞIŞ"
                    value: WeatherService.rainChanceFormatted
                    barProgress: parseInt(WeatherService.rainChance) || 0
                }
            }
        }
    }
}
