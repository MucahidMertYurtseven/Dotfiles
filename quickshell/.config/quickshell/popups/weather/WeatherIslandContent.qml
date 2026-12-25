// ============================================================
// HAVA DURUMU — 560×316, 3 sayfalı kompakt bento panel
// 0: Bugün (özet + saatlik)  1: 7 günlük tahmin + yağış haritası
// 2: Detay kartları (hissedilen, rüzgar, ay, batış, UV, ortalama,
//    yağış, görüş, nem, basınç)
// Sağ/sol oklar ve alt noktalarla sayfa geçişi.
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property int page: 2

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
        x: 38; y: 14
        width: 484; height: 280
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
                x: 0; y: 0; width: 484; height: 108
                radius: 12
                color: root._card
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: WeatherService.city
                            color: root._bright
                            font.pixelSize: 16
                            font.bold: true
                            font.family: root._font
                            elide: Text.ElideRight
                        }
                        Text {
                            text: "BUGÜN"
                            color: root._muted
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 0.6
                            font.family: root._font
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: WeatherService.temp + "\u00B0"
                            color: root._bright
                            font.pixelSize: 46
                            font.bold: true
                            font.family: root._font
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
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

            // Saatlik tahmin kartı
            Rectangle {
                x: 0; y: 118; width: 484; height: 162
                radius: 12
                color: root._card
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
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

                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        width: parent.width - 2
                                        spacing: 3

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.label
                                            color: modelData.kind === "sunset" ? root._text : root._muted
                                            font.pixelSize: 10
                                            font.family: root._font
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                        }
                                        ColorizedIcon {
                                            source: root._icons + (modelData.icon || "weather-cloudy.svg")
                                            iconSize: 20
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
                                            font.pixelSize: 14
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
                x: 0; y: 0; width: 292; height: 280
                radius: 12
                color: root._card
                border.color: root._line
                border.width: 1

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

                    Repeater {
                        model: root.weekDays

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            spacing: 6

                            Text {
                                Layout.preferredWidth: 42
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
                                Layout.preferredWidth: 26
                                horizontalAlignment: Text.AlignRight
                                text: (Number(modelData.rainChance) || 0) > 0
                                    ? "%" + modelData.rainChance : ""
                                color: root._muted
                                font.pixelSize: 9
                                font.family: root._font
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
                                height: 4
                                radius: 2
                                color: root._track

                                Rectangle {
                                    readonly property real span: Math.max(1, root.weekMax - root.weekMin)
                                    readonly property real lo: (Number(modelData.min) - root.weekMin) / span
                                    readonly property real hi: (Number(modelData.max) - root.weekMin) / span

                                    x: Math.max(0, Math.min(rangeTrack.width, rangeTrack.width * lo))
                                    width: Math.max(4, Math.min(rangeTrack.width - x,
                                        rangeTrack.width * Math.max(0.04, hi - lo)))
                                    height: parent.height
                                    radius: parent.radius
                                    color: root._bright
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

            // Yağış haritası (OSM taban + RainViewer radar)
            Rectangle {
                x: 300; y: 0; width: 184; height: 280
                radius: 12
                color: root._card
                border.color: root._line
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    Text {
                        text: "YAĞIŞ HARİTASI"
                        color: root._muted
                        font.pixelSize: 9
                        font.bold: true
                        font.letterSpacing: 0.6
                        font.family: root._font
                    }

                    Item {
                        id: mapItem
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        readonly property real tileScale: Math.max(width / 256, height / 256)
                        readonly property real drawnW: 256 * tileScale
                        readonly property real drawnH: 256 * tileScale
                        readonly property real offX: (width - drawnW) / 2
                        readonly property real offY: (height - drawnH) / 2

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: root._track
                            visible: WeatherService.mapBase === ""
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

                        // Şehir işaretçisi
                        Item {
                            visible: WeatherService.mapBase !== ""
                            x: mapItem.offX + WeatherService.mapMarkerX * mapItem.drawnW - width / 2
                            y: mapItem.offY + WeatherService.mapMarkerY * mapItem.drawnH - height / 2
                            width: 16; height: 16
                            Rectangle {
                                anchors.centerIn: parent
                                width: 16; height: 16; radius: 8
                                color: "#33E4E4E8"
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: 8; height: 8; radius: 4
                                color: root._bright
                                border.color: "#0A0A0C"
                                border.width: 1
                            }
                        }

                        ColumnLayout {
                            visible: WeatherService.mapBase === ""
                            anchors.centerIn: parent
                            spacing: 4
                            ColorizedIcon {
                                source: root._icons + "weather-cloudy.svg"
                                iconSize: 24
                                iconColor: root._muted
                                Layout.alignment: Qt.AlignHCenter
                            }
                            Text {
                                text: "Harita verisi yok"
                                color: root._muted
                                font.pixelSize: 9
                                font.family: root._font
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: WeatherService.mapAttribution !== ""
                        text: WeatherService.mapAttribution
                        color: root._muted
                        font.pixelSize: 7
                        font.family: root._font
                        elide: Text.ElideRight
                    }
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
                }

                // Rüzgar (pusula)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: root._card
                    border.color: root._line
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 9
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

                            Rectangle {
                                anchors.centerIn: parent
                                width: 42; height: 42; radius: 21
                                color: root._track
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "\u2191"
                                color: root._bright
                                font.pixelSize: 20
                                font.family: root._font
                                rotation: (Number(WeatherService.windDegree) || 0) + 180
                                Behavior on rotation { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Text {
                                text: WeatherService.windSpeed
                                color: root._bright
                                font.pixelSize: 16
                                font.bold: true
                                font.family: root._font
                            }
                            Text {
                                text: "km/sa"
                                color: root._muted
                                font.pixelSize: 9
                                font.family: root._font
                                Layout.alignment: Qt.AlignBottom
                                Layout.bottomMargin: 2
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
                            text: "Hamle " + WeatherService.windGust + " km/sa"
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
                    radius: 10
                    color: root._card
                    border.color: root._line
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 9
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
                                sourceSize.width: 80
                                sourceSize.height: 80
                                fillMode: Image.PreserveAspectFit
                                width: 40; height: 40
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

                // Gün batımı
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: root._card
                    border.color: root._line
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 9
                        spacing: 1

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
                            text: WeatherService.sunset24h
                            color: root._bright
                            font.pixelSize: 16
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
                                width: 8; height: 8; radius: 4
                                color: root._bright
                            }
                        }
                    }
                }

                WeatherMetric {
                    theme: root.theme
                    label: "ORTALAMA"
                    value: "Y " + WeatherService.avgHigh + "\u00B0"
                    sub: "D " + WeatherService.avgLow + "\u00B0 · 7 gün"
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
                }
                WeatherMetric {
                    theme: root.theme
                    label: "BASINÇ"
                    value: WeatherService.pressure
                    unit: "hPa"
                    sub: "Deniz seviyesi"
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
        color: leftMouse.containsMouse ? "#2A2A30" : root._card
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
        color: rightMouse.containsMouse ? "#2A2A30" : root._card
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
        y: 298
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
