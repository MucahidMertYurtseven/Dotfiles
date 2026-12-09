// ============================================================
// KONTROL MERKEZİ POPUP'I
// Sağ bardaki birleşik kümeden açılır: pil, ağ, ses, parlaklık,
// bildirim, sistem grafikleri ve güç eylemleri tek yerde.
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false

    anchors.fill: parent

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"

    // ---- pil ----
    readonly property var _bat: UPower.displayDevice
    readonly property int batPct: (_bat && _bat.ready) ? Math.round((_bat.percentage || 0) * 100) : 0
    readonly property bool charging: _bat ? (_bat.state === 1 || _bat.state === 4) : false
    readonly property color batAccent: charging ? (theme ? theme.green : "#7ee2a8")
        : (batPct <= 15 ? (theme ? theme.warn : "#ff9aa2") : (theme ? theme.active : "#ffffff"))

    // ---- mini grafik geçmişi ----
    property var cpuHist: []
    property var ramHist: []
    readonly property int histLen: 36
    function _push(arr, v) {
        var a = arr.slice()
        a.push(v)
        while (a.length > root.histLen) a.shift()
        return a
    }
    function _seed(v) {
        var a = []
        for (var i = 0; i < root.histLen; i++) a.push(v)
        return a
    }
    Component.onCompleted: {
        cpuHist = _seed(SystemService.cpuLoad)
        ramHist = _seed(SystemService.ramUsed * 100)
    }
    Timer {
        interval: 2000
        running: root.open
        repeat: true
        onTriggered: {
            root.cpuHist = root._push(root.cpuHist, SystemService.cpuLoad)
            root.ramHist = root._push(root.ramHist, SystemService.ramUsed * 100)
        }
    }

    // ---- güç eylemleri ----
    property var powerActions: [
        { icon: "system-lock-screen-symbolic.svg", label: "Kilit",   cmd: "$HOME/.config/quickshell/lockscreen/lock.sh" },
        { icon: "system-suspend-symbolic.svg",     label: "Uyku",    cmd: "systemctl suspend" },
        { icon: "system-reboot-symbolic.svg",      label: "Yeniden", cmd: "systemctl reboot" },
        { icon: "system-shutdown-symbolic.svg",    label: "Kapat",   cmd: "systemctl poweroff" }
    ]

    // ---------- arka plan ----------
    Rectangle {
        anchors.fill: parent
        color: root.theme ? root.theme.bgPopupBlur : "#000000"
        radius: root.theme ? root.theme.popupRadius : 14
        border.color: root.theme ? root.theme.border : "#2a2a2a"
        border.width: 1
    }

    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 1
        height: 1
        radius: 1
        color: Qt.rgba(1, 1, 1, 0.06)
    }

    // ---------- hızlı kutu bileşeni ----------
    component QuickTile: Rectangle {
        id: tile
        property string label: ""
        property string sub: ""
        property url iconSource: ""
        property bool active: false

        signal clicked()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 66
        radius: 12
        color: active ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.035)
        border.color: active ? Qt.rgba(1, 1, 1, 0.18)
            : (root.theme ? root.theme.border : "#2a2a2a")
        border.width: 1
        Behavior on color { ColorAnimation { duration: 150 } }
        scale: mouse.containsMouse ? 1.02 : 1.0
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        Column {
            anchors.centerIn: parent
            spacing: 3

            ColorizedIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                source: tile.iconSource
                iconSize: 19
                iconColor: tile.active
                    ? (root.theme ? root.theme.textBright : "#ffffff")
                    : (root.theme ? root.theme.textMuted : "#9a9a9a")
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tile.label
                color: root.theme ? root.theme.text : "#e6e6e6"
                font.pixelSize: 9
                font.bold: true
                font.family: root.theme ? root.theme.fontFamily : "Inter"
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tile.sub
                color: root.theme ? root.theme.textMuted : "#9a9a9a"
                font.pixelSize: 8
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                elide: Text.ElideRight
                width: Math.min(implicitWidth, tile.width - 12)
                horizontalAlignment: Text.AlignHCenter
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }

    // ---------- içerik ----------
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        // ===== Başlık: pil halkası + ağ durumu =====
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Item {
                width: 66; height: 66
                Layout.alignment: Qt.AlignVCenter

                Canvas {
                    id: batteryRing
                    anchors.fill: parent
                    property real pct: root.batPct / 100
                    property color accent: root.batAccent
                    onPctChanged: requestPaint()
                    onAccentChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.reset()
                        var w = width, h = height
                        var cx = w / 2, cy = h / 2
                        var r = Math.min(w, h) / 2 - 4
                        ctx.lineWidth = 5
                        ctx.lineCap = "round"
                        ctx.strokeStyle = Qt.rgba(1, 1, 1, 0.10)
                        ctx.beginPath()
                        ctx.arc(cx, cy, r, 0, Math.PI * 2)
                        ctx.stroke()
                        var a0 = -Math.PI / 2
                        var a1 = a0 + Math.PI * 2 * Math.max(0.02, Math.min(1, pct))
                        ctx.strokeStyle = accent
                        ctx.beginPath()
                        ctx.arc(cx, cy, r, a0, a1)
                        ctx.stroke()
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 0
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.batPct + "%"
                        color: root.theme ? root.theme.textBright : "#ffffff"
                        font.pixelSize: 15
                        font.bold: true
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.charging ? "şarj" : "pil"
                        color: root.theme ? root.theme.textMuted : "#9a9a9a"
                        font.pixelSize: 8
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: "Kontrol Merkezi"
                    color: root.theme ? root.theme.textBright : "#ffffff"
                    font.pixelSize: 15
                    font.bold: true
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        var w = NetworkService.wifiEnabled
                            ? (NetworkService.connectedSsid !== "" ? NetworkService.connectedSsid : "Wi-Fi açık")
                            : "Wi-Fi kapalı"
                        if (NetworkService.btAvailable && NetworkService.btEnabled) {
                            var d = NetworkService.btConnectedDevice
                            w += "  ·  " + (d ? NetworkService.btDisplayName(d) : "Bluetooth açık")
                        }
                        return w
                    }
                    color: root.theme ? root.theme.textMuted : "#9a9a9a"
                    font.pixelSize: 11
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    elide: Text.ElideRight
                }
            }
        }

        // ===== Hızlı açma/kapama =====
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            QuickTile {
                label: "Wi-Fi"
                sub: !NetworkService.wifiEnabled ? "Kapalı"
                    : (NetworkService.connectedSsid !== "" ? NetworkService.connectedSsid : "Açık")
                iconSource: NetworkService.wifiSignalIcon(NetworkService.connectedSignal, NetworkService.connectedWifi !== null)
                active: NetworkService.wifiEnabled
                onClicked: NetworkService.toggleWifi()
            }
            QuickTile {
                label: "Bluetooth"
                sub: !NetworkService.btAvailable ? "Yok"
                    : (!NetworkService.btEnabled ? "Kapalı"
                        : (NetworkService.btConnectedCount > 0 ? NetworkService.btConnectedCount + " bağlı" : "Açık"))
                iconSource: NetworkService.btConnectedCount > 0
                    ? root._icon + "network-bluetooth-connected-symbolic.svg"
                    : (NetworkService.btEnabled ? root._icon + "network-bluetooth-activated-symbolic.svg"
                        : root._icon + "network-bluetooth-inactive-symbolic.svg")
                active: NetworkService.btEnabled
                onClicked: NetworkService.toggleBt()
            }
            QuickTile {
                label: "Rahatsız"
                sub: AppState.dndEnabled ? "Açık" : "Kapalı"
                iconSource: root._icon + (AppState.dndEnabled ? "notifications-disabled-symbolic.svg" : "notifications-symbolic.svg")
                active: AppState.dndEnabled
                onClicked: AppState.toggleDnd()
            }
            QuickTile {
                label: "Bildirim"
                sub: AppState.notifCount > 0 ? AppState.notifCount + " yeni" : "temiz"
                iconSource: root._icon + (AppState.hasNotifs ? "notifications-unread-symbolic.svg" : "notifications-symbolic.svg")
                active: AppState.hasNotifs
                onClicked: AppState.activePopup = "notifications"
            }
        }

        // ===== Ses + parlaklık =====
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 108
            radius: 14
            color: Qt.rgba(1, 1, 1, 0.035)
            border.color: root.theme ? root.theme.border : "#2a2a2a"
            border.width: 1

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    ColorizedIcon {
                        source: AudioService.muted ? root._icon + "audio-volume-muted-symbolic.svg"
                            : (AudioService.volume >= 0.5 ? root._icon + "audio-volume-high-symbolic.svg"
                                : (AudioService.volume > 0 ? root._icon + "audio-volume-medium-symbolic.svg"
                                    : root._icon + "audio-volume-off-symbolic.svg"))
                        iconSize: 17
                        iconColor: AudioService.muted ? (root.theme ? root.theme.warn : "#ff9aa2")
                            : (root.theme ? root.theme.active : "#ffffff")
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AudioService.toggleMute()
                        }
                    }
                    Text {
                        text: "Ses"
                        color: root.theme ? root.theme.text : "#e6e6e6"
                        font.pixelSize: 11
                        font.bold: true
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                        Layout.fillWidth: true
                    }
                    Text {
                        text: AudioService.muted ? "sessiz" : Math.round(AudioService.volume * 100) + "%"
                        color: root.theme ? root.theme.textMuted : "#9a9a9a"
                        font.pixelSize: 10
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                    }
                }

                LevelSlider {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 20
                    theme: root.theme
                    value: AudioService.volume
                    muted: AudioService.muted
                    onMoved: function(v) { AudioService.setVolume(v) }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Layout.topMargin: 2

                    ColorizedIcon {
                        source: {
                            var pct = Math.round((BrightnessService.value ?? 1) * 100)
                            return root._icon + (pct > 60 ? "brightness-high-symbolic.svg"
                                : pct > 20 ? "brightness-medium-symbolic.svg"
                                : pct > 0 ? "brightness-low-symbolic.svg"
                                : "brightness-empty-symbolic.svg")
                        }
                        iconSize: 17
                        iconColor: root.theme ? root.theme.active : "#ffffff"
                    }
                    Text {
                        text: "Parlaklık"
                        color: root.theme ? root.theme.text : "#e6e6e6"
                        font.pixelSize: 11
                        font.bold: true
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                        Layout.fillWidth: true
                    }
                    Text {
                        text: Math.round((BrightnessService.value ?? 1) * 100) + "%"
                        color: root.theme ? root.theme.textMuted : "#9a9a9a"
                        font.pixelSize: 10
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                    }
                }

                LevelSlider {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 20
                    theme: root.theme
                    value: BrightnessService.value ?? 1
                    onMoved: function(v) { BrightnessService.setValue(v) }
                }
            }
        }

        // ===== CPU / RAM mini grafikleri =====
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 78
                radius: 12
                color: Qt.rgba(1, 1, 1, 0.035)
                border.color: root.theme ? root.theme.border : "#2a2a2a"
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "CPU"
                            color: root.theme ? root.theme.textMuted : "#9a9a9a"
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 1
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: Math.round(SystemService.cpuLoad) + "%"
                            color: root.theme ? root.theme.textBright : "#ffffff"
                            font.pixelSize: 13
                            font.bold: true
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                        }
                    }
                    MiniGraph {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        values: root.cpuHist
                        lineColor: root.theme ? root.theme.active : "#ffffff"
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 78
                radius: 12
                color: Qt.rgba(1, 1, 1, 0.035)
                border.color: root.theme ? root.theme.border : "#2a2a2a"
                border.width: 1

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 0
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "RAM"
                            color: root.theme ? root.theme.textMuted : "#9a9a9a"
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 1
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: Math.round(SystemService.ramUsed * 100) + "%"
                            color: root.theme ? root.theme.textBright : "#ffffff"
                            font.pixelSize: 13
                            font.bold: true
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                        }
                    }
                    MiniGraph {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        values: root.ramHist
                        lineColor: root.theme ? root.theme.green : "#7ee2a8"
                    }
                }
            }
        }

        // ===== Güç eylemleri =====
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: root.powerActions

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 48
                    radius: 12
                    color: pa.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.035)
                    border.color: root.theme ? root.theme.border : "#2a2a2a"
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Column {
                        anchors.centerIn: parent
                        spacing: 2
                        ColorizedIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            source: root._icon + modelData.icon
                            iconSize: 16
                            iconColor: root.theme ? root.theme.text : "#e6e6e6"
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.label
                            color: root.theme ? root.theme.textMuted : "#9a9a9a"
                            font.pixelSize: 8
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                        }
                    }

                    MouseArea {
                        id: pa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(["sh", "-c", modelData.cmd])
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }
    }
}
