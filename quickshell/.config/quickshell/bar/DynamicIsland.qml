// ============================================================
// DİNAMİK ADA — tek morphing kapsül
// Kapalı: saniyeli saat / mini medya (tekerlekle geçiş)
// Açık:   takvim / medya oynatıcı / uygulama arama — aynı kapsül
//         bulunduğu yerden büyüyerek açılır.
// ============================================================
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import qs.services
import qs.components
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
    signal weatherClicked()
    signal closeRequested()
    signal faceSelected(int face)

    readonly property string activeName: isPopupScreen ? AppState.activePopup : ""
    readonly property bool expanded: activeName === "calendar"
        || activeName === "island-media"
        || activeName === "launcher"
        || activeName === "island-weather"
        || activeName === "wallpaper"
        || activeName === "clipboard"
    readonly property bool calendarAddOpen: calendarLoader.item ? !!calendarLoader.item.addPanelOpen : false

    // Kapalıyken hangi yüz gösterilsin: 0 saat, 1 medya, 2 hava durumu
    property int face: 0
    property real _wheelAccum: 0
    property double _wheelLast: 0
    readonly property bool mediaFace: face === 1

    readonly property bool hasMedia: PlayerService.hasPlayer
    readonly property string title: PlayerService.trackTitle
    readonly property string artist: PlayerService.trackArtist
    readonly property bool playing: PlayerService.isPlaying

    // ---- boyutlar -------------------------------------------------
    readonly property real clockW: Math.min(maxWidth, clockRow.implicitWidth + 34)
    readonly property real mediaW: Math.min(maxWidth, Math.max(180, mediaRow.implicitWidth + 32))
    readonly property real weatherW: Math.min(maxWidth, Math.max(162, weatherRow.implicitWidth + 32))

    readonly property real targetWidth: {
        if (activeName === "calendar") return Math.min(maxWidth, 640)
        if (activeName === "island-media") return Math.min(maxWidth, 640)
        if (activeName === "launcher") return Math.min(maxWidth, 520)
        if (activeName === "island-weather") return Math.min(maxWidth, 640)
        if (activeName === "wallpaper") return Math.min(maxWidth, 700)
        if (activeName === "clipboard") return Math.min(maxWidth, 600)
        return face === 2 ? weatherW : (face === 1 ? mediaW : clockW)
    }
    readonly property real targetHeight: {
        if (activeName === "calendar") return Math.min(maxHeight, 360)
        if (activeName === "island-media") return Math.min(maxHeight, 360)
        if (activeName === "launcher") return Math.min(maxHeight, 520)
        if (activeName === "island-weather") return Math.min(maxHeight, 360)
        if (activeName === "wallpaper") return Math.min(maxHeight, 164)
        if (activeName === "clipboard") return Math.min(maxHeight, 360)
        return 32
    }
    property real cornerRadius: (activeName === "calendar" || activeName === "island-media"
        || activeName === "island-weather") ? 18 : (expanded ? 24 : 16)
    property real anchorShift: 0

    width: targetWidth
    height: targetHeight
    focus: expanded
    Keys.onEscapePressed: (event) => {
        if (root.expanded) {
            root.closeRequested()
            event.accepted = true
        }
    }
    Keys.onPressed: (event) => {
        if (!root.expanded)
            return
        var name = root.activeName
        if (name === "launcher" || name === "wallpaper" || name === "clipboard")
            return
        if (name === "calendar" && root.calendarAddOpen)
            return
        var key = event.key
        if (key === Qt.Key_H || key === Qt.Key_Left) {
            root._navigateIslandPage(-1)
            event.accepted = true
        } else if (key === Qt.Key_L || key === Qt.Key_Right) {
            root._navigateIslandPage(1)
            event.accepted = true
        } else if (key === Qt.Key_J || key === Qt.Key_Down) {
            if (root._navigateIslandSubpage(1))
                event.accepted = true
        } else if (key === Qt.Key_K || key === Qt.Key_Up) {
            if (root._navigateIslandSubpage(-1))
                event.accepted = true
        } else if (key === Qt.Key_Space && name === "island-media") {
            var mediaItem = mediaLoader.item
            if (mediaItem && mediaItem.player) {
                mediaItem.player.togglePlaying()
                event.accepted = true
            }
        }
    }
    function _islandOrderIndex(name) {
        if (name === "island-weather") return 0
        if (name === "island-media") return 1
        if (name === "calendar") return 2
        return -1
    }
    function _navigateIslandPage(delta) {
        var idx = root._islandOrderIndex(root.activeName)
        if (idx < 0) return
        var next = (idx + delta + 3) % 3
        if (next === 0) root.weatherClicked()
        else if (next === 1) root.mediaClicked()
        else root.clockClicked()
    }
    function _navigateIslandSubpage(delta) {
        if (root.activeName === "island-weather" && weatherIslandLoader.item) {
            var item = weatherIslandLoader.item
            if (item.islandPage !== undefined)
                item.islandPage = (item.islandPage + (delta > 0 ? 1 : -1) + 3) % 3
            return true
        }
        if (root.activeName === "calendar" && calendarLoader.item && !root.calendarAddOpen) {
            calendarLoader.item.viewMode = calendarLoader.item.viewMode === 1 ? 0 : 1
            return true
        }
        return false
    }

    // Tek morph animasyonu: tüm yüzler aynı ince Apple yayını kullanır.
    Behavior on width {
        NumberAnimation {
            duration: 400
            easing.type: Easing.OutBack
            easing.overshoot: 0.92
        }
    }
    Behavior on height {
        NumberAnimation {
            duration: 400
            easing.type: Easing.OutBack
            easing.overshoot: 0.92
        }
    }
    Behavior on cornerRadius {
        NumberAnimation {
            duration: 400
            easing.type: Easing.OutBack
            easing.overshoot: 0.92
        }
    }
    Behavior on anchorShift {
        NumberAnimation {
            duration: 400
            easing.type: Easing.OutBack
            easing.overshoot: 0.92
        }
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

    // Medya kapalıyken de sanat/söz önbelleğini ısıt.
    Component.onCompleted: LyricsService.request()

    // ---- saat -----------------------------------------------------
    property string clockString: "00:00:00"
    function _tickClock() {
        var d = new Date()
        root.clockString = String(d.getHours()).padStart(2, "0") + ":"
            + String(d.getMinutes()).padStart(2, "0") + ":"
            + String(d.getSeconds()).padStart(2, "0")
    }
    Timer {
        interval: 1000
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
        running: !root.expanded && root.face === 1
        repeat: true
        onTriggered: {
            root._eqTick++
            var arr = []
            var peak = Math.max(AudioLevelService.peakLeft || 0, AudioLevelService.peakRight || 0)
            var vol = Math.pow(peak, 1.2)
            for (var i = 0; i < 5; i++) {
                var base = 3 + Math.abs(Math.sin(i * 1.1 + root._eqTick * 0.25)) * 9
                var h = vol > 0.02 ? 3 + vol * base * 4 : base * 0.5
                // Kapsül gövdesi 32 px: çubuklar 3..16 px aralığında kalmalı,
                // aksi halde tam seste üstten/alttan kırpılıyor.
                arr.push(Math.max(3, Math.min(16, Math.round(h))))
            }
            root._bars = arr
        }
    }

    // ---- arka plan ------------------------------------------------
    Rectangle {
        id: bg
        anchors.fill: parent
        radius: root.cornerRadius
        color: "#0A0A0C"
        border.color: root.expanded ? "#222226" : "#2a2a2e"
        border.width: 1
        clip: true

        Rectangle {
            id: contentMask
            width: contentHost.width
            height: contentHost.height
            radius: root.cornerRadius
            color: "white"
            visible: false
        }

        Item {
            id: contentHost
            anchors.fill: parent
            // Genişlemiş içerik, dış kapsülün yuvarlak köşelerine göre
            // kırpılır; böylece sağ üstte sivri dikdörtgen taşması olmaz.
            layer.enabled: root.expanded
            layer.effect: OpacityMask {
                maskSource: contentMask
            }

            // ===== KAPALI: saat =====
            Item {
                id: clockFace
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 32
                opacity: (!root.expanded && root.face === 0) ? 1 : 0
                scale: (!root.expanded && root.face === 0) ? 1 : 0.88
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Behavior on scale {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
                transform: Translate {
                    x: (0 - root.face) * 16
                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                }

                Row {
                    id: clockRow
                    anchors.centerIn: parent
                    Text {
                        width: 46
                        horizontalAlignment: Text.AlignRight
                        color: root.theme ? root.theme.accentBright : "#ffffff"
                        text: root.clockString.substring(0, 5)
                        font.pixelSize: 14
                        font.bold: true
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                    }
                    Text {
                        width: 28
                        horizontalAlignment: Text.AlignLeft
                        color: root.theme ? root.theme.accentText : "#ffffff"
                        text: root.clockString.substring(5)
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
                opacity: (!root.expanded && root.face === 1) ? 1 : 0
                scale: (!root.expanded && root.face === 1) ? 1 : 0.88
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Behavior on scale {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
                transform: Translate {
                    x: (1 - root.face) * 16
                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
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
                                color: root.playing
                                    ? (root.theme ? root.theme.accentBright : "#ffffff")
                                    : (root.theme ? root.theme.textMuted : "#7a7a7a")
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
                        color: root.theme ? root.theme.accentText : "#ffffff"
                        font.pixelSize: 12
                        font.bold: true
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                        elide: Text.ElideRight
                    }
                }
            }

            // ===== KAPALI: hava durumu =====
            Item {
                id: weatherFaceItem
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 32
                opacity: (!root.expanded && root.face === 2) ? 1 : 0
                scale: (!root.expanded && root.face === 2) ? 1 : 0.88
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Behavior on scale {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
                transform: Translate {
                    x: (2 - root.face) * 16
                    Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                }

                Row {
                    id: weatherRow
                    anchors.centerIn: parent
                    spacing: 7

                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        source: Quickshell.shellDir + "/bar/icons/weather/meteo/fill/" + WeatherService.icon + ".svg"
                        sourceSize.width: 36
                        sourceSize.height: 36
                        width: 18; height: 18
                        fillMode: Image.PreserveAspectFit
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: WeatherService.temp + "\u00B0"
                        color: root.theme ? root.theme.accentText : "#ffffff"
                        font.pixelSize: 14
                        font.bold: true
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                    }

                    Rectangle {
                        width: 1; height: 14
                        color: root.theme ? root.theme.border : "#2a2a2a"
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 120)
                        text: WeatherService.city
                        color: root.theme ? root.theme.textMuted : "#9a9a9a"
                        font.pixelSize: 11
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

                Loader {
                    id: weatherIslandLoader
                    anchors.fill: parent
                    active: root.expanded && root.activeName === "island-weather"
                    sourceComponent: WeatherPopup {
                        theme: root.theme
                        open: true
                        islandMode: true
                    }
                }

                Loader {
                    id: wallpaperIslandLoader
                    anchors.fill: parent
                    active: root.expanded && root.activeName === "wallpaper"
                    sourceComponent: IslandWallpaperContent {
                        theme: root.theme
                        active: root.expanded && root.activeName === "wallpaper"
                        onCloseRequested: root.closeRequested()
                    }
                }

                Loader {
                    id: clipboardIslandLoader
                    anchors.fill: parent
                    active: root.expanded && root.activeName === "clipboard"
                    sourceComponent: IslandClipboardContent {
                        theme: root.theme
                        active: root.expanded && root.activeName === "clipboard"
                        onCloseRequested: root.closeRequested()
                    }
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

    // Tüm açık ada görünümlerinde ortak, zarif kapatma çentiği.
    Rectangle {
        id: closeHandle
        visible: root.expanded
        width: 36
        height: 3.5
        radius: 2
        color: closeHover.containsMouse
            ? Qt.rgba(1, 1, 1, 0.30)
            : Qt.rgba(1, 1, 1, 0.14)
        Behavior on color { ColorAnimation { duration: 150 } }
        anchors.top: parent.top
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        z: 250

        MouseArea {
            id: closeHover
            width: 56
            height: 16
            anchors.centerIn: parent
            hoverEnabled: true
            enabled: root.expanded && root._contentVisible
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closeRequested()
        }
    }

    // Kapalıyken: tıklama + tekerlek ile saat/medya geçişi
    MouseArea {
        anchors.fill: parent
        enabled: !root.expanded
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.face === 1)
                root.mediaClicked()
            else if (root.face === 2)
                root.weatherClicked()
            else
                root.clockClicked()
        }
        onWheel: (wheel) => {
            var dy = wheel.angleDelta.y
            if (dy === 0)
                return
            var now = Date.now()
            // Touchpad yüksek frekanslı küçük deltalar gönderir; 320 ms
            // cooldown ile tek adım. Döngü üçgen sırası: saat → medya → hava → saat.
            // Tekerlek aşağı (dy < 0) = sağdaki sonraki yüz (+1), yukarı = ters yön (-1).
            if (now - root._wheelLast < 320)
                return
            root._wheelLast = now
            root.face = (root.face + (dy > 0 ? -1 : 1) + 3) % 3
        }
    }

    // Açıkken medya tıklamasında yüz medya kalsın
    onFaceChanged: {
        if (!root.expanded)
            root.faceSelected(root.face)
    }
    onActiveNameChanged: {
        if (activeName === "island-media") face = 1
        else if (activeName === "calendar") face = 0
        else if (activeName === "island-weather") face = 2
        if (root.expanded) {
            root.faceSelected(root.face)
            if (activeName === "island-weather" || activeName === "island-media"
                    || activeName === "calendar") {
                Qt.callLater(function() {
                    if (root.expanded && !root.calendarAddOpen)
                        root.forceActiveFocus()
                })
            }
        }
    }
}
