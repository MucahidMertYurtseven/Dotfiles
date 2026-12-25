// ============================================================
// HAVA DURUMU — 560×316, 3 sayfalı bento panel (Apple Weather düzeni)
// 0: Bugün — ortada arka plansız sıcaklık, saatlik Flickable + mod kapsülü
// 1: 7 günlük tahmin (%53) + karanlık yağış haritası (%47)
// 2: 5×2 kare (110×110) detay kartları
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
    readonly property string hourlyTitle: root.hourlyMode === 1 ? "YAĞIŞ"
        : (root.hourlyMode === 2 ? "RÜZGAR" : "SAATLİK TAHMİN")
    readonly property string hourlySubtitle: root.hourlyMode === 1 ? "Yoğunluk · Yağış ihtimali"
        : (root.hourlyMode === 2 ? "Hız (km/sa) · Hamleler" : "Sıcaklık (°C)")

    // Türkiye şehir etiketleri (haritada temiz Türkçe isimler)
    readonly property var trCities: [
        { name: "İstanbul", lat: 41.01, lon: 28.95 },
        { name: "Tekirdağ", lat: 40.98, lon: 27.51 },
        { name: "Kocaeli", lat: 40.77, lon: 29.92 },
        { name: "Yalova", lat: 40.65, lon: 29.27 },
        { name: "Bursa", lat: 40.19, lon: 29.06 },
        { name: "Balıkesir", lat: 39.65, lon: 27.89 },
        { name: "Bilecik", lat: 40.15, lon: 29.98 },
        { name: "Ankara", lat: 39.93, lon: 32.85 },
        { name: "İzmir", lat: 38.42, lon: 27.14 },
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
        var z = WeatherService.mapTileZ || 6
        var n = Math.pow(2, z)
        var wx = (lon + 180) / 360 * n
        var latr = lat * Math.PI / 180
        var wy = (1 - Math.log(Math.tan(latr) + 1 / Math.cos(latr)) / Math.PI) / 2 * n
        return {
            x: 246 / 2 + (wx - WeatherService.mapCenterX) * 256,
            y: 284 / 2 + (wy - WeatherService.mapCenterY) * 256
        }
    }

    // Sıcaklık → renk (mavi/camgöbeği → yeşil → sarı); 6–8° bandı mavi-camgöbeği
    function tempColor(t) {
        var span = Math.max(1, root.weekMax - root.weekMin)
        var f = Math.max(0, Math.min(1, (t - root.weekMin) / span))
        var stops = [
            [0.0, 99, 179, 237],
            [0.65, 90, 200, 250],
            [0.92, 104, 211, 145],
            [1.0, 246, 211, 101]
        ]
        var a = stops[0]
        var b = stops[1]
        for (var i = 1; i < stops.length; i++) {
            if (f <= stops[i][0]) { a = stops[i - 1]; b = stops[i]; break }
            if (i === stops.length - 1) { a = stops[i]; b = stops[i] }
        }
        var k = b[0] > a[0] ? (f - a[0]) / (b[0] - a[0]) : 0
        k = Math.max(0, Math.min(1, k))
        return Qt.rgba(
            (a[1] + (b[1] - a[1]) * k) / 255,
            (a[2] + (b[2] - a[2]) * k) / 255,
            (a[3] + (b[3] - a[3]) * k) / 255, 1)
    }

    function formatPressure(v) {
        return String(Math.round(Number(v) || 0)).replace(/\B(?=(\d{3})+(?!\d))/g, ".")
    }

    // Saatlik dilimler; gün batımı sütunu tüm sekmelerde korunur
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
                icon: h[i].icon || "cloudy",
                rain: Number(h[i].rainChance) || 0,
                wind: Number(h[i].wind) || 0,
                gust: Number(h[i].gust) || 0
            })
        }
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
        return out
    }

    readonly property var windSpeeds: {
        var s = buildSlots(2)
        var arr = []
        var last = 0
        for (var i = 0; i < s.length; i++) {
            if (s[i].kind === "sunset") {
                arr.push(last)
            } else {
                last = s[i].wind
                arr.push(last)
            }
        }
        return arr
    }

    // ---- içerik alanı (tam genişlik) ---------------------------
    Item {
        id: content
        x: 0; y: 12
        width: 560; height: 284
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
                x: 14; y: 0; width: 532; height: 118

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
                x: 14; y: 122; width: 532; height: 162
                radius: 16
                color: root._card

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                text: root.hourlyTitle
                                color: root._muted
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: 0.6
                                font.family: root._font
                            }
                            Text {
                                text: root.hourlySubtitle
                                color: root._muted
                                opacity: 0.75
                                font.pixelSize: 8
                                font.family: root._font
                            }
                        }

                        // Durum / Yağış / Rüzgar kapsülü (solid ikonlar)
                        Rectangle {
                            width: 104; height: 28; radius: 14
                            color: root._raised

                            Repeater {
                                model: ["ui-cloud-solid", "ui-rain-solid", "ui-wind-solid"]
                                Rectangle {
                                    x: 2 + index * 34
                                    y: 2
                                    width: 32; height: 24; radius: 12
                                    color: root.hourlyMode === index ? root._selected : "transparent"
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    ColorizedIcon {
                                        anchors.centerIn: parent
                                        source: root._icons + modelData + ".svg"
                                        iconSize: 15
                                        iconColor: root.hourlyMode === index ? "#FFFFFF" : root._muted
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

                                // "Şimdi" arka plan vurgusu (en altta)
                                Rectangle {
                                    x: 1; y: 1
                                    width: 72; height: hourlyContent.height - 2
                                    radius: 14
                                    color: root._raised
                                }

                                // Yağış kılavuz çizgileri (yatay kesikli + taban)
                                Canvas {
                                    id: precipGuides
                                    visible: root.hourlyMode === 1
                                    width: hourlyContent.width
                                    height: hourlyContent.height
                                    onWidthChanged: requestPaint()
                                    onHeightChanged: requestPaint()
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        ctx.strokeStyle = "#2E2E36"
                                        ctx.lineWidth = 1
                                        ctx.setLineDash([3, 4])
                                        var ys = [24, 24 + 44 / 3, 24 + 88 / 3]
                                        for (var k = 0; k < ys.length; k++) {
                                            ctx.beginPath()
                                            ctx.moveTo(0, ys[k])
                                            ctx.lineTo(width, ys[k])
                                            ctx.stroke()
                                        }
                                        ctx.setLineDash([])
                                        ctx.strokeStyle = "#3A3A42"
                                        ctx.beginPath()
                                        ctx.moveTo(0, 68)
                                        ctx.lineTo(width, 68)
                                        ctx.stroke()
                                    }
                                }

                                // Rüzgar hız eğrisi + noktalar + saat ayraçları
                                Canvas {
                                    id: windCurve
                                    visible: root.hourlyMode === 2
                                    width: hourlyContent.width
                                    height: hourlyContent.height
                                    property var speeds: root.windSpeeds
                                    property var slots: root.buildSlots(2)
                                    onSpeedsChanged: requestPaint()
                                    onSlotsChanged: requestPaint()
                                    onWidthChanged: requestPaint()
                                    onHeightChanged: requestPaint()
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        var s = speeds || []
                                        var sl = slots || []
                                        if (s.length < 2) return
                                        var cw = 74
                                        // dikey kesikli saat ayraçları
                                        ctx.strokeStyle = "#2A2A30"
                                        ctx.lineWidth = 1
                                        ctx.setLineDash([2, 4])
                                        for (var i = 1; i < s.length; i++) {
                                            ctx.beginPath()
                                            ctx.moveTo(i * cw, 4)
                                            ctx.lineTo(i * cw, height - 4)
                                            ctx.stroke()
                                        }
                                        ctx.setLineDash([])
                                        var mn = Math.min.apply(null, s)
                                        var mx = Math.max.apply(null, s)
                                        var lo = mn - 2
                                        var hi = mx + 2
                                        if (hi - lo < 4) hi = lo + 4
                                        var topY = height - 54
                                        var botY = height - 10
                                        var pts = []
                                        for (var j = 0; j < s.length; j++) {
                                            pts.push({
                                                x: (j + 0.5) * cw,
                                                y: botY - ((s[j] - lo) / (hi - lo)) * (botY - topY)
                                            })
                                        }
                                        var strokePath = function() {
                                            ctx.beginPath()
                                            ctx.moveTo(pts[0].x, pts[0].y)
                                            for (var p = 1; p < pts.length; p++) {
                                                var midX = (pts[p - 1].x + pts[p].x) / 2
                                                var midY = (pts[p - 1].y + pts[p].y) / 2
                                                ctx.quadraticCurveTo(pts[p - 1].x, pts[p - 1].y, midX, midY)
                                            }
                                            ctx.lineTo(pts[pts.length - 1].x, pts[pts.length - 1].y)
                                        }
                                        var grad = ctx.createLinearGradient(0, 0, width, 0)
                                        grad.addColorStop(0, "#4FD1C5")
                                        grad.addColorStop(1, "#68D391")
                                        ctx.strokeStyle = grad
                                        ctx.lineWidth = 2.4
                                        ctx.lineCap = "round"
                                        ctx.lineJoin = "round"
                                        strokePath()
                                        ctx.stroke()
                                        var fill = ctx.createLinearGradient(0, topY, 0, botY)
                                        fill.addColorStop(0, "rgba(79,209,197,0.18)")
                                        fill.addColorStop(1, "rgba(79,209,197,0)")
                                        ctx.fillStyle = fill
                                        ctx.lineTo(pts[pts.length - 1].x, botY)
                                        ctx.lineTo(pts[0].x, botY)
                                        ctx.closePath()
                                        ctx.fill()
                                        // noktalar
                                        for (var d = 0; d < pts.length; d++) {
                                            if (sl[d] && sl[d].kind === "sunset") continue
                                            ctx.fillStyle = d === 0 ? "#FFFFFF" : "#68D391"
                                            ctx.beginPath()
                                            ctx.arc(pts[d].x, pts[d].y, d === 0 ? 3 : 2, 0, 2 * Math.PI)
                                            ctx.fill()
                                        }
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
                                                        source: root._meteoFill + (modelData.icon || "cloudy") + ".svg"
                                                        sourceSize.width: 56
                                                        sourceSize.height: 56
                                                        width: 28; height: 28
                                                        fillMode: Image.PreserveAspectFit
                                                    }
                                                    Image {
                                                        anchors.centerIn: parent
                                                        visible: modelData.kind === "sunset"
                                                        source: root._meteoFill + "sunset.svg"
                                                        sourceSize.width: 56
                                                        sourceSize.height: 56
                                                        width: 28; height: 28
                                                        fillMode: Image.PreserveAspectFit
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
                                            Item {
                                                visible: root.hourlyMode === 1
                                                anchors.fill: parent

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 3
                                                    text: modelData.label
                                                    color: index === 0 ? root._bright : root._muted
                                                    font.pixelSize: 10
                                                    font.bold: index === 0
                                                    font.family: root._font
                                                }

                                                Item {
                                                    visible: modelData.kind !== "sunset"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 24
                                                    width: 14; height: 44
                                                    Rectangle {
                                                        anchors.fill: parent
                                                        radius: 7
                                                        color: root._track
                                                    }
                                                    Rectangle {
                                                        anchors.bottom: parent.bottom
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        width: 14
                                                        height: modelData.rain > 0
                                                            ? Math.max(5, parent.height * Math.min(1, modelData.rain / 100)) : 0
                                                        radius: 7
                                                        gradient: Gradient {
                                                            GradientStop { position: 0.0; color: "#64D2FF" }
                                                            GradientStop { position: 1.0; color: "#0A84FF" }
                                                        }
                                                    }
                                                }
                                                Row {
                                                    visible: modelData.kind !== "sunset"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 72
                                                    spacing: 2
                                                    ColorizedIcon {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        source: root._icons + "ui-rain-solid.svg"
                                                        iconSize: 8
                                                        iconColor: root._blue
                                                    }
                                                    Text {
                                                        text: "%" + modelData.rain
                                                        color: root._blue
                                                        font.pixelSize: 9
                                                        font.bold: true
                                                        font.family: root._font
                                                    }
                                                }
                                                Image {
                                                    visible: modelData.kind === "sunset"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 20
                                                    source: root._meteoFill + "sunset.svg"
                                                    sourceSize.width: 52
                                                    sourceSize.height: 52
                                                    width: 26; height: 26
                                                    fillMode: Image.PreserveAspectFit
                                                }
                                                Text {
                                                    visible: modelData.kind === "sunset"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 50
                                                    text: "Batış"
                                                    color: root._muted
                                                    font.pixelSize: 9
                                                    font.family: root._font
                                                }
                                            }

                                            // ---- RÜZGAR ----
                                            Item {
                                                visible: root.hourlyMode === 2
                                                anchors.fill: parent

                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 4
                                                    text: modelData.label
                                                    color: index === 0 ? root._bright : root._muted
                                                    font.pixelSize: 10
                                                    font.bold: index === 0
                                                    font.family: root._font
                                                }
                                                Column {
                                                    visible: modelData.kind !== "sunset"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 22
                                                    spacing: 0
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: modelData.wind
                                                        color: root._bright
                                                        font.pixelSize: 15
                                                        font.bold: true
                                                        font.family: root._font
                                                    }
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: "km/sa"
                                                        color: root._muted
                                                        font.pixelSize: 8
                                                        font.family: root._font
                                                    }
                                                }
                                                Image {
                                                    visible: modelData.kind === "sunset"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 16
                                                    source: root._meteoFill + "sunset.svg"
                                                    sourceSize.width: 52
                                                    sourceSize.height: 52
                                                    width: 26; height: 26
                                                    fillMode: Image.PreserveAspectFit
                                                }
                                                Text {
                                                    visible: modelData.kind === "sunset"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 46
                                                    text: "Batış"
                                                    color: root._muted
                                                    font.pixelSize: 9
                                                    font.family: root._font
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

                        // Kenar fade maskeleri (uçlarda gizlenir)
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 26
                            opacity: hourlyFlick.contentX > 1 ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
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
                            opacity: hourlyFlick.contentX < Math.max(0, hourlyFlick.contentWidth - hourlyFlick.width) - 1 ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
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
                x: 14; y: 0; width: 278; height: 284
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
                                            source: root._meteoFill + (modelData.icon || "cloudy") + ".svg"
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

            // Yağış haritası (~%47) — karanlık etiketsiz taban + radar
            Rectangle {
                x: 300; y: 0; width: 246; height: 284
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
                                && pt.x > 12 && pt.x < mapClip.width - 45
                                && pt.y > 36 && pt.y < mapClip.height - 18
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

                // Başlık çipi (seçili şehir + harita)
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
                        text: WeatherService.city + " · YAĞIŞ"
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
                x: 1
                y: 31
                columns: 5
                columnSpacing: 2
                rowSpacing: 2

                // 1) HİSSEDİLEN
                Rectangle {
                    width: 110; height: 110; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 12
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-thermometer.svg"
                                iconSize: 12; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "HİSSEDİLEN"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            Layout.topMargin: 4
                            text: WeatherService.feelsLikeFormatted
                            color: root._bright; font.pixelSize: 18; font.bold: true; font.family: root._font
                        }
                        RowLayout {
                            Layout.topMargin: 1
                            spacing: 4
                            Text {
                                text: "Gerçek " + WeatherService.tempFormatted
                                color: root._muted; font.pixelSize: 8; font.family: root._font
                            }
                            Rectangle {
                                width: diffText.implicitWidth + 10
                                height: 14; radius: 7
                                color: root.feelsDiff === 0 ? "#332A2A30"
                                    : (root.feelsDiff < 0 ? "#3363B3ED" : "#33F6AD55")
                                Text {
                                    id: diffText
                                    anchors.centerIn: parent
                                    text: root.feelsDiff === 0 ? "0\u00B0"
                                        : ((root.feelsDiff > 0 ? "↑" : "↓") + Math.abs(root.feelsDiff) + "\u00B0")
                                    color: root.feelsDiff === 0 ? root._muted
                                        : (root.feelsDiff < 0 ? root._blue : root._orange)
                                    font.pixelSize: 8; font.bold: true; font.family: root._font
                                }
                            }
                        }
                        // İnce karşılaştırma çubuğu (gerçek ↔ hissedilen)
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 6
                            Layout.topMargin: 2
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width; height: 3; radius: 1.5
                                color: root._track
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: parent.width / 2
                                width: 1; height: 5
                                color: "#4A4A52"
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                readonly property real off: Math.max(-1, Math.min(1, root.feelsDiff / 5)) * (parent.width / 2 - 3)
                                x: off < 0 ? parent.width / 2 + off : parent.width / 2
                                width: Math.abs(off)
                                height: 3; radius: 1.5
                                color: root.feelsDiff < 0 ? root._blue : root._orange
                                visible: root.feelsDiff !== 0
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                readonly property real off: Math.max(-1, Math.min(1, root.feelsDiff / 5)) * (parent.width / 2 - 3)
                                x: parent.width / 2 + off - width / 2
                                width: 5; height: 5; radius: 2.5
                                color: "#FFFFFF"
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

                // 2) UV
                Rectangle {
                    width: 110; height: 110; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 12
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-uv.svg"
                                iconSize: 12; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "UV"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        RowLayout {
                            Layout.topMargin: 4
                            spacing: 3
                            Text {
                                text: WeatherService.uvIndex
                                color: root._bright; font.pixelSize: 18; font.bold: true; font.family: root._font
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
                            Layout.topMargin: 2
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

                // 3) RÜZGAR — dış halkada kesilmiş ok + ferah K/D/G/B
                Rectangle {
                    width: 110; height: 110; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 12
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-wind.svg"
                                iconSize: 12; iconColor: root._muted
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
                                width: 62; height: 62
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
                                        var r1 = 26, r2 = (i % 3 === 0) ? 30 : 28
                                        ctx.beginPath()
                                        ctx.moveTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1)
                                        ctx.lineTo(cx + Math.cos(a) * r2, cy + Math.sin(a) * r2)
                                        ctx.stroke()
                                    }
                                    ctx.fillStyle = textColor
                                    ctx.font = "bold 8px " + fontName
                                    ctx.textAlign = "center"
                                    ctx.textBaseline = "middle"
                                    ctx.fillText("K", cx, cy - 19)
                                    ctx.fillText("D", cx + 19, cy)
                                    ctx.fillText("G", cx, cy + 19)
                                    ctx.fillText("B", cx - 19, cy)
                                    // Ok yalnız dış halkada (metin çevresinde kesik)
                                    var rad = (deg - 90) * Math.PI / 180
                                    var rTail = 22, rTip = 28.5
                                    var x0 = cx + Math.cos(rad) * rTail, y0 = cy + Math.sin(rad) * rTail
                                    var x1 = cx + Math.cos(rad) * rTip, y1 = cy + Math.sin(rad) * rTip
                                    ctx.strokeStyle = arrowColor
                                    ctx.lineWidth = 2
                                    ctx.lineCap = "round"
                                    ctx.beginPath()
                                    ctx.moveTo(x0, y0)
                                    ctx.lineTo(x1, y1)
                                    ctx.stroke()
                                    var px = -Math.sin(rad), py = Math.cos(rad)
                                    ctx.fillStyle = arrowColor
                                    ctx.beginPath()
                                    ctx.moveTo(x1 + Math.cos(rad) * 3, y1 + Math.sin(rad) * 3)
                                    ctx.lineTo(x1 - Math.cos(rad) * 1 + px * 3, y1 - Math.sin(rad) * 1 + py * 3)
                                    ctx.lineTo(x1 - Math.cos(rad) * 1 - px * 3, y1 - Math.sin(rad) * 1 - py * 3)
                                    ctx.closePath()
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

                // 4) AY EVRESİ — dairesel maskeli, kenarı karta yumuşak geçen ay
                Rectangle {
                    width: 110; height: 110; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 12
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-moon.svg"
                                iconSize: 12; iconColor: root._muted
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
                                width: 42; height: 42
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
                                    radius: 21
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
                                    saturation: 0.0
                                }
                                RadialGradient {
                                    anchors.fill: parent
                                    gradient: Gradient {
                                        GradientStop { position: 0.68; color: "transparent" }
                                        GradientStop { position: 1.0; color: root._card }
                                    }
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: WeatherService.moonPhaseTR
                            color: root._bright; font.pixelSize: 9; font.bold: true; font.family: root._font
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

                // 5) GÜN BATIMI — üstü parlak / altı soluk sinüs + ufuk; doğuş en altta
                Rectangle {
                    width: 110; height: 110; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 12
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-sunset.svg"
                                iconSize: 12; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "GÜN BATIMI"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            Layout.topMargin: 3
                            text: WeatherService.sunset24h
                            color: root._bright; font.pixelSize: 18; font.bold: true; font.family: root._font
                        }
                        Canvas {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            property real phase: WeatherService.isDay
                                ? Math.max(0, Math.min(1, WeatherService.sunProgress)) * 0.5
                                : 0.5 + Math.max(0, Math.min(1, WeatherService.nightProgress)) * 0.5
                            property bool day: WeatherService.isDay
                            onPhaseChanged: requestPaint()
                            onDayChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                var cy = height / 2
                                var amp = height / 2 - 3
                                ctx.strokeStyle = "#2E2E36"
                                ctx.lineWidth = 1
                                ctx.beginPath()
                                ctx.moveTo(1, cy)
                                ctx.lineTo(width - 1, cy)
                                ctx.stroke()
                                var n = 48
                                for (var i = 0; i < n; i++) {
                                    var t0 = i / n, t1 = (i + 1) / n
                                    var x0 = 2 + t0 * (width - 4), x1 = 2 + t1 * (width - 4)
                                    var y0 = cy - amp * Math.sin(t0 * 2 * Math.PI)
                                    var y1 = cy - amp * Math.sin(t1 * 2 * Math.PI)
                                    var above = ((y0 + y1) / 2) < cy
                                    ctx.strokeStyle = above ? "#FFFFFF" : "#4A4A52"
                                    ctx.lineWidth = above ? 2.2 : 1.4
                                    ctx.lineCap = "round"
                                    ctx.beginPath()
                                    ctx.moveTo(x0, y0)
                                    ctx.lineTo(x1, y1)
                                    ctx.stroke()
                                }
                                var px = 2 + phase * (width - 4)
                                var py = cy - amp * Math.sin(phase * 2 * Math.PI)
                                var aboveDot = py < cy
                                ctx.fillStyle = aboveDot ? "#FFFFFF" : "#66E4E4E8"
                                ctx.beginPath()
                                ctx.arc(px, py, 3, 0, 2 * Math.PI)
                                ctx.fill()
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: "Doğuş " + WeatherService.sunrise24h
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                        }
                    }
                }

                // 6) ORTALAMA — dereceler sağa yaslı
                Rectangle {
                    width: 110; height: 110; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 12
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-average.svg"
                                iconSize: 12; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "ORTALAMA"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            Layout.topMargin: 4
                            text: (root.todayDiff > 0 ? "+" : "") + root.todayDiff + "\u00B0"
                            color: root._bright; font.pixelSize: 18; font.bold: true; font.family: root._font
                        }
                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: 1
                            text: root.todayDiff > 0 ? "Günlük ort. üstü"
                                : (root.todayDiff < 0 ? "Günlük ort. altı" : "Günlük ortalamada")
                            color: root._muted; font.pixelSize: 8; font.family: root._font
                            elide: Text.ElideRight
                        }
                        Item { Layout.fillHeight: true }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: "Bugün Y:"
                                color: root._muted; font.pixelSize: 8; font.family: root._font
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: (root.weekDays.length > 0 ? root.weekDays[0].max : "-") + "\u00B0"
                                color: root._text; font.pixelSize: 8; font.bold: true; font.family: root._font
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: "Ort. Y:"
                                color: root._muted; font.pixelSize: 8; font.family: root._font
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: WeatherService.avgHigh + "\u00B0"
                                color: root._text; font.pixelSize: 8; font.bold: true; font.family: root._font
                            }
                        }
                    }
                }

                // 7) YAĞIŞ
                Rectangle {
                    width: 110; height: 110; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 12
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-rain.svg"
                                iconSize: 12; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "YAĞIŞ"
                                color: root._muted; font.pixelSize: 8; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            Layout.topMargin: 4
                            text: WeatherService.precipLast6hText
                            color: root._bright; font.pixelSize: 17; font.bold: true; font.family: root._font
                        }
                        Text {
                            Layout.topMargin: 1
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
                    icon: "ui-eye"
                    label: "GÖRÜŞ"
                    value: WeatherService.visibility
                    unit: "km"
                    sub: WeatherService.visibilityDesc
                }

                // 9) NEM
                WeatherMetric {
                    theme: root.theme
                    icon: "ui-humidity"
                    label: "NEM"
                    value: "%" + WeatherService.humidity
                    sub: "Çiy noktası şu an " + WeatherService.dewPoint + "\u00B0"
                }

                // 10) BASINÇ — büyük yay kadranı, ortada ok + 1.014 hPa, altta Düşük/Yüksek
                Rectangle {
                    width: 110; height: 110; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 12
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-pressure.svg"
                                iconSize: 12; iconColor: root._muted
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
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: parent.top
                                width: 86; height: 60
                                property real value: Number(WeatherService.pressure) || 1013
                                property color trackColor: "#3A3A42"
                                property color activeColor: root._bright
                                onValueChanged: requestPaint()
                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    var cx = width / 2, cy = 32
                                    var r = 24
                                    var start = Math.PI * 0.75
                                    var sweep = Math.PI * 1.5
                                    var frac = Math.max(0, Math.min(1, (value - 980) / 60))
                                    var n = 36
                                    for (var i = 0; i <= n; i++) {
                                        var t = i / n
                                        var a = start + sweep * t
                                        var active = t <= frac
                                        ctx.strokeStyle = active ? activeColor : trackColor
                                        ctx.lineWidth = active ? 2 : 1.2
                                        var r1 = r + 4
                                        var r2 = r - (active ? 1 : 0)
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
                                    font.pixelSize: 9
                                    font.bold: true
                                    font.family: root._font
                                }
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 1
                                    Text {
                                        text: root.formatPressure(WeatherService.pressure)
                                        color: root._bright
                                        font.pixelSize: 11
                                        font.bold: true
                                        font.family: root._font
                                    }
                                    Text {
                                        text: "hPa"
                                        color: root._muted
                                        font.pixelSize: 7
                                        font.family: root._font
                                        Layout.alignment: Qt.AlignBottom
                                        Layout.bottomMargin: 1
                                    }
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                text: "Düşük"
                                color: root._muted; font.pixelSize: 8; font.family: root._font
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: "Yüksek"
                                color: root._muted; font.pixelSize: 8; font.family: root._font
                            }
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
