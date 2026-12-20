// ============================================================
// KOMPAKT HAVA DURUMU — dinamik ada içi yatay panel (560×316)
// Apple Weather sadeliğinde, Hyprland widget'ına uygun kompakt düzen:
// Sol:  ortalanmış sıcaklık + büyük hava ikonu + şehir,
//       altta zarif güneş/ay kavisi (kartsız).
// Sağ:  saatlik tahmin, 3 günlük tahmin ve 3 kilit detay bloğu.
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

    function timeToMinutes(t) {
        var p = String(t || "").split(":")
        if (p.length !== 2) return -1
        return parseInt(p[0]) * 60 + parseInt(p[1])
    }

    function hourlyIcon(iconName, hour, isDayVal) {
        var ic = iconName || "weather-cloudy.svg"
        var day
        if (isDayVal === undefined || isDayVal === null) {
            var sr = timeToMinutes(WeatherService.sunrise24h)
            var ss = timeToMinutes(WeatherService.sunset24h)
            var m = Number(hour) * 60
            day = !(sr >= 0 && ss >= 0 && (m < sr || m >= ss))
        } else {
            day = !!isDayVal
        }
        if (!day) {
            if (ic === "weather-sunny.svg") return "weather-clear-night.svg"
            if (ic === "weather-partly-cloudy.svg") return "weather-partly-cloudy-night.svg"
        }
        return ic
    }

    implicitWidth: 560
    implicitHeight: 316

    readonly property color _card: theme ? theme.empty : "#141418"
    readonly property color _cardTop: theme ? theme.hover : "#1A1A1F"
    readonly property color _edge: Qt.rgba(1, 1, 1, 0.07)
    readonly property color _pill: Qt.rgba(1, 1, 1, 0.09)
    readonly property color _track: Qt.rgba(1, 1, 1, 0.09)
    readonly property color _hair: Qt.rgba(1, 1, 1, 0.08)
    readonly property color _text: theme ? theme.text : "#D4D4DA"
    readonly property color _bright: theme ? theme.textBright : "#F0F0F4"
    readonly property color _muted: theme ? theme.textMuted : "#8E8E96"
    readonly property color _accent: theme ? theme.accentBright : "#E4E4E8"
    readonly property string _font: theme ? theme.fontFamily : "Inter"
    readonly property string _iconDir: Quickshell.shellDir + "/bar/icons/weather-color/"
    readonly property real hourItemW: 56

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
        if (h.length === 0) return arr
        var cur = new Date().getHours()
        var nowIdx = 0
        for (var k = 0; k < h.length; k++) {
            var hk = Number(h[k].hour)
            if (hk <= cur) nowIdx = k
            if (hk === cur) { nowIdx = k; break }
        }
        for (var i = 0; i < h.length; i++) {
            var isNow = (i === nowIdx)
            arr.push({
                time: isNow ? "Şimdi" : String(h[i].time).substring(0, 2),
                temp: isNow ? String(WeatherService.temp) : String(h[i].temp),
                icon: isNow ? root.currentIconFile : root.hourlyIcon(h[i].icon, Number(h[i].hour), h[i].isDay),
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

        // ================= SOL: GÜNCEL DURUM + DÖNGÜ =================
        ColumnLayout {
            Layout.preferredWidth: 190
            Layout.minimumWidth: 190
            Layout.maximumWidth: 190
            Layout.fillHeight: true
            spacing: 8

            // Sıcaklık + hava ikonu + şehir kartı
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 150
                radius: 14
                color: root._card
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: root._cardTop }
                    GradientStop { position: 1.0; color: root._card }
                }
                border.color: root._edge
                border.width: 1

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 5

                        Text {
                            text: WeatherService.temp + "\u00B0"
                            color: root._bright
                            font.pixelSize: 50
                            font.bold: true
                            font.family: root._font
                        }
                        Image {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: 74
                            Layout.preferredHeight: 74
                            source: root._iconDir + root.currentIconFile
                            sourceSize.width: 148
                            sourceSize.height: 148
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 3

                        Text {
                            text: "location_on"
                            font.family: "Material Symbols Outlined"
                            color: root._muted
                            font.pixelSize: 13
                        }
                        Text {
                            text: WeatherService.city
                            color: root._text
                            font.pixelSize: 12
                            font.family: root._font
                        }
                    }
                }
            }

            // Güneş/ay kavisi kartı
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: root._card
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: root._cardTop }
                    GradientStop { position: 1.0; color: root._card }
                }
                border.color: root._edge
                border.width: 1

                WeatherSunCycle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    height: 84
                    theme: root.theme
                }
            }
        }

        // ================= SAĞ: SAATLİK + 3 GÜN + DETAY =================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // Yatay kaydırmalı saatlik tahmin (kartsız)
            Rectangle {
                visible: root.hourlyModel.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: 88
                radius: 14
                color: root._card
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: root._cardTop }
                    GradientStop { position: 1.0; color: root._card }
                }
                border.color: root._edge
                border.width: 1

                Item {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    anchors.topMargin: 5
                    anchors.bottomMargin: 5

                    Flickable {
                        id: hourlyFlick
                        anchors.fill: parent
                        clip: true
                        interactive: false
                        boundsBehavior: Flickable.StopAtBounds
                        contentWidth: hourlyRow.width
                        contentHeight: height

                        Row {
                            id: hourlyRow
                            height: hourlyFlick.height
                            spacing: 0

                            Repeater {
                                model: root.hourlyModel

                                Item {
                                    width: root.hourItemW
                                    height: hourlyRow.height

                                    Rectangle {
                                        visible: modelData.now
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        radius: 10
                                        color: root._pill
                                    }

                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        width: parent.width
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData.time
                                            color: modelData.now ? root._bright : root._muted
                                            font.pixelSize: 11
                                            font.bold: modelData.now
                                            font.family: root._font
                                        }
                                        Image {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredWidth: 26
                                            Layout.preferredHeight: 26
                                            source: root._iconDir + modelData.icon
                                            sourceSize.width: 68
                                            sourceSize.height: 68
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData.temp + "\u00B0"
                                            color: modelData.now ? root._bright : root._text
                                            font.pixelSize: 12
                                            font.bold: modelData.now
                                            font.family: root._font
                                        }
                                    }
                                }
                            }

                        }

                        function scrollToNow() {
                            if (wheelAnim.running) wheelAnim.stop()
                            var idx = 0
                            for (var i = 0; i < root.hourlyModel.length; i++)
                                if (root.hourlyModel[i].now) { idx = i; break }
                            var maxX = Math.max(0, contentWidth - width)
                            contentX = Math.min(maxX, Math.max(0, idx * root.hourItemW))
                        }
                        Component.onCompleted: Qt.callLater(scrollToNow)
                        onWidthChanged: Qt.callLater(scrollToNow)
                        onContentWidthChanged: Qt.callLater(scrollToNow)

                        Connections {
                            target: WeatherService
                            function onHourlyChanged() { Qt.callLater(hourlyFlick.scrollToNow) }
                        }
                    }

                    NumberAnimation {
                        id: wheelAnim
                        target: hourlyFlick
                        property: "contentX"
                        duration: 300
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.06
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                        property real pressX: 0
                        property real pressContentX: 0

                        onPressed: function(mouse) {
                            if (wheelAnim.running) wheelAnim.stop()
                            pressX = mouse.x
                            pressContentX = hourlyFlick.contentX
                        }
                        onPositionChanged: function(mouse) {
                            if (!pressed) return
                            var maxX = Math.max(0, hourlyFlick.contentWidth - hourlyFlick.width)
                            hourlyFlick.contentX = Math.max(0, Math.min(maxX,
                                pressContentX - (mouse.x - pressX)))
                        }
                        onWheel: function(wheel) {
                            var d = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x
                            if (d === 0) return
                            var step = Math.abs(d) >= 90 ? -Math.sign(d) * root.hourItemW : -d * 0.65
                            var base = wheelAnim.running ? wheelAnim.to : hourlyFlick.contentX
                            var maxX = Math.max(0, hourlyFlick.contentWidth - hourlyFlick.width)
                            var target = Math.max(0, Math.min(maxX, base + step))
                            wheelAnim.stop()
                            wheelAnim.from = hourlyFlick.contentX
                            wheelAnim.to = target
                            wheelAnim.start()
                            wheel.accepted = true
                        }
                    }
                }
            }

            // 3 günlük tahmin bloğu
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 108
                radius: 14
                color: root._card
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: root._cardTop }
                    GradientStop { position: 1.0; color: root._card }
                }
                border.color: root._edge
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.topMargin: 9
                    anchors.bottomMargin: 9
                    spacing: 3

                    RowLayout {
                        spacing: 4
                        Text {
                            text: "calendar_month"
                            font.family: "Material Symbols Outlined"
                            color: root._muted
                            font.pixelSize: 12
                        }
                        Text {
                            text: "3 GÜNLÜK TAHMİN"
                            color: root._muted
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 0.7
                            font.family: root._font
                        }
                    }

                    Repeater {
                        model: WeatherService.forecast

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8

                            Text {
                                Layout.preferredWidth: 44
                                text: index === 0 ? "Bugün"
                                    : index === 1 ? "Yarın"
                                    : WeatherService.getDayName(modelData.date)
                                color: root._text
                                font.pixelSize: 12
                                font.family: root._font
                                elide: Text.ElideRight
                            }

                            Image {
                                Layout.preferredWidth: 19
                                Layout.preferredHeight: 19
                                source: root._iconDir + (modelData.icon || "weather-cloudy.svg")
                                sourceSize.width: 56
                                sourceSize.height: 56
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            Text {
                                Layout.preferredWidth: 26
                                horizontalAlignment: Text.AlignRight
                                text: modelData.min + "\u00B0"
                                color: root._muted
                                font.pixelSize: 12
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
                                    color: root._accent
                                }
                            }

                            Text {
                                Layout.preferredWidth: 26
                                horizontalAlignment: Text.AlignRight
                                text: modelData.max + "\u00B0"
                                color: root._bright
                                font.pixelSize: 12
                                font.bold: true
                                font.family: root._font
                            }
                        }
                    }
                }
            }


            // 3 kilit detay bloğu (tek satır)
            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 3
                columnSpacing: 8

                component Detail: Rectangle {
                    property string icon: ""
                    property string label: ""
                    property string value: ""
                    property string unit: ""
                    property real barProgress: -1
                    property bool compass: false
                    property real compassAngle: 0
                    property string compassLabel: ""

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: 60
                    radius: 12
                    color: root._card
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: root._cardTop }
                        GradientStop { position: 1.0; color: root._card }
                    }
                    border.color: root._edge
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        anchors.topMargin: 7
                        anchors.bottomMargin: 7
                        spacing: 2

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
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: 0.4
                                font.family: root._font
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            Text {
                                text: value
                                color: root._bright
                                font.pixelSize: 17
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
                                        border.color: root._hair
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
                                    font.pixelSize: 9
                                    font.family: root._font
                                }
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 3

                            Rectangle {
                                visible: barProgress >= 0
                                anchors.fill: parent
                                radius: 1.5
                                color: root._track

                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, barProgress / 100))
                                    height: parent.height
                                    radius: parent.radius
                                    color: root._accent
                                }
                            }
                        }
                    }
                }

                Detail {
                    icon: "thermostat"
                    label: "HİSSEDİLEN"
                    value: WeatherService.feelsLikeFormatted
                }
                Detail {
                    icon: "water_drop"
                    label: "NEM"
                    value: "%" + WeatherService.humidity
                    barProgress: parseInt(WeatherService.humidity) || 0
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
            }
        }
    }
}
