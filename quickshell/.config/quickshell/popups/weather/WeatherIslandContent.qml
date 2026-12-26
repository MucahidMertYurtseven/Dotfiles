// ============================================================
// HAVA DURUMU — 640×360, 3 sayfalı bento panel (Apple Weather düzeni)
// 0: Bugün — ortada arka plansız sıcaklık, saatlik Flickable + mod kapsülü
// 1: 7 günlük tahmin + karanlık yağış haritası
// 2: 4×2 kare (144×144) detay kartları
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
    property bool islandVisible: true
    property bool _weekLoaded: false
    property bool _detailsLoaded: false
    property int hourlyMode: 0   // 0 Durum, 1 Yağış, 2 Rüzgar
    readonly property real cardSize: 144
    readonly property real slotW: 78
    readonly property real sideMargin: 14
    readonly property real contentBottomY: 328
    readonly property int motionDuration: 360
    readonly property real motionOvershoot: 0.25
    readonly property real hourlyWheelPixels: 78

    property int pageFrom: 0
    property int pageDir: 0
    property int pageCurrent: 0
    property real pageProgress: 1
    property bool pageAnimating: false
    property int hourlyFrom: 0
    property int hourlyCurrent: 0
    property real hourlyInProgress: 1
    property real hourlyOutProgress: 1
    property bool hourlyAnimating: false
    property real hourlyTargetX: -1

    onPageChanged: {
        if (page === pageCurrent) return
        pageFrom = pageCurrent
        pageDir = page > pageCurrent ? 1 : -1
        pageCurrent = page
        pageProgress = 0
        pageAnimating = true
        pageAnim.restart()
    }
    onHourlyModeChanged: {
        if (hourlyMode === hourlyCurrent) return
        hourlyFrom = hourlyCurrent
        hourlyCurrent = hourlyMode
        hourlyInProgress = 0
        hourlyOutProgress = 0
        hourlyAnimating = true
        hourlyInAnim.restart()
        hourlyOutAnim.restart()
    }
    NumberAnimation {
        id: pageAnim
        target: root
        property: "pageProgress"
        from: 0; to: 1
        duration: root.motionDuration
        easing.type: Easing.OutBack
        easing.overshoot: root.motionOvershoot
        onFinished: {
            root.pageFrom = root.page
            root.pageAnimating = false
        }
    }
    NumberAnimation {
        id: hourlyInAnim
        target: root
        property: "hourlyInProgress"
        from: 0; to: 1
        duration: 300
        easing.type: Easing.OutBack
        easing.overshoot: 0.6
        onFinished: {
            root.hourlyFrom = root.hourlyMode
            root.hourlyAnimating = false
        }
    }
    NumberAnimation {
        id: hourlyOutAnim
        target: root
        property: "hourlyOutProgress"
        from: 0; to: 1
        duration: 130
        easing.type: Easing.OutCubic
    }
    Component.onCompleted: {
        root.pageFrom = root.page
        root.pageCurrent = root.page
        root.pageProgress = 1
        root.pageAnimating = false
        pageAnim.stop()
        root.hourlyFrom = root.hourlyMode
        root.hourlyCurrent = root.hourlyMode
        root.hourlyInProgress = 1
        root.hourlyOutProgress = 1
        root.hourlyAnimating = false
        hourlyInAnim.stop()
        hourlyOutAnim.stop()
        Qt.callLater(function() {
            if (hourlyFlick) {
                hourlyFlick.contentX = 0
                root.hourlyTargetX = 0
            }
        })
    }

    function pageX(i) {
        if (root.pageAnimating) {
            if (i === root.page) return root.pageDir * root.width * (1 - root.pageProgress)
            if (i === root.pageFrom) return -root.pageDir * root.width * root.pageProgress
            return root.pageDir * root.width
        }
        return i === root.page ? 0 : (i < root.page ? -root.width : root.width)
    }
    function pageOpacity(i) {
        if (root.pageAnimating) {
            var p = Math.max(0, Math.min(1, root.pageProgress))
            if (i === root.page) return 0.55 + 0.45 * p
            if (i === root.pageFrom) return 1.0 - 0.45 * p
            return 0
        }
        return i === root.page ? 1 : 0
    }
    function pageVisible(i) {
        return root.pageAnimating ? (i === root.page || i === root.pageFrom) : i === root.page
    }
    function tabOpacity(mode) {
        if (!root.hourlyAnimating) return mode === root.hourlyMode ? 1 : 0
        if (mode === root.hourlyMode)
            return root.hourlyFrom === mode ? 1 : Math.max(0, Math.min(1, root.hourlyInProgress))
        if (mode === root.hourlyFrom)
            return Math.max(0, 1 - Math.min(1, root.hourlyOutProgress))
        return 0
    }
    function tabScale(mode) {
        if (!root.hourlyAnimating) return 1
        if (mode === root.hourlyMode) return 0.96 + 0.04 * root.hourlyInProgress
        return 1
    }
    function tabVisible(mode) {
        return root.hourlyAnimating ? (mode === root.hourlyMode || mode === root.hourlyFrom) : mode === root.hourlyMode
    }

    implicitWidth: 640
    implicitHeight: 360

    readonly property color _card: theme ? theme.empty : "#131315"
    readonly property color _raised: theme ? theme.hover : "#1E1E20"
    readonly property color _selected: "#2C2C2F"
    readonly property color _track: "#262628"
    readonly property color _text: theme ? theme.text : "#D4D4D4"
    readonly property color _bright: theme ? theme.accentBright : "#E6E6E6"
    readonly property color _muted: theme ? theme.textMuted : "#9C9C9E"
    readonly property color _ice: "#7DD3FC"
    readonly property color _blue: "#7DD3FC"
    readonly property color _cyan: "#7DD3FC"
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
    readonly property string hourlySubtitle: root.hourlyMode === 1 ? "Yağış ihtimali (%)"
        : (root.hourlyMode === 2 ? "Hız (km/sa) · Hamleler" : "Sıcaklık (°C)")
    readonly property bool radarLive: (WeatherService.mapTiles || []).length > 0
        && !WeatherService.radarStale && !WeatherService.offline
    readonly property real moonIllumFrac: Math.max(0, Math.min(1, (parseFloat(WeatherService.moonIllum) || 0) / 100))
    readonly property bool moonWaning: {
        var slug = String(WeatherService.moonPhaseSlug || "")
        return slug.indexOf("waning") >= 0 || slug === "moon-last-quarter"
    }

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
        var z = WeatherService.mapTileZ || 7
        var n = Math.pow(2, z)
        var wx = (lon + 180) / 360 * n
        var latr = lat * Math.PI / 180
        var wy = (1 - Math.log(Math.tan(latr) + 1 / Math.cos(latr)) / Math.PI) / 2 * n
        // Harita alanı sabit 282×300 (pageWeek içindeki mapClip ile aynı).
        var mw = 282
        var mh = 300
        return {
            x: mw / 2 + (wx - WeatherService.mapCenterX) * 256,
            y: mh / 2 + (wy - WeatherService.mapCenterY) * 256
        }
    }

    function parseHM(v) {
        var m = /^(\d{1,2}):(\d{2})$/.exec(String(v || ""))
        return m ? parseInt(m[1]) * 60 + parseInt(m[2]) : -1
    }

    function isWetIcon(icon) {
        var s = String(icon || "")
        return s.indexOf("rain") >= 0 || s.indexOf("drizzle") >= 0
            || s.indexOf("sleet") >= 0 || s.indexOf("snow") >= 0
            || s.indexOf("thunder") >= 0
    }

    // Sıcaklık → renk (mavi/camgöbeği → yeşil → sarı); 6–8° bandı mavi-camgöbeği
    function tempColor(t) {
        var span = Math.max(1, root.weekMax - root.weekMin)
        var f = Math.max(0, Math.min(1, (t - root.weekMin) / span))
        var stops = [
            [0.0, 125, 211, 252],   // #7DD3FC buz mavisi
            [0.5, 214, 218, 224],   // soluk nötr / kırık beyaz
            [1.0, 251, 191, 36]     // #FBBF24 sıcak amber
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

    // Yatay saatlik şerit: dikey tekerlek ve yatay trackpad hareketi; güvenli clamp + kısa animasyon.
    function applyHourlyWheel(event) {
        var ax = event.angleDelta ? event.angleDelta.x : 0
        var ay = event.angleDelta ? event.angleDelta.y : 0
        var px = event.pixelDelta ? event.pixelDelta.x : 0
        var py = event.pixelDelta ? event.pixelDelta.y : 0
        var dx = 0
        if (Math.abs(ax) >= 60) {
            dx = (ax / 120) * root.hourlyWheelPixels
        } else if (px !== 0) {
            dx = px
        } else if (Math.abs(ay) >= 60) {
            dx = -(ay / 120) * root.hourlyWheelPixels
        } else if (py !== 0) {
            dx = -py
        } else if (ax !== 0) {
            dx = Math.sign(ax) * root.hourlyWheelPixels
        } else if (ay !== 0) {
            dx = -Math.sign(ay) * root.hourlyWheelPixels
        }
        if (dx !== 0 && hourlyFlick) {
            var maxX = Math.max(0, hourlyFlick.contentWidth - hourlyFlick.width)
            var base = hourlyWheelAnim.running ? root.hourlyTargetX : hourlyFlick.contentX
            if (base < 0 || base > maxX) base = hourlyFlick.contentX
            var target = Math.max(0, Math.min(maxX, base + dx))
            root.hourlyTargetX = target
            hourlyWheelAnim.stop()
            hourlyWheelAnim.from = hourlyFlick.contentX
            hourlyWheelAnim.to = target
            hourlyWheelAnim.start()
        }
        if (event) event.accepted = true
    }

    NumberAnimation {
        id: hourlyWheelAnim
        target: hourlyFlick
        property: "contentX"
        duration: 220
        easing.type: Easing.OutCubic
    }

    // Saatlik dilimler: Şimdi + 24 saat; gün batımı ve ertesi sabah gün doğumu sırayla eklenir
    function buildSlots(mode) {
        var out = []
        var h = WeatherService.hourly || []
        var now = new Date()
        var nowMin = now.getHours() * 60 + now.getMinutes()
        var baseMin = h.length > 0 ? root.parseHM(h[0].time) : -1
        if (baseMin < 0) baseMin = Math.floor(nowMin / 60) * 60
        var nowOffset = nowMin - baseMin
        if (nowOffset < 0) nowOffset += 1440

        var nowRain = Number(WeatherService.rainChance) || 0
        var nowIcon = WeatherService.icon
        var nowWet = nowRain >= 15
        if (!nowWet) {
            if (root.isWetIcon(nowIcon)) nowIcon = WeatherService.isDay ? "cloudy" : "overcast-night"
        } else if (!root.isWetIcon(nowIcon)) {
            nowIcon = "rain"
        }
        out.push({
            kind: "now", label: "Şimdi",
            temp: Number(WeatherService.temp) || 0,
            icon: nowIcon,
            rain: nowRain,
            wet: nowWet,
            wind: Number(WeatherService.windSpeed) || 0,
            gust: Number(WeatherService.windGust) || 0
        })

        var entries = []
        for (var i = 1; i < h.length; i++) {
            var rel = i * 60 - nowOffset
            if (rel <= 0) continue
            var r = Number(h[i].rainChance) || 0
            entries.push({
                rel: rel,
                slot: {
                    kind: "hour", label: String(h[i].time || ""),
                    temp: Number(h[i].temp) || 0,
                    icon: h[i].icon || "cloudy",
                    rain: r,
                    wet: r >= 15,
                    wind: Number(h[i].wind) || 0,
                    gust: Number(h[i].gust) || 0
                }
            })
        }

        function addEvent(min, kind, icon, label) {
            if (min < 0) return
            var erel = min - nowMin
            if (erel <= 0) erel += 1440
            if (erel > 24 * 60) return
            entries.push({
                rel: erel,
                slot: {
                    kind: kind, label: label, icon: icon,
                    temp: 0, rain: 0, wet: false, wind: 0, gust: 0
                }
            })
        }
        addEvent(root.parseHM(WeatherService.sunset24h), "sunset", "sunset", WeatherService.sunset24h)
        addEvent(root.parseHM(WeatherService.sunrise24h), "sunrise", "sunrise", WeatherService.sunrise24h)

        entries.sort(function(a, b) {
            if (a.rel !== b.rel) return a.rel - b.rel
            return a.slot.kind === "hour" ? -1 : 1
        })
        for (var k = 0; k < entries.length; k++) out.push(entries[k].slot)
        return out
    }

    readonly property var hourlySlots: buildSlots(root.hourlyMode)

    readonly property var windSpeeds: {
        var s = root.hourlySlots
        var arr = []
        var last = 0
        for (var i = 0; i < s.length; i++) {
            if (s[i].kind === "sunset" || s[i].kind === "sunrise") {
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
        x: 0; y: 0
        width: 640; height: root.contentBottomY
        clip: true

        // ================= SAYFA 0: BUGÜN + SAATLİK =================
        Item {
            id: pageToday
            width: parent.width; height: parent.height; y: 0
            visible: root.pageVisible(0)
            enabled: root.page === 0
            opacity: root.pageOpacity(0)
            x: root.pageX(0)
            z: (root.pageAnimating && root.page === 0) ? 1 : 0

            // Hero — tutamaç altından saatlik kartın üstüne (y=16..180), sıkı dikey ortalanmış
            Item {
                x: root.sideMargin; y: 16; width: 612; height: 164

                Column {
                    anchors.centerIn: parent
                    width: parent.width
                    spacing: 0

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: 17
                        verticalAlignment: Text.AlignVCenter
                        text: WeatherService.city
                        color: root._bright
                        font.pixelSize: 16
                        font.bold: true
                        font.family: root._font
                    }
                    Item { width: 1; height: 2 }
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: tempDigits.implicitWidth
                        height: 50
                        Text {
                            id: tempDigits
                            anchors.centerIn: parent
                            text: WeatherService.temp
                            color: root._bright
                            font.pixelSize: 60
                            font.bold: true
                            font.family: root._font
                        }
                        Text {
                            anchors.left: tempDigits.right
                            anchors.leftMargin: 2
                            y: 0
                            height: 50
                            verticalAlignment: Text.AlignVCenter
                            text: "\u00B0"
                            color: root._bright
                            font.pixelSize: 60
                            font.bold: true
                            font.family: root._font
                        }
                    }
                    Item { width: 1; height: 8 }
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: conditionRow.implicitWidth
                        height: 22
                        RowLayout {
                            id: conditionRow
                            anchors.centerIn: parent
                            spacing: 4
                            Image {
                                source: root._meteoFill + WeatherService.icon + ".svg"
                                sourceSize.width: 60
                                sourceSize.height: 60
                                width: 22; height: 22
                                fillMode: Image.PreserveAspectFit
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Text {
                                text: WeatherService.desc
                                color: root._text
                                font.pixelSize: 12
                                font.bold: true
                                font.family: root._font
                            }
                            Text {
                                Layout.leftMargin: 4
                                text: "· Hissedilen " + WeatherService.feelsLikeFormatted
                                color: root._muted
                                font.pixelSize: 9
                                font.family: root._font
                            }
                        }
                    }
                    Item { width: 1; height: 6 }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: 12
                        verticalAlignment: Text.AlignVCenter
                        text: WeatherService.forecastMinMax
                        color: root._muted
                        font.pixelSize: 9
                        font.family: root._font
                    }
                }
            }

            // Saatlik tahmin — kompakt kart, yatay kaydırılabilir (y=180..328)
            Rectangle {
                x: root.sideMargin; y: 180; width: 612; height: 148
                radius: 16
                color: root._card

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 4

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26

                        ColumnLayout {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 0
                            Text {
                                text: root.hourlyTitle
                                color: root._muted
                                font.pixelSize: 10
                                font.bold: true
                                font.letterSpacing: 0.6
                                font.family: root._font
                            }
                            Text {
                                text: root.hourlySubtitle
                                color: root._muted
                                opacity: 0.75
                                font.pixelSize: 9
                                font.family: root._font
                            }
                        }

                        // Durum / Yağış / Rüzgar kapsülü — kartın sağ üst köşesinde
                        Rectangle {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            width: 112; height: 28; radius: 14
                            color: root._raised

                            Repeater {
                                model: ["ui-cloud-solid", "ui-rain-solid", "ui-wind-solid"]
                                Rectangle {
                                    x: 2 + index * 36
                                    y: 2
                                    width: 34; height: 24; radius: 12
                                    color: root.hourlyMode === index ? root._selected : "transparent"
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    ColorizedIcon {
                                        anchors.centerIn: parent
                                        source: root._icons + modelData + ".svg"
                                        iconSize: 16
                                        iconColor: root.hourlyMode === index ? "#FFFFFF" : "#8E929B"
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
                            onMovementStarted: {
                                root.hourlyTargetX = hourlyFlick.contentX
                                hourlyWheelAnim.stop()
                            }
                            onFlickStarted: {
                                root.hourlyTargetX = hourlyFlick.contentX
                                hourlyWheelAnim.stop()
                            }
                            onMovementEnded: root.hourlyTargetX = hourlyFlick.contentX

                            Item {
                                id: hourlyContent
                                width: root.slotW * root.hourlySlots.length
                                height: hourlyFlick.height

                                // "Şimdi" arka plan vurgusu (en altta)
                                Rectangle {
                                    x: 1; y: 1
                                    width: root.slotW - 2; height: hourlyContent.height - 2
                                    radius: 14
                                    color: root._raised
                                }

                                // Yağış sekmesi: tüm sütunlar boyunca tek ince kesikli taban çizgisi
                                Canvas {
                                    id: precipBaseline
                                    opacity: root.tabOpacity(1)
                                    visible: root.tabVisible(1)
                                    width: hourlyContent.width
                                    height: hourlyContent.height
                                    onWidthChanged: requestPaint()
                                    onHeightChanged: requestPaint()
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        ctx.strokeStyle = "#3A3A42"
                                        ctx.lineWidth = 1
                                        ctx.setLineDash([3, 4])
                                        ctx.beginPath()
                                        ctx.moveTo(0, 70)
                                        ctx.lineTo(width, 70)
                                        ctx.stroke()
                                        ctx.setLineDash([])
                                    }
                                }

                                // Rüzgar hız eğrisi + noktalar + saat ayraçları
                                Canvas {
                                    id: windCurve
                                    opacity: root.tabOpacity(2)
                                    visible: root.tabVisible(2)
                                    width: hourlyContent.width
                                    height: hourlyContent.height
                                    property var speeds: root.windSpeeds
                                    property var slots: root.hourlySlots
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
                                        var cw = root.slotW
                                        // dikey kesikli saat ayraçları
                                        ctx.strokeStyle = "#2C2C2F"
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
                                        var topY = height - 40
                                        var botY = height - 8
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
                                        ctx.lineWidth = 2.2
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
                                            if (sl[d] && (sl[d].kind === "sunset" || sl[d].kind === "sunrise")) continue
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
                                        model: root.hourlySlots

                                        Item {
                                            width: root.slotW
                                            height: hourlyRow.height
                                            clip: true

                                            // ---- DURUM ----
                                            ColumnLayout {
                                                x: (parent.width - width) / 2
                                                opacity: root.tabOpacity(0)
                                                visible: root.tabVisible(0)
                                                scale: root.tabScale(0)
                                                transformOrigin: Item.Center
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - 4
                                                spacing: 2

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.label
                                                    color: modelData.kind === "now" ? root._bright
                                                        : (modelData.kind === "sunset" || modelData.kind === "sunrise"
                                                            ? root._text : root._muted)
                                                    font.pixelSize: 10
                                                    font.bold: modelData.kind === "now"
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                    elide: Text.ElideRight
                                                }
                                                Item {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 30
                                                    Image {
                                                        anchors.centerIn: parent
                                                        visible: modelData.kind === "now" || modelData.kind === "hour"
                                                        source: root._meteoFill + (modelData.icon || "cloudy") + ".svg"
                                                        sourceSize.width: 60
                                                        sourceSize.height: 60
                                                        width: 30; height: 30
                                                        fillMode: Image.PreserveAspectFit
                                                    }
                                                    Image {
                                                        anchors.centerIn: parent
                                                        visible: modelData.kind === "sunset" || modelData.kind === "sunrise"
                                                        source: root._meteoFill
                                                            + (modelData.kind === "sunrise" ? "sunrise.svg" : "sunset.svg")
                                                        sourceSize.width: 60
                                                        sourceSize.height: 60
                                                        width: 30; height: 30
                                                        fillMode: Image.PreserveAspectFit
                                                    }
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.kind === "sunset" ? "Batış"
                                                        : (modelData.kind === "sunrise" ? "Doğuş"
                                                            : ((modelData.wet && modelData.rain > 0)
                                                                ? "%" + modelData.rain : " "))
                                                    color: (modelData.kind === "sunset" || modelData.kind === "sunrise")
                                                        ? root._muted : root._blue
                                                    font.pixelSize: 9
                                                    font.bold: modelData.wet && modelData.rain > 0
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: (modelData.kind === "sunset" || modelData.kind === "sunrise")
                                                        ? " " : modelData.temp + "\u00B0"
                                                    color: root._bright
                                                    font.pixelSize: 16
                                                    font.bold: true
                                                    font.family: root._font
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                            }

                                            // ---- YAĞIŞ — geniş blok barlar ----
                                            Item {
                                                opacity: root.tabOpacity(1)
                                                visible: root.tabVisible(1)
                                                scale: root.tabScale(1)
                                                transformOrigin: Item.Center
                                                width: parent.width; height: parent.height; y: 0

                                                Text {
                                                    id: rainHourLabel
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 2
                                                    text: modelData.label
                                                    color: index === 0 ? root._bright : root._muted
                                                    font.pixelSize: 10
                                                    font.bold: index === 0
                                                    font.family: root._font
                                                }

                                                Item {
                                                    visible: modelData.kind === "now" || modelData.kind === "hour"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 18
                                                    width: 44; height: 52
                                                    Rectangle {
                                                        anchors.fill: parent
                                                        radius: 6
                                                        color: "#04FFFFFF"
                                                    }
                                                    Canvas {
                                                        anchors.bottom: parent.bottom
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        width: 44
                                                        height: modelData.rain >= 10
                                                            ? Math.max(3, 52 * Math.min(1, modelData.rain / 100)) : 0
                                                        visible: height > 0
                                                        onHeightChanged: requestPaint()
                                                        onPaint: {
                                                            var ctx = getContext("2d")
                                                            ctx.clearRect(0, 0, width, height)
                                                            var r = Math.min(6, height / 2)
                                                            ctx.fillStyle = "#D97DD3FC"
                                                            ctx.beginPath()
                                                            ctx.moveTo(0, height)
                                                            ctx.lineTo(0, r)
                                                            ctx.quadraticCurveTo(0, 0, r, 0)
                                                            ctx.lineTo(width - r, 0)
                                                            ctx.quadraticCurveTo(width, 0, width, r)
                                                            ctx.lineTo(width, height)
                                                            ctx.closePath()
                                                            ctx.fill()
                                                        }
                                                    }
                                                    Canvas {
                                                        anchors.fill: parent
                                                        onPaint: {
                                                            var ctx = getContext("2d")
                                                            ctx.clearRect(0, 0, width, height)
                                                            ctx.strokeStyle = "#12FFFFFF"
                                                            ctx.lineWidth = 0.8
                                                            ctx.setLineDash([2, 3])
                                                            var ys = [height / 3, height * 2 / 3]
                                                            for (var k = 0; k < ys.length; k++) {
                                                                ctx.beginPath()
                                                                ctx.moveTo(0, ys[k])
                                                                ctx.lineTo(width, ys[k])
                                                                ctx.stroke()
                                                            }
                                                            ctx.setLineDash([])
                                                        }
                                                    }
                                                }
                                                Row {
                                                    visible: (modelData.kind === "now" || modelData.kind === "hour")
                                                        && modelData.rain > 0
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 78
                                                    spacing: 2
                                                    ColorizedIcon {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        source: root._icons + "ui-rain-solid.svg"
                                                        iconSize: 9
                                                        iconColor: root._cyan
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
                                                    id: rainEventIcon
                                                    visible: modelData.kind === "sunset" || modelData.kind === "sunrise"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.top: rainHourLabel.bottom
                                                    anchors.topMargin: 3
                                                    source: root._meteoFill + (modelData.kind === "sunrise" ? "sunrise.svg" : "sunset.svg")
                                                    sourceSize.width: 56
                                                    sourceSize.height: 56
                                                    width: 28; height: 28
                                                    fillMode: Image.PreserveAspectFit
                                                }
                                                Text {
                                                    visible: modelData.kind === "sunset" || modelData.kind === "sunrise"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.top: rainEventIcon.bottom
                                                    anchors.topMargin: 2
                                                    text: modelData.kind === "sunrise" ? "Doğuş" : "Batış"
                                                    color: root._muted
                                                    font.pixelSize: 9
                                                    font.family: root._font
                                                }
                                            }

                                            // ---- RÜZGAR ----
                                            Item {
                                                opacity: root.tabOpacity(2)
                                                visible: root.tabVisible(2)
                                                scale: root.tabScale(2)
                                                transformOrigin: Item.Center
                                                width: parent.width; height: parent.height; y: 0

                                                Text {
                                                    id: windHourLabel
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 3
                                                    text: modelData.label
                                                    color: index === 0 ? root._bright : root._muted
                                                    font.pixelSize: 10
                                                    font.bold: index === 0
                                                    font.family: root._font
                                                }
                                                Column {
                                                    visible: modelData.kind === "now" || modelData.kind === "hour"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    y: 20
                                                    spacing: 0
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: modelData.wind
                                                        color: root._bright
                                                        font.pixelSize: 16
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
                                                    id: windEventIcon
                                                    visible: modelData.kind === "sunset" || modelData.kind === "sunrise"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.top: windHourLabel.bottom
                                                    anchors.topMargin: 2
                                                    source: root._meteoFill + (modelData.kind === "sunrise" ? "sunrise.svg" : "sunset.svg")
                                                    sourceSize.width: 40
                                                    sourceSize.height: 40
                                                    width: 20; height: 20
                                                    fillMode: Image.PreserveAspectFit
                                                }
                                                Text {
                                                    visible: modelData.kind === "sunset" || modelData.kind === "sunrise"
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.top: windEventIcon.bottom
                                                    anchors.topMargin: 2
                                                    text: modelData.kind === "sunrise" ? "Doğuş" : "Batış"
                                                    color: root._muted
                                                    font.pixelSize: 8
                                                    font.family: root._font
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                        }

                        // Gerçek Wayland wheel/trackpad olaylarını Flickable üstünde yakala.
                        // acceptedButtons: NoButton -> tıklama/sürükleme/hover alttaki Flickable'a geçer.
                        MouseArea {
                            anchors.fill: parent
                            z: 100
                            acceptedButtons: Qt.NoButton
                            hoverEnabled: false
                            onWheel: (wheel) => {
                                root.applyHourlyWheel(wheel)
                                wheel.accepted = true
                            }
                        }

                        // Kenar fade maskeleri (uçlarda gizlenir)
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 28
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
                            width: 28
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
        Loader {
            id: pageWeekLoader
            width: parent.width; height: parent.height; y: 0
            visible: root.pageVisible(1)
            enabled: root.page === 1
            opacity: root.pageOpacity(1)
            x: root.pageX(1)
            z: (root.pageAnimating && root.page === 1) ? 1 : 0
            active: root._weekLoaded || root.pageVisible(1) || root.page === 1
            onLoaded: Qt.callLater(function() { root._weekLoaded = true })
            sourceComponent: Item {
                id: pageWeek
                width: parent ? parent.width : 640
                height: parent ? parent.height : root.contentBottomY

            // 7 günlük tahmin
            Rectangle {
                x: root.sideMargin; y: 28; width: 322; height: 300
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
                                        Layout.preferredWidth: 44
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
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 34
                                        Layout.alignment: Qt.AlignVCenter
                                        Image {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 0
                                            source: root._meteoFill + (modelData.icon || "cloudy") + ".svg"
                                            sourceSize.width: 44
                                            sourceSize.height: 44
                                            width: 22; height: 22
                                            fillMode: Image.PreserveAspectFit
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 24
                                            text: (Number(modelData.rainChance) || 0) >= 15
                                                ? "%" + modelData.rainChance : ""
                                            color: root._blue
                                            font.pixelSize: 8
                                            font.bold: true
                                            font.family: root._font
                                        }
                                    }

                                    Text {
                                        Layout.preferredWidth: 22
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
                                            width: Math.max(6, Math.min(rangeTrack.width - x,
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
                                        Layout.preferredWidth: 22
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

            // Yağış haritası — karanlık etiketsiz taban + yalnızca radar katmanına blur
            Rectangle {
                x: 344; y: 28; width: 282; height: 300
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
                            model: root.radarLive ? (WeatherService.mapTiles || []) : []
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
                        visible: root.radarLive
                        source: radarLayer
                        blurEnabled: true
                        blur: 0.7
                        blurMax: 22
                        saturation: 0.2
                        colorization: 0.7
                        colorizationColor: "#5AC8FA"
                        opacity: 0.55
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: root.radarLive
                        color: "#225AC8FA"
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
                                && pt.x >= 8 && pt.x <= mapClip.width - 8
                                && pt.y >= 24 && pt.y <= mapClip.height - 30
                                && modelData.name !== WeatherService.city
                            x: pt.x
                            y: pt.y
                            Rectangle {
                                x: -2; y: -2
                                width: 4; height: 4; radius: 2
                                color: "#99E4E4E8"
                            }
                            Text {
                                x: pt.x > mapClip.width - 72 ? -implicitWidth - 5 : 5
                                y: -6
                                text: modelData.name
                                color: "#CCE4E4E8"
                                font.pixelSize: 9
                                font.bold: true
                                font.family: root._font
                            }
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
                                running: root.islandVisible && root.pageVisible(1)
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
                        spacing: 6
                        ColorizedIcon {
                            source: root._icons + "ui-map.svg"
                            iconSize: 28
                            iconColor: root._muted
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                        Text {
                            text: "Harita verisi yok"
                            color: root._muted
                            font.pixelSize: 10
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

                // Radar bilgisi / çevrimdışı rozeti
                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: 10
                    anchors.topMargin: 10
                    visible: (WeatherService.mapTiles || []).length > 0
                    width: radarBadgeText.implicitWidth + 18
                    height: 22; radius: 11
                    color: "#CC0A0A0C"
                    Text {
                        id: radarBadgeText
                        anchors.centerIn: parent
                        text: (WeatherService.offline || WeatherService.radarStale)
                            ? "Çevrimdışı · Son: " + WeatherService.radarTimeLabel
                            : "Son 2 saatlik radar"
                        color: (WeatherService.offline || WeatherService.radarStale)
                            ? root._orange : "#B3E4E4E8"
                        font.pixelSize: 8
                        font.bold: WeatherService.offline || WeatherService.radarStale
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
                    opacity: 0.45
                    font.pixelSize: 7
                    font.family: root._font
                }
            }

            }
        }

        // ================= SAYFA 2: 4×2 KARE DETAY KARTLARI =================
        Loader {
            id: pageDetailsLoader
            width: parent.width; height: parent.height; y: 0
            visible: root.pageVisible(2)
            enabled: root.page === 2
            opacity: root.pageOpacity(2)
            x: root.pageX(2)
            z: (root.pageAnimating && root.page === 2) ? 1 : 0
            active: root._detailsLoaded || root.pageVisible(2) || root.page === 2
            onLoaded: Qt.callLater(function() { root._detailsLoaded = true })
            sourceComponent: Item {
                id: pageDetails
                width: parent ? parent.width : 640
                height: parent ? parent.height : root.contentBottomY

            Grid {
                x: root.sideMargin
                y: 28
                columns: 4
                columnSpacing: 12
                rowSpacing: 12

                // 1) HİSSEDİLEN
                Rectangle {
                    width: root.cardSize; height: root.cardSize; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 12; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 13
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-thermometer.svg"
                                iconSize: 13; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "HİSSEDİLEN"
                                color: root._muted; font.pixelSize: 9; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            Layout.topMargin: 4
                            text: WeatherService.feelsLikeFormatted
                            color: root._bright; font.pixelSize: 21; font.bold: true; font.family: root._font
                        }
                        RowLayout {
                            Layout.topMargin: 1
                            spacing: 5
                            Text {
                                text: "Gerçek " + WeatherService.tempFormatted
                                color: root._muted; font.pixelSize: 9; font.family: root._font
                            }
                            Rectangle {
                                width: diffText.implicitWidth + 11
                                height: 15; radius: 7.5
                                color: root.feelsDiff === 0 ? "#332A2A30"
                                    : (root.feelsDiff < 0 ? "#3363B3ED" : "#33F6AD55")
                                Text {
                                    id: diffText
                                    anchors.centerIn: parent
                                    text: root.feelsDiff === 0 ? "0\u00B0"
                                        : ((root.feelsDiff > 0 ? "↑" : "↓") + Math.abs(root.feelsDiff) + "\u00B0")
                                    color: root.feelsDiff === 0 ? root._muted
                                        : (root.feelsDiff < 0 ? root._blue : root._orange)
                                    font.pixelSize: 9; font.bold: true; font.family: root._font
                                }
                            }
                        }
                        // İnce karşılaştırma çubuğu (gerçek ↔ hissedilen)
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 7
                            Layout.topMargin: 3
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width; height: 3; radius: 1.5
                                color: root._track
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: parent.width / 2
                                width: 1; height: 6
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
                                width: 6; height: 6; radius: 3
                                color: "#FFFFFF"
                            }
                        }
                        Item { Layout.fillHeight: true }
                        Text {
                            Layout.fillWidth: true
                            text: WeatherService.feelsLikeDesc
                            color: root._muted; font.pixelSize: 9; font.family: root._font
                            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                            lineHeight: 1.05
                        }
                    }
                }

                // 2) RÜZGAR — dış halkada kesilmiş ok + ferah K/D/G/B
                Rectangle {
                    width: root.cardSize; height: root.cardSize; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 12; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 13
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-wind.svg"
                                iconSize: 13; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "RÜZGAR"
                                color: root._muted; font.pixelSize: 9; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Canvas {
                                id: windDial
                                anchors.centerIn: parent
                                width: 86; height: 86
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
                                    ctx.lineWidth = 1.1
                                    for (var i = 0; i < 36; i++) {
                                        var a = i * Math.PI / 18
                                        var r1 = 36, r2 = (i % 3 === 0) ? 42 : 39.5
                                        ctx.beginPath()
                                        ctx.moveTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1)
                                        ctx.lineTo(cx + Math.cos(a) * r2, cy + Math.sin(a) * r2)
                                        ctx.stroke()
                                    }
                                    ctx.fillStyle = textColor
                                    ctx.font = "bold 9px " + fontName
                                    ctx.textAlign = "center"
                                    ctx.textBaseline = "middle"
                                    var rad = (deg - 90) * Math.PI / 180
                                    var cards = [
                                        { t: "K", a: -Math.PI / 2 },
                                        { t: "D", a: 0 },
                                        { t: "G", a: Math.PI / 2 },
                                        { t: "B", a: Math.PI }
                                    ]
                                    for (var ci = 0; ci < cards.length; ci++) {
                                        var da = Math.atan2(Math.sin(cards[ci].a - rad), Math.cos(cards[ci].a - rad))
                                        ctx.globalAlpha = Math.abs(da) < 0.34 ? 0.25 : 1.0
                                        ctx.fillText(cards[ci].t, cx + Math.cos(cards[ci].a) * 26, cy + Math.sin(cards[ci].a) * 26)
                                    }
                                    ctx.globalAlpha = 1.0
                                    // Ok yalnız dış halkada (harflerin dışında)
                                    var rTail = 32, rTip = 39
                                    var x0 = cx + Math.cos(rad) * rTail, y0 = cy + Math.sin(rad) * rTail
                                    var x1 = cx + Math.cos(rad) * rTip, y1 = cy + Math.sin(rad) * rTip
                                    ctx.strokeStyle = arrowColor
                                    ctx.lineWidth = 2.4
                                    ctx.lineCap = "round"
                                    ctx.beginPath()
                                    ctx.moveTo(x0, y0)
                                    ctx.lineTo(x1, y1)
                                    ctx.stroke()
                                    var px = -Math.sin(rad), py = Math.cos(rad)
                                    ctx.fillStyle = arrowColor
                                    ctx.beginPath()
                                    ctx.moveTo(x1 + Math.cos(rad) * 3.0, y1 + Math.sin(rad) * 3.0)
                                    ctx.lineTo(x1 - Math.cos(rad) * 1 + px * 3.0, y1 - Math.sin(rad) * 1 + py * 3.0)
                                    ctx.lineTo(x1 - Math.cos(rad) * 1 - px * 3.0, y1 - Math.sin(rad) * 1 - py * 3.0)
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
                                    color: root._bright; font.pixelSize: 17; font.bold: true; font.family: root._font
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "km/sa"
                                    color: root._muted; font.pixelSize: 8; font.family: root._font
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

                // 3) NEM
                WeatherMetric {
                    theme: root.theme
                    cardSize: root.cardSize
                    icon: "ui-humidity"
                    label: "NEM"
                    value: "%" + WeatherService.humidity
                    sub: "Çiy noktası şu an " + WeatherService.dewPoint + "\u00B0"
                    showBar: true
                    barProgress: Math.max(0, Math.min(1, (parseFloat(WeatherService.humidity) || 0) / 100))
                }

                // 4) AY EVRESİ — dairesel maskeli, kenarı karta yumuşak geçen ay
                Rectangle {
                    width: root.cardSize; height: root.cardSize; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 12; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 13
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-moon.svg"
                                iconSize: 13; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "AY EVRESİ"
                                color: root._muted; font.pixelSize: 9; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Item {
                                anchors.centerIn: parent
                                width: 64; height: 64
                                Item {
                                    anchors.fill: parent
                                    layer.enabled: true
                                    layer.effect: OpacityMask { maskSource: moonMaskBlur }
                                    Image {
                                        anchors.fill: parent
                                        source: Quickshell.shellDir + "/assets/moon/full-moon.png"
                                        sourceSize.width: 256
                                        sourceSize.height: 256
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                    }
                                }
                                Canvas {
                                    id: moonMaskCanvas
                                    width: 64; height: 64
                                    visible: false
                                    property real illum: root.moonIllumFrac
                                    property bool waning: root.moonWaning
                                    onIllumChanged: requestPaint()
                                    onWaningChanged: requestPaint()
                                    onPaint: {
                                        var ctx = getContext("2d")
                                        ctx.clearRect(0, 0, width, height)
                                        var cx = width / 2, cy = height / 2, R = 31.4
                                        ctx.fillStyle = "#FFFFFF"
                                        // gölgede kalan ay diski çok hafif görünür kalır
                                        ctx.globalAlpha = 0.16
                                        ctx.beginPath()
                                        ctx.arc(cx, cy, R, 0, Math.PI * 2)
                                        ctx.fill()
                                        // aydınlık bölge: dış uzuv + terminatör elipsi
                                        var k = Math.max(0, Math.min(1, illum))
                                        var steps = 48
                                        ctx.globalAlpha = 1.0
                                        ctx.beginPath()
                                        if (!waning) {
                                            for (var i = 0; i <= steps; i++) {
                                                var a = -Math.PI / 2 + Math.PI * i / steps
                                                var x = cx + Math.cos(a) * R
                                                var y = cy + Math.sin(a) * R
                                                if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
                                            }
                                            for (var j = steps; j >= 0; j--) {
                                                var yy = -R + 2 * R * j / steps
                                                var s = Math.sqrt(Math.max(0, 1 - (yy / R) * (yy / R)))
                                                var xt = R * (1 - 2 * k) * s
                                                ctx.lineTo(cx + xt, cy + yy)
                                            }
                                        } else {
                                            for (var i2 = 0; i2 <= steps; i2++) {
                                                var a2 = Math.PI / 2 + Math.PI * i2 / steps
                                                var x2 = cx + Math.cos(a2) * R
                                                var y2 = cy + Math.sin(a2) * R
                                                if (i2 === 0) ctx.moveTo(x2, y2); else ctx.lineTo(x2, y2)
                                            }
                                            for (var j2 = steps; j2 >= 0; j2--) {
                                                var yy2 = R - 2 * R * j2 / steps
                                                var s2 = Math.sqrt(Math.max(0, 1 - (yy2 / R) * (yy2 / R)))
                                                var xt2 = R * (1 - 2 * k) * s2
                                                ctx.lineTo(cx - xt2, cy + yy2)
                                            }
                                        }
                                        ctx.closePath()
                                        ctx.fill()
                                    }
                                }
                                GaussianBlur {
                                    id: moonMaskBlur
                                    width: 64; height: 64
                                    source: moonMaskCanvas
                                    radius: 0.8
                                    samples: 7
                                    visible: false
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

                // 5) GÜN DOĞUMU / GÜN BATIMI — 00:00→24:00 çan (kosinüs) eğrisi
                Rectangle {
                    width: root.cardSize; height: root.cardSize; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 12; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 13
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + (WeatherService.isDay ? "ui-sunset.svg" : "ui-sunrise.svg")
                                iconSize: 13; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true
                                text: WeatherService.isDay ? "GÜN BATIMI" : "GÜN DOĞUMU"
                                color: root._muted; font.pixelSize: 9; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            Layout.topMargin: 4
                            text: WeatherService.isDay ? WeatherService.sunset24h : WeatherService.sunrise24h
                            color: root._bright; font.pixelSize: 21; font.bold: true; font.family: root._font
                        }
                        Canvas {
                            id: sunCurve
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            property string sunriseStr: WeatherService.sunrise24h
                            property string sunsetStr: WeatherService.sunset24h
                            onSunriseStrChanged: requestPaint()
                            onSunsetStrChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onHeightChanged: requestPaint()
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                var sr = root.parseHM(WeatherService.sunrise24h)
                                var ss = root.parseHM(WeatherService.sunset24h)
                                if (sr < 0) sr = 360
                                if (ss <= sr) ss = Math.min(1439, sr + 1)
                                var horizonY = height / 2
                                var amp = 13
                                var left = 4
                                var curveW = Math.max(1, width - 8)
                                function yAtU(u) {
                                    return horizonY + amp * Math.cos(2 * Math.PI * u)
                                }
                                // ince ufuk çizgisi eğrinin iki ucundan ~4 px taşar
                                ctx.strokeStyle = "#3C3C40"
                                ctx.lineWidth = 1
                                ctx.beginPath()
                                ctx.moveTo(0, horizonY)
                                ctx.lineTo(width, horizonY)
                                ctx.stroke()
                                var n = 96
                                var drawCurve = function() {
                                    ctx.beginPath()
                                    for (var i = 0; i <= n; i++) {
                                        var u = i / n
                                        var x = left + curveW * u
                                        var y = yAtU(u)
                                        if (i === 0) ctx.moveTo(x, y)
                                        else ctx.lineTo(x, y)
                                    }
                                }
                                ctx.lineWidth = 2.2
                                ctx.lineCap = "round"
                                ctx.lineJoin = "round"
                                // üst yarı: parlak beyaz
                                ctx.save()
                                ctx.beginPath()
                                ctx.rect(0, 0, width, horizonY)
                                ctx.clip()
                                drawCurve()
                                ctx.strokeStyle = "#EDEDEF"
                                ctx.stroke()
                                ctx.restore()
                                // alt yarı: sönük gri — aynı path, sıfır kırılma
                                ctx.save()
                                ctx.beginPath()
                                ctx.rect(0, horizonY, width, height - horizonY)
                                ctx.clip()
                                drawCurve()
                                ctx.strokeStyle = "#45454A"
                                ctx.stroke()
                                ctx.restore()
                                // nokta: gerçek saat parça parça u'ya eşlenir
                                var now = new Date()
                                var nowMin = now.getHours() * 60 + now.getMinutes()
                                var du
                                if (nowMin <= sr)
                                    du = 0.25 * nowMin / Math.max(1, sr)
                                else if (nowMin <= ss)
                                    du = 0.25 + 0.5 * (nowMin - sr) / Math.max(1, ss - sr)
                                else
                                    du = 0.75 + 0.25 * (nowMin - ss) / Math.max(1, 1440 - ss)
                                du = Math.max(0, Math.min(1, du))
                                var px = left + curveW * du
                                var py = yAtU(du)
                                if (py < horizonY) {
                                    ctx.fillStyle = "rgba(255,255,255,0.24)"
                                    ctx.beginPath()
                                    ctx.arc(px, py, 7, 0, Math.PI * 2)
                                    ctx.fill()
                                    ctx.fillStyle = "#FFFFFF"
                                    ctx.beginPath()
                                    ctx.arc(px, py, 3.5, 0, Math.PI * 2)
                                    ctx.fill()
                                } else {
                                    ctx.fillStyle = "#8E8E93"
                                    ctx.beginPath()
                                    ctx.arc(px, py, 3.2, 0, Math.PI * 2)
                                    ctx.fill()
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            text: WeatherService.isDay
                                ? "Doğuş: " + WeatherService.sunrise24h
                                : "Batış: " + WeatherService.sunset24h
                            color: root._muted; font.pixelSize: 9; font.family: root._font
                        }
                    }
                    Timer {
                        interval: 30000
                        running: true
                        repeat: true
                        onTriggered: sunCurve.requestPaint()
                    }
                }

                // 6) YAĞIŞ
                Rectangle {
                    width: root.cardSize; height: root.cardSize; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 12; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 13
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-rain.svg"
                                iconSize: 13; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "YAĞIŞ"
                                color: root._muted; font.pixelSize: 9; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        Text {
                            Layout.topMargin: 4
                            text: WeatherService.precipLast6hText
                            color: root._bright; font.pixelSize: 21; font.bold: true; font.family: root._font
                        }
                        Text {
                            Layout.topMargin: 1
                            text: "Son 6 saat"
                            color: root._muted; font.pixelSize: 9; font.family: root._font
                        }
                        Item { Layout.fillHeight: true }
                        Text {
                            Layout.fillWidth: true
                            text: "Gelecek 24 saatte " + WeatherService.precipNext24hText
                            color: root._muted; font.pixelSize: 9; font.family: root._font
                            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                            lineHeight: 1.05
                        }
                    }
                }

                // 7) UV
                Rectangle {
                    width: root.cardSize; height: root.cardSize; radius: 16; color: root._card
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 12; spacing: 0
                        RowLayout {
                            Layout.preferredHeight: 13
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "ui-uv.svg"
                                iconSize: 13; iconColor: root._muted
                            }
                            Text {
                                Layout.fillWidth: true; text: "UV"
                                color: root._muted; font.pixelSize: 9; font.bold: true
                                font.letterSpacing: 0.3; font.family: root._font; elide: Text.ElideRight
                            }
                        }
                        RowLayout {
                            Layout.topMargin: 4
                            spacing: 4
                            Text {
                                text: WeatherService.uvIndex
                                color: root._bright; font.pixelSize: 21; font.bold: true; font.family: root._font
                            }
                            Text {
                                text: WeatherService.uvLevel
                                color: root._muted; font.pixelSize: 9; font.family: root._font
                                Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 4
                            }
                            Item { Layout.fillWidth: true }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.topMargin: 3
                            Layout.preferredHeight: 9
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width; height: 5; radius: 2.5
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
                            color: root._muted; font.pixelSize: 9; font.family: root._font
                            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                            lineHeight: 1.05
                        }
                    }
                }

                // 8) GÖRÜŞ
                WeatherMetric {
                    theme: root.theme
                    cardSize: root.cardSize
                    icon: "ui-eye"
                    label: "GÖRÜŞ"
                    value: WeatherService.visibility
                    unit: "km"
                    sub: WeatherService.visibilityDesc
                    showBar: true
                    barProgress: Math.max(0, Math.min(1, (parseFloat(WeatherService.visibility) || 0) / 10))
                }
            }

            }
        }
    }

    // ---- kenar şeritleri + hover okları ------------------------
    Item {
        x: 0; y: 12; width: 45; height: root.contentBottomY - 12
        HoverHandler { id: leftEdgeHover }
    }
    Item {
        x: 595; y: 12; width: 45; height: root.contentBottomY - 12
        HoverHandler { id: rightEdgeHover }
    }

    Rectangle {
        id: leftArrow
        property bool active: root.page > 0 && (leftEdgeHover.hovered || leftMouse.containsMouse)
        x: active ? 10 : 4
        y: root.page === 0 ? 156 : 161
        width: 34; height: 34; radius: 17
        enabled: root.page > 0
        visible: root.page > 0
        opacity: active ? 1 : 0
        scale: active ? 1 : 0.85
        color: leftMouse.containsMouse ? "#2C2C2F" : "#1E1E20"
        border.color: "#303033"
        border.width: 1
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root._icons + "ui-chevron-left.svg"
            iconSize: 16
            iconColor: "#E6E6E6"
        }
        MouseArea {
            id: leftMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (root.page > 0) root.page--
        }
    }
    Rectangle {
        id: rightArrow
        property bool active: root.page < 2 && (rightEdgeHover.hovered || rightMouse.containsMouse)
        x: active ? 596 : 602
        y: root.page === 0 ? 156 : 161
        width: 34; height: 34; radius: 17
        enabled: root.page < 2
        visible: root.page < 2
        opacity: active ? 1 : 0
        scale: active ? 1 : 0.85
        color: rightMouse.containsMouse ? "#2C2C2F" : "#1E1E20"
        border.color: "#303033"
        border.width: 1
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root._icons + "ui-chevron-right.svg"
            iconSize: 16
            iconColor: "#E6E6E6"
        }
        MouseArea {
            id: rightMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (root.page < 2) root.page++
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        height: 4
        y: root.contentBottomY + (root.height - root.contentBottomY - height) / 2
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
