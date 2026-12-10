import QtQuick
import QtQuick.Layouts
import qs.services

// Eski configdeki güneş/ay döngüsü grafiği — birebir aynı tasarım
Rectangle {
    property Item theme: null
        Layout.fillWidth: true
        Layout.preferredHeight: 84
        radius: 16
        color: "transparent"

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.topMargin: 0
            spacing: 1

            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    text: WeatherService.isDay ? "wb_sunny" : "nights_stay"
                    font.family: "Material Symbols Outlined"
                    color: theme ? theme.textMuted : "#9ca3af"
                    font.pixelSize: 10
                }
                Text {
                    text: WeatherService.isDay ? "GÜNEŞ DÖNGÜSÜ" : "AY DÖNGÜSÜ"
                    color: theme ? theme.textMuted : "#9ca3af"
                    font.pixelSize: 9
                    font.bold: true
                    font.letterSpacing: 0.8
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: WeatherService.isDay ? "gündüz" : "gece"
                    color: WeatherService.isDay
                        ? (theme ? theme.green : "#7ee2a8")
                        : (theme ? theme.textMuted : "#9ca3af")
                    font.pixelSize: 8
                }
            }

            Item {
                id: celestialContainer
                Layout.fillWidth: true
                Layout.preferredHeight: 64

                function getExactSunPathY(x, W, H) {
                    if (x < H) {
                        return Math.sqrt(Math.pow(H, 2) - Math.pow(x - H, 2));
                    } else if (x > W - H) {
                        return Math.sqrt(Math.pow(H, 2) - Math.pow(x - (W - H), 2));
                    } else {
                        return H;
                    }
                }

                function getPos(prog, isDay) {
                    var W = celestialArc.width;
                    var H = celestialArc.height;
                    if (W <= 0) W = 1;
                    
                    var px = prog * W;
                    var y = getExactSunPathY(px, W, H);
                    var py = isDay ? (H - y) : y;
                    
                    return Qt.point(px, py);
                }

                // Gündüz Ufuk çizgisi (Zemin) - Arc'ın hemen altında
                Rectangle {
                    id: dayGround
                    visible: WeatherService.isDay
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: "#33ffffff"
                }

                // Gece Ufuk çizgisi (Zemin) - Arc'ın hemen üstünde
                Rectangle {
                    id: nightGround
                    visible: !WeatherService.isDay
                    anchors.top: parent.top
                    anchors.topMargin: 8
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: "#33ffffff"
                }

                // Kesik yay
                Canvas {
                    id: celestialArc
                    anchors.left: parent.left
                    anchors.right: parent.right
                    // Gündüz: alt kısmı ground çizgisinin üstünde, Gece: normal dibe kadar
                    anchors.bottom: WeatherService.isDay ? dayGround.top : parent.bottom
                    anchors.bottomMargin: WeatherService.isDay ? 4 : 0
                    // Gece: üst kısmı ground çizgisinin altında, Gündüz: normal tepeye kadar
                    anchors.top: !WeatherService.isDay ? nightGround.bottom : parent.top
                    anchors.topMargin: !WeatherService.isDay ? 4 : 0
                    
                    property bool dayMode: WeatherService.isDay
                    onDayModeChanged: requestPaint()
                    onWidthChanged: requestPaint()

                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.strokeStyle = "rgba(255, 255, 255, 0.2)";
                        ctx.lineWidth = 2;
                        
                        var W = width;
                        var H = height;
                        var dashLen = 2;

                        var L_curve = Math.PI * H / 2;

                        // 1. Sol Kavis (Daha sık çentik)
                        var N_curve = Math.max(2, Math.round((L_curve + 1) / 3)); // ~1px gap
                        var gap_curve = (L_curve - N_curve * dashLen) / (N_curve - 1);
                        
                        ctx.beginPath();
                        ctx.setLineDash([dashLen, gap_curve]);
                        ctx.lineDashOffset = 0;
                        if (dayMode) {
                            ctx.arc(H, H, H, Math.PI, Math.PI * 1.5, false);
                        } else {
                            ctx.arc(H, 0, H, Math.PI, Math.PI * 0.5, true);
                        }
                        ctx.stroke();

                        // 2. Orta Düzlük (Daha seyrek çentik)
                        var L_flat = W - 2 * H;
                        if (L_flat > 0) {
                            var N_flat = Math.max(1, Math.round((L_flat - 3) / 5)); // ~3px gap
                            var gap_flat = (L_flat - N_flat * dashLen) / (N_flat + 1);
                            
                            ctx.beginPath();
                            ctx.setLineDash([dashLen, gap_flat]);
                            ctx.lineDashOffset = gap_flat; // Boşluk ile başla ki simetrik olsun
                            if (dayMode) {
                                ctx.moveTo(H, 0);
                                ctx.lineTo(W - H, 0);
                            } else {
                                ctx.moveTo(H, H);
                                ctx.lineTo(W - H, H);
                            }
                            ctx.stroke();
                        }

                        // 3. Sağ Kavis (Daha sık çentik)
                        ctx.beginPath();
                        ctx.setLineDash([dashLen, gap_curve]);
                        ctx.lineDashOffset = 0;
                        if (dayMode) {
                            ctx.arc(W - H, H, H, Math.PI * 1.5, Math.PI * 2, false);
                        } else {
                            ctx.arc(W - H, 0, H, Math.PI * 0.5, 0, true);
                        }
                        ctx.stroke();
                    }
                }

                // Gezegen noktası
                Rectangle {
                    property bool isDay: WeatherService.isDay
                    property real prog: isDay ? Math.max(0, Math.min(1, WeatherService.sunProgress)) : Math.max(0, Math.min(1, WeatherService.nightProgress))
                    property point pos: celestialContainer.getPos(prog, isDay)
                    
                    x: celestialArc.x + pos.x - width / 2
                    y: celestialArc.y + pos.y - height / 2

                    width: 16; height: 16; radius: 12
                    color: isDay ? "#fbbf24" : "#ffffff"
                    
                    Rectangle {
                        anchors.centerIn: parent
                        width: 32; height: 32; radius: 16
                        color: parent.color
                        opacity: 0.3
                        z: -1
                    }
                }

                Text {
                    id: sunriseText
                    visible: WeatherService.isDay
                    text: WeatherService.sunrise24h
                    anchors.bottom: celestialArc.bottom
                    anchors.bottomMargin: 4
                    anchors.left: celestialArc.left
                    anchors.leftMargin: 8
                    color: theme ? theme.text : "#9ca3af"
                    font.pixelSize: 11
                }
                Text {
                    id: sunsetText
                    visible: WeatherService.isDay
                    text: WeatherService.sunset24h
                    anchors.bottom: celestialArc.bottom
                    anchors.bottomMargin: 4
                    anchors.right: celestialArc.right
                    anchors.rightMargin: 8
                    color: theme ? theme.text : "#9ca3af"
                    font.pixelSize: 11
                }
                Text {
                    id: sunsetTextNight
                    visible: !WeatherService.isDay
                    text: WeatherService.sunset24h
                    anchors.top: celestialArc.top
                    anchors.topMargin: 4
                    anchors.left: celestialArc.left
                    anchors.leftMargin: 8
                    color: theme ? theme.text : "#9ca3af"
                    font.pixelSize: 11
                }
                Text {
                    id: sunriseTextNight
                    visible: !WeatherService.isDay
                    text: WeatherService.sunrise24h
                    anchors.top: celestialArc.top
                    anchors.topMargin: 4
                    anchors.right: celestialArc.right
                    anchors.rightMargin: 8
                    color: theme ? theme.text : "#9ca3af"
                    font.pixelSize: 11
                }
            }
        }
}
