// ============================================================
// KOMPAKT HAVA DURUMU — dinamik ada içi yatay panel (560×316)
// Apple Weather sadeliğinde, Hyprland widget'ına uygun kompakt düzen:
// Sol:  ortalanmış sıcaklık + büyük hava ikonu + şehir,
//       altta zarif güneş/ay kavisi (kartsız).
// Sağ:  ferah saatlik tahmin ve 3 günlük tahmin blokları.
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services

Item {
    id: root
    property Item theme: null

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
                Layout.preferredHeight: 104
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
                    anchors.topMargin: 6
                    anchors.bottomMargin: 6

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
                                            Layout.preferredWidth: 28
                                            Layout.preferredHeight: 28
                                            source: root._iconDir + modelData.icon
                                            sourceSize.width: 72
                                            sourceSize.height: 72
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

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.topMargin: 12
                    anchors.bottomMargin: 12
                    spacing: 4

                    RowLayout {
                        spacing: 4
                        Text {
                            text: "calendar_month"
                            font.family: "Material Symbols Outlined"
                            color: root._muted
                            font.pixelSize: 13
                        }
                        Text {
                            text: "3 GÜNLÜK TAHMİN"
                            color: root._muted
                            font.pixelSize: 10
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
                                Layout.preferredWidth: 46
                                text: index === 0 ? "Bugün"
                                    : index === 1 ? "Yarın"
                                    : WeatherService.getDayName(modelData.date)
                                color: root._text
                                font.pixelSize: 13
                                font.family: root._font
                                elide: Text.ElideRight
                            }

                            Image {
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                source: root._iconDir + (modelData.icon || "weather-cloudy.svg")
                                sourceSize.width: 64
                                sourceSize.height: 64
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            Text {
                                Layout.preferredWidth: 28
                                horizontalAlignment: Text.AlignRight
                                text: modelData.min + "\u00B0"
                                color: root._muted
                                font.pixelSize: 13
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
                                Layout.preferredWidth: 28
                                horizontalAlignment: Text.AlignRight
                                text: modelData.max + "\u00B0"
                                color: root._bright
                                font.pixelSize: 13
                                font.bold: true
                                font.family: root._font
                            }
                        }
                    }
                }
            }

        }
    }
}
