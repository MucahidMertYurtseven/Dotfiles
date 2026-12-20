import QtQuick
import QtQuick.Layouts
import qs.services

// Kompakt güneş/ay döngüsü — ay evresi kartının alt kısmında kullanılır.
// Gündüz: tepe kavis (∩), gece: çukur kavis (∪) + ufuk çizgileri + gezegen noktası.
Item {
    id: root
    property Item theme: null

    Layout.fillWidth: true
    Layout.preferredHeight: 78

    readonly property color _text: theme ? theme.text : "#D4D4DA"
    readonly property color _accent: theme ? theme.accentBright : "#E4E4E8"
    readonly property string _font: theme ? theme.fontFamily : "Inter"

    ColumnLayout {
        anchors.fill: parent
        spacing: 1

        // Saatler: gündüz sol gün doğumu / sağ gün batımı; gece sol gün batımı / sağ gün doğumu
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.leftMargin: 4
                text: WeatherService.isDay ? WeatherService.sunrise24h : WeatherService.sunset24h
                color: root._text
                font.pixelSize: 10
                font.family: root._font
            }
            Item { Layout.fillWidth: true }
            Text {
                Layout.rightMargin: 4
                text: WeatherService.isDay ? WeatherService.sunset24h : WeatherService.sunrise24h
                color: root._text
                font.pixelSize: 10
                font.family: root._font
            }
        }

        Item {
            id: arcArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            function pathY(px, W, H) {
                if (px < H)
                    return Math.sqrt(Math.max(0, H * H - (px - H) * (px - H)))
                if (px > W - H)
                    return Math.sqrt(Math.max(0, H * H - (px - (W - H)) * (px - (W - H))))
                return H
            }

            // Ufuk çizgileri
            Rectangle {
                visible: WeatherService.isDay
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: "#26262B"
            }
            Rectangle {
                visible: !WeatherService.isDay
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: "#26262B"
            }

            Canvas {
                id: celestialArc
                anchors.fill: parent

                property bool dayMode: WeatherService.isDay
                onDayModeChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    var ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.strokeStyle = "rgba(255, 255, 255, 0.22)";
                    ctx.lineWidth = 1.5;
                    ctx.setLineDash([2, 4]);

                    var W = width;
                    var H = height;
                    if (W < 2 * H) H = W / 2;
                    if (W <= 0 || H <= 0) return;

                    ctx.beginPath();
                    if (dayMode) {
                        // ∩ kavis: sol yarım daire + düz tepe + sağ yarım daire
                        ctx.arc(H, H, H, Math.PI, Math.PI * 1.5, false);
                        ctx.lineTo(W - H, 0);
                        ctx.arc(W - H, H, H, Math.PI * 1.5, Math.PI * 2, false);
                    } else {
                        // ∪ kavis: sol yarım daire + düz dip + sağ yarım daire
                        ctx.arc(H, 0, H, Math.PI, Math.PI * 0.5, true);
                        ctx.lineTo(W - H, H);
                        ctx.arc(W - H, 0, H, Math.PI * 0.5, 0, true);
                    }
                    ctx.stroke();
                }
            }

            // Gezegen noktası
            Rectangle {
                id: planet
                readonly property bool dayMode: WeatherService.isDay
                readonly property real prog: {
                    var p = dayMode ? WeatherService.sunProgress : WeatherService.nightProgress;
                    return Math.max(0.06, Math.min(0.94, p))
                }
                readonly property real px: prog * arcArea.width
                readonly property real pathVal: arcArea.pathY(px, arcArea.width, arcArea.height)
                readonly property real py: dayMode ? (arcArea.height - pathVal) : pathVal

                width: 12; height: 12; radius: 6
                x: px - width / 2
                y: py - height / 2
                color: root._accent

                Rectangle {
                    anchors.centerIn: parent
                    width: 22; height: 22; radius: 11
                    color: parent.color
                    opacity: 0.25
                    z: -1
                }
            }
        }
    }
}
