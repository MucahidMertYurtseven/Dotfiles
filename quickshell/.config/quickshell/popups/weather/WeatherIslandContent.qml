// ============================================================
// HAVA DURUMU — 560×316, 3 sayfalı kompakt bento panel
// 0: Bugün (özet + saatlik)  1: 7 günlük tahmin + yağış haritası
// 2: Detay kartları (hissedilen, UV, rüzgar, ay, batış, ortalama,
//    yağış, görüş, nem, basınç)
// Kenarlıksız yumuşak yüzeyler, sağ/sol ok ve alt noktalarla geçiş.
// ============================================================
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property int page: 0

    implicitWidth: 560
    implicitHeight: 316

    readonly property color _card: theme ? theme.empty : "#141418"
    readonly property color _raised: theme ? theme.hover : "#1F1F24"
    readonly property color _track: "#26262B"
    readonly property color _text: theme ? theme.text : "#D4D4DA"
    readonly property color _bright: theme ? theme.accentBright : "#E4E4E8"
    readonly property color _muted: theme ? theme.textMuted : "#9A9AA2"
    readonly property string _font: theme ? theme.fontFamily : "Inter"
    readonly property string _icons: Quickshell.shellDir + "/bar/icons/weather/"
    readonly property string _barIcons: Quickshell.shellDir + "/bar/icons/"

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

    // Bugün sayfası: Şimdi + saatlik dilimler + gün batımı işareti
    function buildTodaySlots() {
        var out = []
        var nowRain = Number(WeatherService.rainChance) || 0
        out.push({
            kind: "now", label: "Şimdi", tempText: WeatherService.temp + "\u00B0",
            icon: WeatherService.icon, sub: nowRain > 0 ? "%" + nowRain : " "
        })
        var h = WeatherService.hourly || []
        for (var i = 1; i < h.length && out.length < 7; i++) {
            var rain = Number(h[i].rainChance) || 0
            out.push({
                kind: "hour", label: String(h[i].time || ""), tempText: h[i].temp + "\u00B0",
                icon: h[i].icon || "weather-cloudy.svg", sub: rain > 0 ? "%" + rain : " "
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
                    kind: "sunset", label: ss, tempText: "", icon: "weather-sunny.svg", sub: "Batış"
                })
                if (out.length > 7) out = out.slice(0, 7)
            }
        }
        return out
    }

    // ---- içerik alanı (oklar için yan boşluk) ------------------
    Item {
        id: content
        x: 38; y: 12
        width: 484; height: 284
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

            // Özet kartı
            Rectangle {
                x: 0; y: 0; width: 484; height: 112
                radius: 16
                color: root._card

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: WeatherService.city
                            color: root._bright
                            font.pixelSize: 16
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
                                font.pixelSize: 48
                                font.bold: true
                                font.family: root._font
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

                    ColumnLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 3
                        ColorizedIcon {
                            source: root._icons + WeatherService.icon
                            iconSize: 44
                            iconColor: root._bright
                            Layout.alignment: Qt.AlignHCenter
                        }
                        Text {
                            text: "Hissedilen " + WeatherService.feelsLikeFormatted
                            color: root._muted
                            font.pixelSize: 9
                            font.family: root._font
                            Layout.alignment: Qt.AlignHCenter
                        }
                    }
                }
            }

            // Saatlik tahmin kartı
            Rectangle {
                x: 0; y: 122; width: 484; height: 162
                radius: 16
                color: root._card

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 4

                    Text {
                        text: "SAATLİK TAHMİN"
                        color: root._muted
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.6
                        font.family: root._font
                    }

                    Item {
                        id: hourlyArea
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Row {
                            id: hourlyRow
                            anchors.fill: parent
                            spacing: 0

                            Repeater {
                                model: root.buildTodaySlots()

                                Item {
                                    width: hourlyRow.width / 7
                                    height: hourlyRow.height

                                    Rectangle {
                                        visible: index === 0
                                        anchors.fill: parent
                                        anchors.margins: 1
                                        radius: 14
                                        color: root._raised
                                    }

                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        width: parent.width - 4
                                        spacing: 5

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
                                        ColorizedIcon {
                                            source: root._icons + (modelData.icon || "weather-cloudy.svg")
                                            iconSize: 26
                                            iconColor: root._bright
                                            Layout.alignment: Qt.AlignHCenter
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.sub || " "
                                            color: root._muted
                                            font.pixelSize: 9
                                            font.family: root._font
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.tempText || " "
                                            color: root._bright
                                            font.pixelSize: 15
                                            font.bold: true
                                            font.family: root._font
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                    }
                                }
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

            // 7 günlük tahmin
            Rectangle {
                x: 0; y: 0; width: 292; height: 284
                radius: 16
                color: root._card

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 4

                    Text {
                        text: "7 GÜNLÜK TAHMİN"
                        color: root._muted
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.6
                        font.family: root._font
                    }

                    Column {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        Repeater {
                            model: root.weekDays

                            Item {
                                width: parent.width
                                height: 34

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
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    spacing: 6

                                    Text {
                                        Layout.preferredWidth: 42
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
                                        ColorizedIcon {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 1
                                            source: root._icons + (modelData.icon || "weather-cloudy.svg")
                                            iconSize: 18
                                            iconColor: root._bright
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 21
                                            text: (Number(modelData.rainChance) || 0) > 0
                                                ? "%" + modelData.rainChance : ""
                                            color: root._muted
                                            font.pixelSize: 8
                                            font.family: root._font
                                        }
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
                                            color: root._bright
                                            opacity: index === 0 ? 1.0 : 0.8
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
                }
            }

            // Yağış haritası — tam kart, yumuşak köşe maskesi
            Rectangle {
                x: 300; y: 0; width: 184; height: 284
                radius: 16
                color: root._card

                Item {
                    id: mapContent
                    anchors.fill: parent
                    visible: false

                    Rectangle {
                        anchors.fill: parent
                        color: root._raised
                    }
                    Image {
                        anchors.fill: parent
                        source: WeatherService.mapBase !== "" ? "file://" + WeatherService.mapBase : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                    }
                    Image {
                        anchors.fill: parent
                        source: WeatherService.mapRadar !== "" ? "file://" + WeatherService.mapRadar : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                    }
                    // Haritayı koyu arayüze yumuşakça karıştır
                    Rectangle {
                        anchors.fill: parent
                        visible: WeatherService.mapBase !== ""
                        color: "#400A0A0C"
                    }
                    // Alt gradyan (atıf okunabilirliği)
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 72
                        visible: WeatherService.mapBase !== ""
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#000A0A0C" }
                            GradientStop { position: 1.0; color: "#E60A0A0C" }
                        }
                    }
                    // Şehir işaretçisi
                    Item {
                        visible: WeatherService.mapBase !== ""
                        readonly property real scale: Math.max(mapContent.width / 256, mapContent.height / 256)
                        readonly property real drawnW: 256 * scale
                        readonly property real drawnH: 256 * scale
                        readonly property real offX: (mapContent.width - drawnW) / 2
                        readonly property real offY: (mapContent.height - drawnH) / 2
                        x: offX + WeatherService.mapMarkerX * drawnW - width / 2
                        y: offY + WeatherService.mapMarkerY * drawnH - height / 2
                        width: 18; height: 18

                        Rectangle {
                            anchors.centerIn: parent
                            width: 18; height: 18; radius: 9
                            color: "#55E4E4E8"
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                NumberAnimation { from: 0.55; to: 0.15; duration: 1400; easing.type: Easing.InOutQuad }
                                NumberAnimation { from: 0.15; to: 0.55; duration: 1400; easing.type: Easing.InOutQuad }
                            }
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 9; height: 9; radius: 4.5
                            color: root._bright
                            border.color: "#0A0A0C"
                            border.width: 2
                        }
                    }
                    // Harita yoksa
                    Column {
                        visible: WeatherService.mapBase === ""
                        anchors.centerIn: parent
                        spacing: 5
                        ColorizedIcon {
                            source: root._icons + "weather-cloudy.svg"
                            iconSize: 28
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
                OpacityMask {
                    anchors.fill: parent
                    source: mapContent
                    maskSource: mapMask
                }

                Rectangle {
                    x: 10; y: 10
                    width: mapTitle.implicitWidth + 16
                    height: 20; radius: 10
                    color: "#CC0A0A0C"
                    Text {
                        id: mapTitle
                        anchors.centerIn: parent
                        text: "YAĞIŞ HARİTASI"
                        color: root._bright
                        font.pixelSize: 8
                        font.bold: true
                        font.letterSpacing: 0.5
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

        // ================= SAYFA 2: DETAYLAR =================
        Item {
            id: pageDetails
            anchors.fill: parent
            visible: opacity > 0
            enabled: root.page === 2
            opacity: root.page === 2 ? 1 : 0
            x: root.page === 2 ? 0 : (root.page < 2 ? 14 : -14)
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            GridLayout {
                anchors.fill: parent
                columns: 5
                columnSpacing: 8
                rowSpacing: 8

                WeatherMetric {
                    theme: root.theme
                    label: "HİSSEDİLEN"
                    value: WeatherService.feelsLikeFormatted
                    sub: "Gerçek " + WeatherService.tempFormatted
                }
                WeatherMetric {
                    theme: root.theme
                    label: "UV"
                    value: WeatherService.uvIndex
                    unit: WeatherService.uvLevel
                    sub: "Maks " + Math.round(Number(WeatherService.uvMax) || 0)
                    progress: Math.min(1, (parseFloat(WeatherService.uvIndex) || 0) / 11)
                }

                // Rüzgar (pusula)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 16
                    color: root._card

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: "RÜZGAR"
                            color: root._muted
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 0.5
                            font.family: root._font
                            elide: Text.ElideRight
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Canvas {
                                id: windDial
                                anchors.centerIn: parent
                                width: 56; height: 56
                                property real deg: (Number(WeatherService.windDegree) || 0) + 180
                                property color ringColor: root._track
                                property color accentColor: root._bright
                                onDegChanged: requestPaint()
                                onRingColorChanged: requestPaint()
                                onAccentColorChanged: requestPaint()
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    var cx = width / 2
                                    var cy = height / 2
                                    var r = width / 2 - 3
                                    ctx.strokeStyle = ringColor
                                    ctx.lineWidth = 1.5
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, r, 0, 2 * Math.PI)
                                    ctx.stroke()
                                    ctx.lineWidth = 1
                                    for (var i = 0; i < 12; i++) {
                                        var a = i * Math.PI / 6
                                        ctx.beginPath()
                                        ctx.moveTo(cx + Math.cos(a) * (r - 3), cy + Math.sin(a) * (r - 3))
                                        ctx.lineTo(cx + Math.cos(a) * (r - 6), cy + Math.sin(a) * (r - 6))
                                        ctx.stroke()
                                    }
                                    var rad = (deg - 90) * Math.PI / 180
                                    var len = r - 9
                                    var ax = cx + Math.cos(rad) * len
                                    var ay = cy + Math.sin(rad) * len
                                    ctx.strokeStyle = accentColor
                                    ctx.lineWidth = 2
                                    ctx.lineCap = "round"
                                    ctx.beginPath()
                                    ctx.moveTo(cx, cy)
                                    ctx.lineTo(ax, ay)
                                    ctx.stroke()
                                    ctx.fillStyle = accentColor
                                    ctx.beginPath()
                                    ctx.arc(ax, ay, 2.5, 0, 2 * Math.PI)
                                    ctx.fill()
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Text {
                                text: WeatherService.windSpeed
                                color: root._bright
                                font.pixelSize: 19
                                font.bold: true
                                font.family: root._font
                            }
                            Text {
                                text: "km/sa"
                                color: root._muted
                                font.pixelSize: 9
                                font.family: root._font
                                Layout.alignment: Qt.AlignBottom
                                Layout.bottomMargin: 3
                            }
                            Item { Layout.fillWidth: true }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: WeatherService.windDir
                            color: root._muted
                            font.pixelSize: 9
                            font.family: root._font
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Hamle " + WeatherService.windGust
                            color: root._muted
                            font.pixelSize: 9
                            font.family: root._font
                            elide: Text.ElideRight
                        }
                    }
                }

                // Ay evresi
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 16
                    color: root._card

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: "AY EVRESİ"
                            color: root._muted
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 0.5
                            font.family: root._font
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Image {
                                anchors.centerIn: parent
                                source: Quickshell.shellDir + "/bar/images/moon/" + WeatherService.moonPhaseImage
                                sourceSize.width: 120
                                sourceSize.height: 120
                                fillMode: Image.PreserveAspectFit
                                width: 50; height: 50
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: WeatherService.moonPhaseTR
                            color: root._bright
                            font.pixelSize: 9
                            font.bold: true
                            font.family: root._font
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "aydınlık %" + WeatherService.moonIllum
                            color: root._muted
                            font.pixelSize: 9
                            font.family: root._font
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }
                    }
                }

                // Gün batımı — yay + ufuk
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 16
                    color: root._card

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 0

                        Text {
                            Layout.fillWidth: true
                            text: "GÜN BATIMI"
                            color: root._muted
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 0.5
                            font.family: root._font
                        }
                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: 3
                            text: WeatherService.sunset24h
                            color: root._bright
                            font.pixelSize: 20
                            font.bold: true
                            font.family: root._font
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Doğuş " + WeatherService.sunrise24h
                            color: root._muted
                            font.pixelSize: 9
                            font.family: root._font
                            elide: Text.ElideRight
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Canvas {
                                id: sunsetArc
                                anchors.fill: parent
                                anchors.leftMargin: 4
                                anchors.rightMargin: 4
                                anchors.topMargin: 6
                                anchors.bottomMargin: 4
                                property real prog: root.skyProgress
                                property color arcColor: root._bright
                                property color trackColor: root._track
                                onProgChanged: requestPaint()
                                onArcColorChanged: requestPaint()
                                onTrackColorChanged: requestPaint()
                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    var cx = width / 2
                                    var cy = height - 2
                                    var r = Math.max(4, Math.min(width / 2 - 3, height - 5))
                                    ctx.lineCap = "round"
                                    ctx.lineWidth = 2
                                    ctx.strokeStyle = trackColor
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, r, Math.PI, 2 * Math.PI, false)
                                    ctx.stroke()
                                    var p = Math.max(0.03, Math.min(1, prog))
                                    ctx.strokeStyle = arcColor
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, r, Math.PI, Math.PI + Math.PI * p, false)
                                    ctx.stroke()
                                    var ang = Math.PI + Math.PI * p
                                    var dx = cx + Math.cos(ang) * r
                                    var dy = cy + Math.sin(ang) * r
                                    ctx.fillStyle = arcColor
                                    ctx.beginPath()
                                    ctx.arc(dx, dy, 3, 0, 2 * Math.PI)
                                    ctx.fill()
                                    ctx.strokeStyle = trackColor
                                    ctx.lineWidth = 1
                                    ctx.beginPath()
                                    ctx.moveTo(2, cy)
                                    ctx.lineTo(width - 2, cy)
                                    ctx.stroke()
                                }
                            }
                        }
                    }
                }

                WeatherMetric {
                    theme: root.theme
                    label: "ORTALAMA"
                    value: (root.todayDiff > 0 ? "+" : "") + root.todayDiff + "\u00B0"
                    sub: "7 gün ort. Y " + WeatherService.avgHigh + "\u00B0"
                }
                WeatherMetric {
                    theme: root.theme
                    label: "YAĞIŞ"
                    value: WeatherService.precipTodayText
                    sub: "İhtimal %" + WeatherService.todayRainMax
                }
                WeatherMetric {
                    theme: root.theme
                    label: "GÖRÜŞ"
                    value: WeatherService.visibility
                    unit: "km"
                }
                WeatherMetric {
                    theme: root.theme
                    label: "NEM"
                    value: "%" + WeatherService.humidity
                    sub: WeatherService.dewPointFormatted
                    progress: (parseFloat(WeatherService.humidity) || 0) / 100
                }
                WeatherMetric {
                    theme: root.theme
                    label: "BASINÇ"
                    value: WeatherService.pressure
                    unit: "hPa"
                    sub: "Deniz seviyesi"
                    progress: Math.max(0, Math.min(1, ((Number(WeatherService.pressure) || 1013) - 980) / 60))
                }
            }
        }
    }

    // ---- sol/sağ ok ve sayfa noktaları -------------------------
    Rectangle {
        id: leftArrow
        x: 6; y: 142; width: 24; height: 24; radius: 12
        visible: opacity > 0
        enabled: root.page > 0
        opacity: root.page > 0 ? 1 : 0
        color: leftMouse.containsMouse ? root._raised : root._card
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root._barIcons + "chevron-left-symbolic.svg"
            iconSize: 12
            iconColor: root._bright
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
        x: 530; y: 142; width: 24; height: 24; radius: 12
        color: rightMouse.containsMouse ? root._raised : root._card
        Behavior on color { ColorAnimation { duration: 120 } }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root._barIcons + "chevron-left-symbolic.svg"
            iconSize: 12
            iconColor: root._bright
            rotation: 180
        }
        MouseArea {
            id: rightMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.page = (root.page + 1) % 3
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
