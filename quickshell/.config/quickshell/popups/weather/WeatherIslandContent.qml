// ============================================================
// HAVA DURUMU — 560×316, 3 sayfalı bento panel (Apple Weather düzeni)
// 0: Bugün — ortada arka plansız sıcaklık, saatlik Flickable + mod kapsülü
// 1: 7 günlük tahmin (%53) + karanlık yağış haritası (%47)
// 2: 5×2 kare detay kartları
// Oklar kenar şeridine gelince belirir; noktalar tıklanabilir.
// ============================================================
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property int page: 0
    property int hourlyMode: 0   // 0 Durum, 1 Yağış, 2 Rüzgar

    implicitWidth: 560
    implicitHeight: 316

    readonly property color _card: theme ? theme.empty : "#141418"
    readonly property color _raised: theme ? theme.hover : "#1F1F24"
    readonly property color _selected: "#2A2A30"
    readonly property color _track: "#26262B"
    readonly property color _text: theme ? theme.text : "#D4D4DA"
    readonly property color _bright: theme ? theme.accentBright : "#E4E4E8"
    readonly property color _muted: theme ? theme.textMuted : "#9A9AA2"
    readonly property color _blue: "#63B3ED"
    readonly property color _cyan: "#5AC8FA"
    readonly property color _teal: "#4FD1C5"
    readonly property color _green: "#68D391"
    readonly property color _yellow: "#F6D365"
    readonly property color _orange: "#F6AD55"
    readonly property color _pink: "#F687B3"
    readonly property color _purple: "#B794F4"
    readonly property string _font: theme ? theme.fontFamily : "Inter"
    readonly property string _meteoFill: Quickshell.shellDir + "/bar/icons/weather/meteo/fill/"
    readonly property string _meteoMono: Quickshell.shellDir + "/bar/icons/weather/meteo/mono/"
    readonly property string _icons: Quickshell.shellDir + "/bar/icons/weather/"

    readonly property var weekDays: (WeatherService.daily && WeatherService.daily.length > 0)
        ? WeatherService.daily : (WeatherService.forecast || [])

    readonly property real weekMin: {
        var f = root.weekDays || []
        if (f.length === 0) return 0
        var m = 999
        for (var i = 0; i < f.length; i++) m = Math.min(m, Number(f[i].min))
        return m
    }
    readonly property real weekMax: {
        var f = root.weekDays || []
        if (f.length === 0) return 1
        var m = -999
        for (var i = 0; i < f.length; i++) m = Math.max(m, Number(f[i].max))
        return m
    }
    readonly property real skyProgress: WeatherService.isDay
        ? Math.max(0, Math.min(1, WeatherService.sunProgress))
        : Math.max(0, Math.min(1, WeatherService.nightProgress))
    readonly property real todayDiff: {
        if (root.weekDays.length === 0) return 0
        return Number(root.weekDays[0].max || 0) - Number(WeatherService.avgHigh || 0)
    }
    readonly property real feelsDiff: (Number(WeatherService.feelsLike) || 0) - (Number(WeatherService.temp) || 0)
    readonly property string hourlyTitle: root.hourlyMode === 1 ? "SAATLİK YAĞIŞ"
        : (root.hourlyMode === 2 ? "SAATLİK RÜZGAR" : "SAATLİK TAHMİN")

    // Türkiye şehir etiketleri (haritada temiz Türkçe isimler)
    readonly property var trCities: [
        { name: "İstanbul", lat: 41.01, lon: 28.95 },
        { name: "Ankara", lat: 39.93, lon: 32.85 },
        { name: "İzmir", lat: 38.42, lon: 27.14 },
        { name: "Bursa", lat: 40.19, lon: 29.06 },
        { name: "Antalya", lat: 36.90, lon: 30.71 },
        { name: "Konya", lat: 37.87, lon: 32.48 },
        { name: "Adana", lat: 37.00, lon: 35.32 },
        { name: "Trabzon", lat: 41.00, lon: 39.72 },
        { name: "Samsun", lat: 41.29, lon: 36.33 },
        { name: "Diyarbakır", lat: 37.91, lon: 40.24 },
        { name: "Kayseri", lat: 38.73, lon: 35.49 },
        { name: "Eskişehir", lat: 39.78, lon: 30.52 }
    ]

    function mapPoint(lat, lon) {
        var z = WeatherService.mapTileZ || 7
        var n = Math.pow(2, z)
        var wx = (lon + 180) / 360 * n
        var latr = lat * Math.PI / 180
        var wy = (1 - Math.log(Math.tan(latr) + 1 / Math.cos(latr)) / Math.PI) / 2 * n
        return {
            x: 246 / 2 + (wx - WeatherService.mapCenterX) * 256,
            y: 284 / 2 + (wy - WeatherService.mapCenterY) * 256
        }
    }

    // Sıcaklık → renk (mavi/camgöbeği → yeşil → sarı)
    function tempColor(t) {
        var span = Math.max(1, root.weekMax - root.weekMin)
        var f = Math.max(0, Math.min(1, (t - root.weekMin) / span))
        var stops = [
            [0.0, 99, 179, 237],
            [0.5, 104, 211, 145],
            [1.0, 246, 211, 101]
        ]
        var a = stops[0]
        var b = stops[1]
        if (f >= 0.5) { a = stops[1]; b = stops[2] }
        var k = (f - a[0]) / (b[0] - a[0])
        return Qt.rgba(
            (a[1] + (b[1] - a[1]) * k) / 255,
            (a[2] + (b[2] - a[2]) * k) / 255,
            (a[3] + (b[3] - a[3]) * k) / 255, 1)
    }

    function buildSlots(mode) {
        var out = []
        out.push({
            kind: "now", label: "Şimdi",
            temp: Number(WeatherService.temp) || 0,
            icon: WeatherService.icon,
            rain: Number(WeatherService.rainChance) || 0,
            wind: Number(WeatherService.windSpeed) || 0,
            gust: Number(WeatherService.windGust) || 0
        })
        var h = WeatherService.hourly || []
        for (var i = 1; i < h.length; i++) {
            out.push({
                kind: "hour", label: String(h[i].time || ""),
                temp: Number(h[i].temp) || 0,
                icon: h[i].icon || "partly-cloudy-day",
                rain: Number(h[i].rainChance) || 0,
                wind: Number(h[i].wind) || 0,
                gust: Number(h[i].gust) || 0
            })
        }
        if (mode === 0) {
            var ss = String(WeatherService.sunset24h || "")
            var m = /^(\d{1,2}):(\d{2})$/.exec(ss)
            if (m) {
                var ssMin = parseInt(m[1]) * 60 + parseInt(m[2])
                var at = -1
                for (var j = 1; j < out.length; j++) {
                    var tm = /^(\d{1,2}):(\d{2})$/.exec(out[j].label)
                    if (!tm) continue
                    var mins = parseInt(tm[1]) * 60 + parseInt(tm[2])
                    if (mins > ssMin) { at = j; break }
                }
                if (at > 0) {
                    out.splice(at, 0, {
                        kind: "sunset", label: ss, icon: "sunset",
                        temp: 0, rain: 0, wind: 0, gust: 0
                    })
                }
            }
        }
        return out
    }

    readonly property var windSpeeds: {
        var s = buildSlots(2)
        var arr = []
        for (var i = 0; i < s.length; i++) arr.push(s[i].wind)
        return arr
    }

    // ---- içerik alanı ------------------------------------------
    Item {
        id: content
        x: 14; y: 12
        width: 532; height: 284
        clip: true

        // ================= SAYFA 0: BUGÜN + SAATLİK =================
        Item {
            id: pageToday
            anchors.fill: parent
            visible: opacity > 0
            enabled: root.page === 0
            opacity: root.page === 0 ? 1 : 0
            x: root.page === 0 ? 0 : (root.page < 0 ? 14 : -14)
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            // Hero — arka plansız, ortada
            Item {
                x: 0; y: 0; width: 532; height: 118

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 0

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: WeatherService.city
                        color: root._bright
                        font.pixelSize: 15
                        font.bold: true
                        font.family: root._font
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: WeatherService.temp + "\u00B0"
                        color: root._bright
                        font.pixelSize: 46
                        font.bold: true
                        font.family: root._font
                    }
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 5
                        Image {
                            source: root._meteoFill + WeatherService.icon + ".svg"
                            sourceSize.width: 36
                            sourceSize.height: 36
                            width: 18; height: 18
                            fillMode: Image.PreserveAspectFit
                            Layout.alignment: Qt.AlignVCenter
                        }
                        Text {
                            text: WeatherService.desc
                            color: root._text
                            font.pixelSize: 11
                            font.bold: true
                            font.family: root._font
                        }
                        Text {
                            text: "· Hissedilen " + WeatherService.feelsLikeFormatted
                            color: root._muted
                            font.pixelSize: 9
                            font.family: root._font
                        }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: WeatherService.forecastMinMax
                        color: root._muted
                        font.pixelSize: 9
                        font.family: root._font
                    }
                }
            }

            // Saatlik tahmin — hafif koyu blok, yatay kaydırılabilir
            Rectangle {
                x: 0; y: 122; width: 532; height: 162
                radius: 16
                color: root._card

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: root.hourlyTitle
                            color: root._muted
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 0.6
                            font.family: root._font
                        }

                        // Durum / Yağış / Rüzgar kapsülü (Meteocons monochrome)
                        Rectangle {
                            width: 104; height: 28; radius: 14
                            color: root._raised

                            Repeater {
                                model: ["partly-cloudy-day", "raindrops", "wind"]
                                Rectangle {
                                    x: 2 + index * 34
                                    y: 2
                                    width: 32; height: 24; radius: 12
                                    color: root.hourlyMode === index ? root._selected : "transparent"
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    ColorizedIcon {
                                        anchors.centerIn: parent
                                        source: root._meteoMono + modelData + ".svg"
                                        iconSize: 15
                                        iconColor: root.hourlyMode === index ? root._bright : root._muted
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.hourlyMode = index
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        Flickable {
                            id: hourlyFlick
                            anchors.fill: parent
                            contentWidth: hourlyContent.width
                            contentHeight: height
                            flickableDirection: Flickable.HorizontalFlick
                            boundsBehavior: Flickable.StopAtBounds
                            interactive: true

                            Item {
                                id: hourlyContent
                                width: 74 * root.buildSlots(root.hourlyMode).length
                                height: hourlyFlick.height

                                // Rüzgar hız eğrisi (kesintisiz teal/yeşil)
                                Canvas {
                                    id: windCurve
                                    visible: root.hourlyMode === 2
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 40
                                    property var speeds: root.windSpeeds
                                    onSpeedsChanged: requestPaint()
                                    onWidthChanged: requestPaint()
                                    onHeightChanged: requestPaint()
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        var s = speeds || []
                                        if (s.length < 2) return
                                        var mn = Math.min.apply(null, s)
                                        var mx = Math.max.apply(null, s)
                                        if (mx - mn < 1) mx = mn + 1
                                        var pad = 7
                                        var cw = width / s.length
                                        var pts = []
                                        for (var i = 0; i < s.length; i++) {
                                            pts.push({
                                                x: (i + 0.5) * cw,
                                                y: height - pad - ((s[i] - mn) / (mx - mn)) * (height - 2 * pad)
                                            })
                                        }
                                        var strokePath = function() {
                                            ctx.beginPath()
                                            ctx.moveTo(pts[0].x, pts[0].y)
                                            for (var j = 1; j < pts.length; j++) {
                                                var midX = (pts[j - 1].x + pts[j].x) / 2
                                                var midY = (pts[j - 1].y + pts[j].y) / 2
                                                ctx.quadraticCurveTo(pts[j - 1].x, pts[j - 1].y, midX, midY)
                                            }
                                            ctx.lineTo(pts[pts.length - 1].x, pts[pts.length - 1].y)
                                        }
                                        var grad = ctx.createLinearGradient(0, 0, width, 0)
                                        grad.addColorStop(0, "#63B3ED")
                                        grad.addColorStop(0.5, "#4FD1C5")
                                        grad.addColorStop(1, "#68D391")
                                        ctx.strokeStyle = grad
                                        ctx.lineWidth = 2.4
                                        ctx.lineCap = "round"
                                        ctx.lineJoin = "round"
                                        strokePath()
                                        ctx.stroke()
                                        var fill = ctx.createLinearGradient(0, 0, 0, height)
                                        fill.addColorStop(0, "rgba(79,209,197,0.20)")
                                        fill.addColorStop(1, "rgba(79,209,197,0)")
                                        ctx.fillStyle = fill
                                        ctx.lineTo(pts[pts.length - 1].x, height)
                                        ctx.lineTo(pts[0].x, height)
                                        ctx.closePath()
                                        ctx.fill()
                                    }
                                }

                                Row {
                                    id: hourlyRow
                                    anchors.fill: parent
                                    spacing: 0

                                    Repeater {
                                        model: root.buildSlots(root.hourlyMode)

                                        Item {
                                            width: 74
                                            height: hourlyRow.height

                                            Rectangle {
                                                visible: index === 0
                                                anchors.fill: parent
                                                anchors.margins: 1
                                                radius: 14
                                                color: root._raised
                                            }

                                            // ---- DURUM ----
                                            ColumnLayout {
                                                visible: root.hourlyMode === 0
                                                anchors.centerIn: parent
                                                width: parent.width - 4
                                                spacing: 3

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.label
                                                    color: modelData.kind === "now" ? root._bright
                                                        : (modelData.kind === "sunset" ? root._text : root._muted)
                                                    font.pixelSize: 10
                                                    font.bold: modelData.kind === "now"
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                    elide: Text.ElideRight
                                                }
                                                Item {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 28
                                                    Image {
                                                        anchors.centerIn: parent
                                                        visible: modelData.kind !== "sunset"
                                                        source: root._meteoFill + (modelData.icon || "partly-cloudy-day") + ".svg"
                                                        sourceSize.width: 56
                                                        sourceSize.height: 56
                                                        width: 28; height: 28
                                                        fillMode: Image.PreserveAspectFit
                                                    }
                                                    ColorizedIcon {
                                                        anchors.centerIn: parent
                                                        visible: modelData.kind === "sunset"
                                                        source: root._icons + "ui-sunset.svg"
                                                        iconSize: 22
                                                        iconColor: root._bright
                                                    }
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.kind === "sunset" ? "Batış" : "%" + modelData.rain
                                                    color: modelData.kind === "sunset" ? root._muted : root._blue
                                                    font.pixelSize: 9
                                                    font.bold: modelData.kind !== "sunset"
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.kind === "sunset" ? " " : modelData.temp + "\u00B0"
                                                    color: root._bright
                                                    font.pixelSize: 15
                                                    font.bold: true
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                            }

                                            // ---- YAĞIŞ ----
                                            ColumnLayout {
                                                visible: root.hourlyMode === 1
                                                anchors.centerIn: parent
                                                width: parent.width - 4
                                                spacing: 3

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.label
                                                    color: index === 0 ? root._bright : root._muted
                                                    font.pixelSize: 10
                                                    font.bold: index === 0
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                                Item {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    width: 10; height: 46
                                                    Rectangle {
                                                        anchors.fill: parent
                                                        radius: 5
                                                        color: root._track
                                                    }
                                                    Rectangle {
                                                        anchors.bottom: parent.bottom
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        width: 10
                                                        height: modelData.rain > 0
                                                            ? Math.max(4, parent.height * Math.min(1, modelData.rain / 100)) : 0
                                                        radius: 5
                                                        gradient: Gradient {
                                                            GradientStop { position: 0.0; color: "#64D2FF" }
                                                            GradientStop { position: 1.0; color: "#0A84FF" }
                                                        }
                                                    }
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: "%" + modelData.rain
                                                    color: root._blue
                                                    font.pixelSize: 10
                                                    font.bold: true
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                            }

                                            // ---- RÜZGAR ----
                                            ColumnLayout {
                                                visible: root.hourlyMode === 2
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                y: 6
                                                width: parent.width - 4
                                                spacing: 2

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.label
                                                    color: index === 0 ? root._bright : root._muted
                                                    font.pixelSize: 10
                                                    font.bold: index === 0
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.wind
                                                    color: root._bright
                                                    font.pixelSize: 15
                                                    font.bold: true
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: "km/sa"
                                                    color: root._muted
                                                    font.pixelSize: 8
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            WheelHandler {
                                onWheel: (event) => {
                                    var d = event.pixelDelta.y !== 0
                                        ? event.pixelDelta.y : event.angleDelta.y
                                    var maxX = Math.max(0, hourlyFlick.contentWidth - hourlyFlick.width)
                                    hourlyFlick.contentX = Math.max(0, Math.min(maxX, hourlyFlick.contentX - d))
                                    event.accepted = true
                                }
                            }
                        }

                        // Kenar fade maskeleri (kart rengiyle)
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 26
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: root._card }
                                GradientStop { position: 1.0; color: "transparent" }
                            }
                        }
                        Rectangle {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 26
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "transparent" }
                                GradientStop { position: 1.0; color: root._card }
                            }
                        }
                    }
                }
            }
        }

        // ================= SAYFA 1: 7 GÜN + HARİTA =================
        Item {
            id: pageWeek
            anchors.fill: parent
            visible: opacity > 0
            enabled: root.page === 1
            opacity: root.page === 1 ? 1 : 0
            x: root.page === 1 ? 0 : (root.page < 1 ? 14 : -14)
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            // 7 günlük tahmin (~%53)
            Rectangle {
                x: 0; y: 0; width: 278; height: 284
                radius: 16
                color: root._card

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 4

                    Text {
                        text: "7 GÜNLÜK TAHMİN"
                        color: root._muted
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.6
                        font.family: root._font
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        Repeater {
                            model: root.weekDays

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Rectangle {
                                    visible: index === 0
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    radius: 12
                                    color: root._raised
                                    opacity: 0.65
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 5
                                    anchors.rightMargin: 5
                                    spacing: 5

                                    Text {
                                        Layout.preferredWidth: 40
                                        text: index === 0 ? "Bugün"
                                            : index === 1 ? "Yarın"
                                            : WeatherService.getDayName(modelData.date)
                                        color: index === 0 ? root._bright : root._text
                                        font.pixelSize: 11
                                        font.bold: index === 0
                                        font.family: root._font
                                        elide: Text.ElideRight
                                    }

                                    Item {
                                        Layout.preferredWidth: 30
                                        Layout.preferredHeight: 32
                                        Layout.alignment: Qt.AlignVCenter
                                        Image {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 0
                                            source: root._meteoFill + (modelData.icon || "partly-cloudy-day") + ".svg"
                                            sourceSize.width: 40
                                            sourceSize.height: 40
                                            width: 20; height: 20
                                            fillMode: Image.PreserveAspectFit
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 21
                                            text: "%" + (Number(modelData.rainChance) || 0)
                                            color: root._blue
                                            font.pixelSize: 8
                                            font.bold: true
                                            font.family: root._font
                                        }
                                    }

                                    Text {
                                        Layout.preferredWidth: 20
                                        horizontalAlignment: Text.AlignRight
                                        text: modelData.min + "\u00B0"
                                        color: root._muted
                                        font.pixelSize: 10
                                        font.family: root._font
                                    }

                                    Rectangle {
                                        id: rangeTrack
                                        Layout.fillWidth: true
                                        height: 5
                                        radius: 2.5
                                        color: root._track

                                        Rectangle {
                                            readonly property real span: Math.max(1, root.weekMax - root.weekMin)
                                            readonly property real lo: (Number(modelData.min) - root.weekMin) / span
                                            readonly property real hi: (Number(modelData.max) - root.weekMin) / span

                                            x: Math.max(0, Math.min(rangeTrack.width, rangeTrack.width * lo))
                                            width: Math.max(5, Math.min(rangeTrack.width - x,
                                                rangeTrack.width * Math.max(0.05, hi - lo)))
                                            height: parent.height
                                            radius: parent.radius
                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0.0; color: root.tempColor(Number(modelData.min)) }
                                                GradientStop { position: 1.0; color: root.tempColor(Number(modelData.max)) }
                                            }
                                        }

                                        // Bugün: anlık sıcaklık noktası
                                        Rectangle {
                                            visible: index === 0
                                            width: 6; height: 6; radius: 3
                                            color: "#FFFFFF"
                                            border.color: "#0A0A0C"
                                            border.width: 1
                                            anchors.verticalCenter: parent.verticalCenter
                                            readonly property real frac: (Number(WeatherService.temp) - root.weekMin)
                                                / Math.max(1, root.weekMax - root.weekMin)
                                            x: Math.max(0, Math.min(rangeTrack.width - width,
                                                rangeTrack.width * frac - width / 2))
                                        }
                                    }

                                    Text {
                                        Layout.preferredWidth: 20
                                        horizontalAlignment: Text.AlignRight
                                        text: modelData.max + "\u00B0"
                                        color: root._bright
                                        font.pixelSize: 10
                                        font.bold: true
                                        font.family: root._font
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Yağış haritası (~%47) — CARTO Dark Matter nolabels + radar
            Rectangle {
                x: 286; y: 0; width: 246; height: 284
                radius: 16
                color: root._card

                Item {
                    id: mapClip
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: OpacityMask { maskSource: mapMask }

                    Rectangle {
                        anchors.fill: parent
                        color: "#111114"
                    }

                    // Karanlık, etiketsiz CARTO taban karoları
                    Repeater {
                        model: WeatherService.mapTiles || []
                        Image {
                            x: mapClip.width / 2 + (modelData.tx - WeatherService.mapCenterX) * 256
                            y: mapClip.height / 2 + (modelData.ty - WeatherService.mapCenterY) * 256
                            width: 256; height: 256
                            source: "file://" + modelData.base
                            asynchronous: true
                            smooth: true
                        }
                    }

                    // Radar katmanı: blur + düşük opaklık + cyan-mavi ton
                    Item {
                        id: radarLayer
                        anchors.fill: parent
                        visible: false
                        Repeater {
                            model: WeatherService.mapTiles || []
                            Image {
                                x: mapClip.width / 2 + (modelData.tx - WeatherService.mapCenterX) * 256
                                y: mapClip.height / 2 + (modelData.ty - WeatherService.mapCenterY) * 256
                                width: 256; height: 256
                                source: "file://" + modelData.radar
                                asynchronous: true
                                smooth: true
                            }
                        }
                    }
                    MultiEffect {
                        anchors.fill: parent
                        visible: (WeatherService.mapTiles || []).length > 0
                        source: radarLayer
                        blurEnabled: true
                        blur: 0.7
                        blurMax: 22
                        saturation: 0.35
                        colorization: 0.35
                        colorizationColor: "#5AC8FA"
                        opacity: 0.6
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: "#220A0A0C"
                    }

                    // Temiz Türkçe şehir etiketleri
                    Repeater {
                        model: root.trCities
                        Item {
                            readonly property var pt: root.mapPoint(modelData.lat, modelData.lon)
                            visible: (WeatherService.mapTiles || []).length > 0
                                && pt.x > 16 && pt.x < mapClip.width - 16
                                && pt.y > 34 && pt.y < mapClip.height - 44
                                && modelData.name !== WeatherService.city
                            x: pt.x
                            y: pt.y
                            Rectangle {
                                x: -2; y: -2
                                width: 4; height: 4; radius: 2
                                color: "#99E4E4E8"
                            }
                            Text {
                                x: 5; y: -6
                                text: modelData.name
                                color: "#CCE4E4E8"
                                font.pixelSize: 8
                                font.bold: true
                                font.family: root._font
                            }
                        }
                    }

                    // Alt gradyan
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 76
                        visible: (WeatherService.mapTiles || []).length > 0
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#000A0A0C" }
                            GradientStop { position: 1.0; color: "#E60A0A0C" }
                        }
                    }

                    // Seçili konum işaretçisi (merkez)
                    Item {
                        visible: (WeatherService.mapTiles || []).length > 0
                        anchors.centerIn: parent
                        width: 20; height: 20
                        Rectangle {
                            anchors.centerIn: parent
                            width: 20; height: 20; radius: 10
                            color: "#55E4E4E8"
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                NumberAnimation { from: 0.55; to: 0.15; duration: 1400; easing.type: Easing.InOutQuad }
                                NumberAnimation { from: 0.15; to: 0.55; duration: 1400; easing.type: Easing.InOutQuad }
                            }
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 10; height: 10; radius: 5
                            color: root._bright
                            border.color: "#0A0A0C"
                            border.width: 2
                        }
                    }

                    Rectangle {
                        visible: (WeatherService.mapTiles || []).length > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: mapClip.height / 2 + 15
                        width: cityLabel.implicitWidth + 16
                        height: 20; radius: 10
                        color: "#CC0A0A0C"
                        Text {
                            id: cityLabel
                            anchors.centerIn: parent
                            text: WeatherService.city
                            color: root._bright
                            font.pixelSize: 9
                            font.bold: true
                            font.family: root._font
                        }
                    }

                    Column {
                        visible: (WeatherService.mapTiles || []).length === 0
                        anchors.centerIn: parent
                        spacing: 5
                        ColorizedIcon {
                            source: root._icons + "ui-map.svg"
                            iconSize: 26
                            iconColor: root._muted
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                        Text {
                            text: "Harita verisi yok"
                            color: root._muted
                            font.pixelSize: 9
                            font.family: root._font
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                    }
                }

                Rectangle {
                    id: mapMask
                    anchors.fill: parent
                    radius: 16
                    color: "black"
                    visible: false
                }

                // Başlık çipi
                Rectangle {
                    x: 10; y: 10
                    width: mapTitle.implicitWidth + 28
                    height: 22; radius: 11
                    color: "#CC0A0A0C"
                    ColorizedIcon {
                        x: 7
                        anchors.verticalCenter: parent.verticalCenter
                        source: root._icons + "ui-map.svg"
                        iconSize: 11
                        iconColor: root._bright
                    }
                    Text {
                        id: mapTitle
                        x: 22
                        anchors.verticalCenter: parent.verticalCenter
                        text: "YAĞIŞ HARİTASI"
                        color: root._bright
                        font.pixelSize: 8
                        font.bold: true
                        font.letterSpacing: 0.4
                        font.family: root._font
                    }
                }

                Text {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: 10
                    anchors.bottomMargin: 8
                    visible: WeatherService.mapAttribution !== ""
                    text: WeatherService.mapAttribution
                    color: "#B3E4E4E8"
                    font.pixelSize: 7
                    font.family: root._font
                }
            }
        }

        // ================= SAYFA 2: 5×2 KARE DETAY KARTLARI =================
        Item {
            id: pageDetails
            anchors.fill: parent
            visible: opacity > 0
            enabled: root.page === 2
            opacity: root.page === 2 ? 1 : 0
            x: root.page === 2 ? 0 : (root.page < 2 ? 14 : -14)
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            Grid {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 38
                columns: 5
                columnSpacing: 8
                rowSpacing: 8

                // 1) HİSSEDİLEN
                Rectangle {
                    width: 100; height: 100; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 9; spacing: 1
                        RowLayout {
                            spacing: 4
                            ColorizedIcon {
                                source: root._meteoMono + "thermometer.svg"
                                iconSize: 11; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "HİSSEDİLEN"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            text: WeatherService.feelsLikeFormatted
                            color: root._bright; font.pixelSize: 19; font.bold: true; font.family: root._font
                        }
                        RowLayout {
                            spacing: 4
                            Text {
                                text: "Gerçek " + WeatherService.tempFormatted
                                color: root._muted; font.pixelSize: 8; font.family: root._font
                            }
                            Rectangle {
                                width: diffText.implicitWidth + 10
                                height: 14; radius: 7
                                color: root.feelsDiff < 0 ? "#3363B3ED" : "#33F6AD55"
                                Text {
                                    id: diffText
                                    anchors.centerIn: parent
                                    text: (root.feelsDiff > 0 ? "↑" : "↓") + Math.abs(root.feelsDiff) + "\u00B0"
                                    color: root.feelsDiff < 0 ? root._blue : root._orange
                                    font.pixelSize: 8; font.bold: true; font.family: root._font
                                }
                            }
                        }
                        Item { Layout.fillHeight: true }
                        Text {
                            Layout.fillWidth: true
                            text: WeatherService.feelsLikeDesc
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                            lineHeight: 1.05
                        }
                    }
                }

                // 2) UV — gökkuşağı bar + beyaz nokta
                Rectangle {
                    width: 100; height: 100; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 9; spacing: 1
                        RowLayout {
                            spacing: 4
                            ColorizedIcon {
                                source: root._meteoMono + "uv-index.svg"
                                iconSize: 11; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "UV"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        RowLayout {
                            spacing: 3
                            Text {
                                text: WeatherService.uvIndex
                                color: root._bright; font.pixelSize: 19; font.bold: true; font.family: root._font
                            }
                            Text {
                                text: WeatherService.uvLevel
                                color: root._muted; font.pixelSize: 8; font.family: root._font
                                Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 3
                            }
                            Item { Layout.fillWidth: true }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 8
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width; height: 4; radius: 2
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: "#68D391" }
                                    GradientStop { position: 0.25; color: "#F6D365" }
                                    GradientStop { position: 0.5; color: "#F6AD55" }
                                    GradientStop { position: 0.75; color: "#F687B3" }
                                    GradientStop { position: 1.0; color: "#B794F4" }
                                }
                            }
                            Rectangle {
                                width: 6; height: 6; radius: 3; color: "#FFFFFF"
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width,
                                    parent.width * Math.min(1, (parseFloat(WeatherService.uvIndex) || 0) / 11) - width / 2))
                            }
                        }
                        Item { Layout.fillHeight: true }
                        Text {
                            Layout.fillWidth: true
                            text: WeatherService.uvDesc
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                            lineHeight: 1.05
                        }
                    }
                }

                // 3) RÜZGAR — çentikli pusula kadranı
                Rectangle {
                    width: 100; height: 100; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 9; spacing: 0
                        RowLayout {
                            spacing: 4
                            ColorizedIcon {
                                source: root._meteoMono + "wind.svg"
                                iconSize: 11; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "RÜZGAR"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Canvas {
                                id: windDial
                                anchors.centerIn: parent
                                width: 56; height: 56
                                property real deg: (Number(WeatherService.windDegree) || 0) + 180
                                property color tickColor: "#3A3A42"
                                property color textColor: root._muted
                                property color arrowColor: root._bright
                                property string fontName: root._font
                                onDegChanged: requestPaint()
                                onTickColorChanged: requestPaint()
                                onTextColorChanged: requestPaint()
                                onArrowColorChanged: requestPaint()
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    var cx = width / 2, cy = height / 2
                                    ctx.strokeStyle = tickColor
                                    ctx.lineWidth = 1
                                    for (var i = 0; i < 36; i++) {
                                        var a = i * Math.PI / 18
                                        var r1 = 22, r2 = (i % 3 === 0) ? 26 : 24
                                        ctx.beginPath()
                                        ctx.moveTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1)
                                        ctx.lineTo(cx + Math.cos(a) * r2, cy + Math.sin(a) * r2)
                                        ctx.stroke()
                                    }
                                    ctx.fillStyle = textColor
                                    ctx.font = "bold 7px " + fontName
                                    ctx.textAlign = "center"
                                    ctx.textBaseline = "middle"
                                    ctx.fillText("K", cx, cy - 17)
                                    ctx.fillText("D", cx + 17, cy)
                                    ctx.fillText("G", cx, cy + 17)
                                    ctx.fillText("B", cx - 17, cy)
                                    var rad = (deg - 90) * Math.PI / 180
                                    var x0 = cx + Math.cos(rad) * 8, y0 = cy + Math.sin(rad) * 8
                                    var x1 = cx + Math.cos(rad) * 22, y1 = cy + Math.sin(rad) * 22
                                    ctx.strokeStyle = arrowColor
                                    ctx.lineWidth = 2
                                    ctx.lineCap = "round"
                                    ctx.beginPath()
                                    ctx.moveTo(x0, y0)
                                    ctx.lineTo(x1, y1)
                                    ctx.stroke()
                                    ctx.fillStyle = arrowColor
                                    ctx.beginPath()
                                    ctx.arc(x1, y1, 2.5, 0, 2 * Math.PI)
                                    ctx.fill()
                                }
                            }
                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 0
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: WeatherService.windSpeed
                                    color: root._bright; font.pixelSize: 13; font.bold: true; font.family: root._font
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "km/sa"
                                    color: root._muted; font.pixelSize: 7; font.family: root._font
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: "Hamle: " + WeatherService.windGust + " km/sa"
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                            elide: Text.ElideRight
                        }
                    }
                }

                // 4) AY EVRESİ — dairesel maskeli ay fotoğrafı
                Rectangle {
                    width: 100; height: 100; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 9; spacing: 0
                        RowLayout {
                            spacing: 4
                            ColorizedIcon {
                                source: root._meteoMono + (WeatherService.moonPhaseSlug || "moon-full") + ".svg"
                                iconSize: 11; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "AY EVRESİ"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Item {
                                anchors.centerIn: parent
                                width: 38; height: 38
                                Image {
                                    id: moonImg
                                    anchors.fill: parent
                                    source: Quickshell.shellDir + "/bar/images/moon/" + WeatherService.moonPhaseImage
                                    sourceSize.width: 120
                                    sourceSize.height: 120
                                    fillMode: Image.PreserveAspectCrop
                                    visible: false
                                    layer.enabled: true
                                    layer.smooth: true
                                }
                                Rectangle {
                                    id: moonMask
                                    anchors.fill: parent
                                    radius: 19
                                    color: "black"
                                    visible: false
                                    layer.enabled: true
                                    layer.smooth: true
                                }
                                MultiEffect {
                                    anchors.fill: parent
                                    source: moonImg
                                    maskEnabled: true
                                    maskSource: moonMask
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1.0
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: WeatherService.moonPhaseTR
                            color: root._bright; font.pixelSize: 8; font.bold: true; font.family: root._font
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: "Ay doğuşu " + WeatherService.moonrise24h
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                            elide: Text.ElideRight
                        }
                    }
                }

                // 5) GÜN BATIMI — sinüs eğrisi + ufuk + güneş noktası
                Rectangle {
                    width: 100; height: 100; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 9; spacing: 0
                        RowLayout {
                            spacing: 4
                            ColorizedIcon {
                                source: root._meteoMono + "sunset.svg"
                                iconSize: 11; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "GÜN BATIMI"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            text: WeatherService.sunset24h
                            color: root._bright; font.pixelSize: 17; font.bold: true; font.family: root._font
                        }
                        Text {
                            text: "Doğuş " + WeatherService.sunrise24h
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                        }
                        Canvas {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            property real phase: WeatherService.isDay
                                ? Math.max(0, Math.min(1, WeatherService.sunProgress)) * 0.5
                                : 0.5 + Math.max(0, Math.min(1, WeatherService.nightProgress)) * 0.5
                            property bool day: WeatherService.isDay
                            property color curveColor: "#4A4A52"
                            property color horizonColor: "#2E2E36"
                            property color sunColor: day ? root._bright : "#66E4E4E8"
                            onPhaseChanged: requestPaint()
                            onDayChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                var cy = height / 2
                                var amp = height / 2 - 3
                                ctx.strokeStyle = horizonColor
                                ctx.lineWidth = 1
                                ctx.beginPath()
                                ctx.moveTo(1, cy)
                                ctx.lineTo(width - 1, cy)
                                ctx.stroke()
                                ctx.strokeStyle = curveColor
                                ctx.lineWidth = 1.6
                                ctx.lineCap = "round"
                                ctx.beginPath()
                                for (var i = 0; i <= 40; i++) {
                                    var t = i / 40
                                    var x = 2 + t * (width - 4)
                                    var y = cy - amp * Math.sin(t * 2 * Math.PI)
                                    if (i === 0) ctx.moveTo(x, y)
                                    else ctx.lineTo(x, y)
                                }
                                ctx.stroke()
                                var px = 2 + phase * (width - 4)
                                var py = cy - amp * Math.sin(phase * 2 * Math.PI)
                                ctx.fillStyle = sunColor
                                ctx.beginPath()
                                ctx.arc(px, py, 3, 0, 2 * Math.PI)
                                ctx.fill()
                            }
                        }
                    }
                }

                // 6) ORTALAMA
                Rectangle {
                    width: 100; height: 100; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 9; spacing: 1
                        RowLayout {
                            spacing: 4
                            ColorizedIcon {
                                source: root._meteoMono + "thermometer-sun.svg"
                                iconSize: 11; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "ORTALAMA"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            text: (root.todayDiff > 0 ? "+" : "") + root.todayDiff + "\u00B0"
                            color: root._bright; font.pixelSize: 19; font.bold: true; font.family: root._font
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.todayDiff > 0 ? "Günlük ort. üstü"
                                : (root.todayDiff < 0 ? "Günlük ort. altı" : "Günlük ortalamada")
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                            elide: Text.ElideRight
                        }
                        Item { Layout.fillHeight: true }
                        Text {
                            Layout.fillWidth: true
                            text: "Bugün Y: " + (root.weekDays.length > 0 ? root.weekDays[0].max : "-") + "\u00B0"
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Ort. Y: " + WeatherService.avgHigh + "\u00B0"
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                        }
                    }
                }

                // 7) YAĞIŞ
                Rectangle {
                    width: 100; height: 100; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 9; spacing: 1
                        RowLayout {
                            spacing: 4
                            ColorizedIcon {
                                source: root._meteoMono + "raindrops.svg"
                                iconSize: 11; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "YAĞIŞ"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            text: WeatherService.precipLast6hText
                            color: root._bright; font.pixelSize: 18; font.bold: true; font.family: root._font
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Son 6 saat"
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                        }
                        Item { Layout.fillHeight: true }
                        Text {
                            Layout.fillWidth: true
                            text: "Gelecek 24 saatte " + WeatherService.precipNext24hText
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                            lineHeight: 1.05
                        }
                    }
                }

                // 8) GÖRÜŞ
                WeatherMetric {
                    theme: root.theme
                    icon: "fog"
                    label: "GÖRÜŞ"
                    value: WeatherService.visibility
                    unit: "km"
                    sub: WeatherService.visibilityDesc
                }

                // 9) NEM
                WeatherMetric {
                    theme: root.theme
                    icon: "humidity"
                    label: "NEM"
                    value: "%" + WeatherService.humidity
                    sub: "Çiy noktası şu an " + WeatherService.dewPoint + "\u00B0"
                }

                // 10) BASINÇ — çentikli yay kadranı + eğilim oku
                Rectangle {
                    width: 100; height: 100; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 9; spacing: 0
                        RowLayout {
                            spacing: 4
                            ColorizedIcon {
                                source: root._meteoMono + "barometer.svg"
                                iconSize: 11; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "BASINÇ"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Canvas {
                                id: pressureGauge
                                anchors.centerIn: parent
                                width: 48; height: 48
                                property real value: Number(WeatherService.pressure) || 1013
                                property color trackColor: "#3A3A42"
                                property color activeColor: root._bright
                                onValueChanged: requestPaint()
                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    var cx = width / 2, cy = height / 2 + 3
                                    var r = 19
                                    var start = Math.PI * 0.75
                                    var sweep = Math.PI * 1.5
                                    var frac = Math.max(0, Math.min(1, (value - 980) / 60))
                                    var n = 30
                                    for (var i = 0; i <= n; i++) {
                                        var t = i / n
                                        var a = start + sweep * t
                                        var active = t <= frac
                                        ctx.strokeStyle = active ? activeColor : trackColor
                                        ctx.lineWidth = active ? 2 : 1.2
                                        var r1 = r - (active ? 0 : 1)
                                        var r2 = r - 5
                                        ctx.beginPath()
                                        ctx.moveTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1)
                                        ctx.lineTo(cx + Math.cos(a) * r2, cy + Math.sin(a) * r2)
                                        ctx.stroke()
                                    }
                                }
                            }
                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 0
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: WeatherService.pressureTrend === "down" ? "↓" : "↑"
                                    color: root._bright
                                    font.pixelSize: 11
                                    font.bold: true
                                    font.family: root._font
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: WeatherService.pressure
                                    color: root._bright
                                    font.pixelSize: 13
                                    font.bold: true
                                    font.family: root._font
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "hPa"
                                    color: root._muted
                                    font.pixelSize: 7
                                    font.family: root._font
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: (Number(WeatherService.pressure) || 1013) < 1013 ? "Düşük" : "Yüksek"
                            color: root._muted
                            font.pixelSize: 8
                            font.family: root._font
                        }
                    }
                }
            }
        }
    }

    // ---- kenar şeritleri + hover okları ------------------------
    Item {
        x: 0; y: 0; width: 45; height: 296
        HoverHandler { id: leftEdgeHover }
    }
    Item {
        x: 515; y: 0; width: 45; height: 296
        HoverHandler { id: rightEdgeHover }
    }

    Rectangle {
        id: leftArrow
        x: 8; y: 142; width: 24; height: 24; radius: 12
        enabled: root.page > 0
        opacity: (root.page > 0 && (leftEdgeHover.hovered || leftMouse.containsMouse)) ? 1 : 0
        visible: opacity > 0
        color: leftMouse.containsMouse ? root._selected : root._card
        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root._icons + "ui-chevron-left.svg"
            iconSize: 12
            iconColor: root._bright
        }
        MouseArea {
            id: leftMouse
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (root.page > 0) root.page--
        }
    }
    Rectangle {
        id: rightArrow
        x: 528; y: 142; width: 24; height: 24; radius: 12
        enabled: root.page < 2
        opacity: (root.page < 2 && (rightEdgeHover.hovered || rightMouse.containsMouse)) ? 1 : 0
        visible: opacity > 0
        color: rightMouse.containsMouse ? root._selected : root._card
        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root._icons + "ui-chevron-right.svg"
            iconSize: 12
            iconColor: root._bright
        }
        MouseArea {
            id: rightMouse
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (root.page < 2) root.page++
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 299
        spacing: 5
        Repeater {
            model: 3
            Rectangle {
                width: 4; height: 4; radius: 2
                color: index === root.page ? root._bright : "#3A3A42"
                Behavior on color { ColorAnimation { duration: 140 } }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.page = index
                }
            }
        }
    }
}
