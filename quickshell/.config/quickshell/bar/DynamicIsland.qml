// ============================================================
// DİNAMİK ADA — tek morphing kapsül
// Kapalı: saniyeli saat / mini medya (tekerlekle geçiş)
// Açık:   takvim / medya oynatıcı / uygulama arama — aynı kapsül
//         bulunduğu yerden büyüyerek açılır.
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import "../popups"

Item {
    id: root
    property Item theme: null
    property string screenName: ""
    property bool isPopupScreen: false
    property real maxWidth: 900
    property real maxHeight: 640

    signal clockClicked()
    signal mediaClicked()
    signal closeRequested()

    readonly property string activeName: isPopupScreen ? AppState.activePopup : ""
    readonly property bool expanded: activeName === "calendar"
        || activeName === "island-media"
        || activeName === "launcher"
    readonly property bool calendarAddOpen: calendarLoader.item ? !!calendarLoader.item.addPanelOpen : false

    // Kapalıyken hangi yüz gösterilsin: saat / medya
    property bool mediaFace: false

    readonly property bool hasMedia: PlayerService.hasPlayer
    readonly property string title: PlayerService.trackTitle
    readonly property string artist: PlayerService.trackArtist
    readonly property bool playing: PlayerService.isPlaying

    // ---- boyutlar -------------------------------------------------
    readonly property real clockW: Math.min(maxWidth, clockRow.implicitWidth + 34)
    readonly property real mediaW: Math.min(maxWidth, 300)

    readonly property real targetWidth: {
        if (activeName === "calendar") return Math.min(maxWidth, calendarAddOpen ? 820 : 520)
        if (activeName === "island-media") return Math.min(maxWidth, 520)
        if (activeName === "launcher") return Math.min(maxWidth, 520)
        return mediaFace ? mediaW : clockW
    }
    readonly property real targetHeight: {
        if (activeName === "calendar") return Math.min(maxHeight, 300)
        if (activeName === "island-media") return Math.min(maxHeight, 300)
        if (activeName === "launcher") return Math.min(maxHeight, 520)
        return 32
    }
    property real cornerRadius: activeName === "calendar" ? 18 : (expanded ? 24 : 16)
    property real anchorShift: activeName === "calendar" && calendarAddOpen ? 150 : 0

    width: targetWidth
    height: targetHeight

    // Tek morph animasyonu: genişlik / yükseklik / köşe yarıçapı
    Behavior on width {
        NumberAnimation { duration: 400; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
    }
    Behavior on height {
        NumberAnimation { duration: 400; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
    }
    Behavior on cornerRadius {
        NumberAnimation { duration: 400; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
    }
    Behavior on anchorShift {
        NumberAnimation { duration: 400; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
    }

    // Açık içerik 200 ms gecikmeyle belirsin
    property bool _contentVisible: false
    Timer {
        id: contentDelay
        interval: 200
        repeat: false
        onTriggered: root._contentVisible = true
    }
    onExpandedChanged: {
        if (expanded) {
            contentDelay.restart()
        } else {
            contentDelay.stop()
            _contentVisible = false
        }
    }

    // ---- saat -----------------------------------------------------
    property string clockString: "00:00:00"
    function _tickClock() {
        var d = new Date()
        root.clockString = String(d.getHours()).padStart(2, "0") + ":"
            + String(d.getMinutes()).padStart(2, "0") + ":"
            + String(d.getSeconds()).padStart(2, "0")
    }
    Timer {
        interval: 250
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root._tickClock()
    }

    // ---- kapalı medya mini ekolayzırı -----------------------------
    property var _bars: [3, 5, 8, 5, 3]
    property int _eqTick: 0
    Timer {
        interval: 120
        running: !root.expanded && root.mediaFace
        repeat: true
        onTriggered: {
            root._eqTick++
            var arr = []
            var peak = Math.max(AudioLevelService.peakLeft || 0, AudioLevelService.peakRight || 0)
            var vol = Math.pow(peak, 1.2)
            for (var i = 0; i < 5; i++) {
                var base = 3 + Math.abs(Math.sin(i * 1.1 + root._eqTick * 0.25)) * 9
                arr.push(Math.round(vol > 0.02 ? 3 + vol * base * 4 : base * 0.5))
            }
            root._bars = arr
        }
    }

    // ---- arka plan ------------------------------------------------
    Rectangle {
        id: bg
        anchors.fill: parent
        radius: root.cornerRadius
        color: "#000000"
        border.color: root.expanded ? "#222222" : "#2a2a2a"
        border.width: 1
        clip: true

        Item {
            id: contentHost
            anchors.fill: parent

            // ===== KAPALI: saat =====
            Item {
                id: clockFace
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 32
                opacity: (!root.expanded && !root.mediaFace) ? 1 : 0
                scale: (!root.expanded && !root.mediaFace) ? 1 : 0.88
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on scale {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Row {
                    id: clockRow
                    anchors.centerIn: parent
                    Text {
                        width: 72
                        horizontalAlignment: Text.AlignHCenter
                        color: "#ffffff"
                        text: root.clockString
                        font.pixelSize: 14
                        font.bold: true
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                    }
                }
            }

            // ===== KAPALI: mini medya =====
            Item {
                id: mediaFaceItem
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 32
                opacity: (!root.expanded && root.mediaFace) ? 1 : 0
                scale: (!root.expanded && root.mediaFace) ? 1 : 0.88
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on scale {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                Row {
                    id: mediaRow
                    anchors.centerIn: parent
                    spacing: 8

                    Row {
                        spacing: 2
                        anchors.verticalCenter: parent.verticalCenter
                        Repeater {
                            model: 5
                            Rectangle {
                                width: 3
                                height: root._bars.length > index ? root._bars[index] : 3
                                radius: 1.5
                                color: root.playing ? "#ffffff" : "#7a7a7a"
                                anchors.verticalCenter: parent.verticalCenter
                                Behavior on height { NumberAnimation { duration: 100 } }
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(220, implicitWidth)
                        text: {
                            if (!root.hasMedia) return "Medya yok"
                            if (root.title !== "" && root.artist !== "")
                                return root.title + " - " + root.artist
                            return root.title !== "" ? root.title : "Medya"
                        }
                        color: "#ffffff"
                        font.pixelSize: 12
                        font.bold: true
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                        elide: Text.ElideRight
                    }
                }
            }

            // ===== AÇIK içerik =====
            Item {
                id: expandedHost
                anchors.fill: parent
                opacity: root._contentVisible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
                visible: root.expanded || opacity > 0

                Loader {
                    id: calendarLoader
                    anchors.fill: parent
                    active: root.expanded && root.activeName === "calendar"
                    sourceComponent: CalendarPopup {
                        theme: root.theme
                        open: true
                    }
                }

                Loader {
                    id: mediaLoader
                    anchors.fill: parent
                    active: root.expanded && root.activeName === "island-media"
                    sourceComponent: IslandMediaContent {
                        theme: root.theme
                        expanded: root.expanded && root.activeName === "island-media"
                        onCloseRequested: root.closeRequested()
                    }
                }

                Loader {
                    id: launcherLoader
                    anchors.fill: parent
                    active: root.expanded && root.activeName === "launcher"
                    sourceComponent: AppLauncherPopup {
                        theme: root.theme
                        open: true
                    }
                    onLoaded: launcherFocusTimer.restart()
                }

                Timer {
                    id: launcherFocusTimer
                    interval: 260
                    repeat: false
                    onTriggered: {
                        if (launcherLoader.item) {
                            var f = launcherLoader.item.findSearchField ? launcherLoader.item.findSearchField() : null
                            if (f) f.forceActiveFocus()
                        }
                    }
                }
            }
        }
    }

    // Kapalıyken: tıklama + tekerlek ile saat/medya geçişi
    MouseArea {
        anchors.fill: parent
        enabled: !root.expanded
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.mediaFace) {
                root.mediaClicked()
            } else {
                root.mediaFace = false
                root.clockClicked()
            }
        }
        onWheel: (wheel) => {
            root.mediaFace = !root.mediaFace
        }
    }

    // Açıkken üst orta / bar ortası: kapat
    Rectangle {
        visible: root.expanded && !(calendarLoader.item && calendarLoader.item.addPanelOpen)
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 12
        color: "transparent"
        z: 100
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closeRequested()
        }
    }

    // Açıkken medya tıklamasında yüz medya kalsın
    onActiveNameChanged: {
        if (activeName === "island-media") mediaFace = true
        else if (activeName === "calendar") mediaFace = false
    }
}
