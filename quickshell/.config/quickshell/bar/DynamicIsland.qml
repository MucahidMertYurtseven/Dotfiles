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

    // Ana ada sayfaları arası (Hava ↔ Medya ↔ Takvim) yatay geçiş durumu
    property string _prevActiveName: ""
    property string _mainFrom: ""
    property real _mainProgress: 1
    property int _mainDir: 1
    property bool _mainAnimating: false
    property int _pendingMainDir: 0
    property int _pendingMainDelta: 0
    property bool _preloadWeather: false
    property bool _preloadCalendar: false
    property bool _preloadMedia: false
    property bool _preloadReady: false
    property bool _keepWeather: false
    property bool _keepCalendar: false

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
        // Yerleşim: solda Hava, ortada Takvim/Saat, sağda Medya.
        if (name === "island-weather") return 0
        if (name === "calendar") return 1
        if (name === "island-media") return 2
        return -1
    }
    function _islandPageName(index) {
        if (index === 0) return "island-weather"
        if (index === 1) return "calendar"
        if (index === 2) return "island-media"
        return ""
    }
    function _navigateIslandPage(delta) {
        var idx = root._islandOrderIndex(root.activeName)
        if (idx < 0) return
        // Geçiş sürerken ara durumdan sıçramamak için isteği sıraya al.
        if (root._mainAnimating) {
            root._pendingMainDelta = delta
            return
        }
        var next = (idx + delta + 3) % 3
        root._pendingMainDir = delta
        if (next === 0) root.weatherClicked()
        else if (next === 1) root.clockClicked()
        else root.mediaClicked()
    }
    function _preloadPage(name) {
        if (name === "island-weather") root._preloadWeather = true
        else if (name === "calendar") root._preloadCalendar = true
        else if (name === "island-media") root._preloadMedia = true
    }
    function _startPreload() {
        var idx = root._islandOrderIndex(root.activeName)
        if (!root.expanded || idx < 0) return
        // Görünen sayfa zaten yüklü; diğerleri açılış animasyonu bitince
        // boşta hazırlanır (geçişlerde bileşen yaratma donması olmasın).
        root._preloadPage(root.activeName)
        if (!root._preloadReady && !preloadDelay.running)
            preloadDelay.restart()
    }
    function _preloadNextMissing() {
        if (!root._preloadWeather) root._preloadWeather = true
        else if (!root._preloadCalendar) root._preloadCalendar = true
        else if (!root._preloadMedia) root._preloadMedia = true
    }
    Timer {
        id: preloadDelay
        interval: 420
        repeat: false
        onTriggered: {
            if (root.expanded)
                root._preloadReady = true
        }
    }
    Timer {
        id: preloadTimer
        interval: 90
        repeat: true
        running: root.expanded && root._preloadReady && !root._mainAnimating
            && !(root._preloadWeather && root._preloadCalendar && root._preloadMedia)
        onTriggered: root._preloadNextMissing()
    }
    function _mainX(key) {
        if (!root._mainAnimating)
            return key === root.activeName ? 0 : root._mainDir * root.width
        if (key === root.activeName)
            return root._mainDir * root.width * (1 - root._mainProgress)
        if (key === root._mainFrom)
            return -root._mainDir * root.width * root._mainProgress
        return root._mainDir * root.width
    }
    function _mainOpacity(key) {
        if (!root._mainAnimating)
            return key === root.activeName ? 1 : 0
        var p = Math.max(0, Math.min(1, root._mainProgress))
        if (key === root.activeName) return 0.55 + 0.45 * p
        if (key === root._mainFrom) return 1.0 - 0.45 * p
        return 0
    }
    function _mainVisible(key) {
        if (root._mainAnimating)
            return key === root.activeName || key === root._mainFrom
        return key === root.activeName
    }
    NumberAnimation {
        id: mainPageAnim
        target: root
        property: "_mainProgress"
        from: 0; to: 1
        duration: 360
        easing.type: Easing.OutBack
        easing.overshoot: 0.25
        onFinished: {
            root._mainFrom = ""
            root._mainProgress = 1
            root._mainAnimating = false
            if (root._pendingMainDelta !== 0) {
                var delta = root._pendingMainDelta
                root._pendingMainDelta = 0
                Qt.callLater(function() { root._navigateIslandPage(delta) })
            }
        }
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
            _startPreload()
        } else {
            contentDelay.stop()
            _contentVisible = false
            preloadDelay.stop()
            _preloadReady = false
            _preloadWeather = false
            _preloadCalendar = false
            _preloadMedia = false
            _pendingMainDelta = 0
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
        id: clockTimer
        interval: 1000
        // Saniyeli saat yalnızca saat yüzü kapalıyken görünür; diğer yüzlerde
        // ve açık adadayken boşuna tetiklenmesin.
        running: !root.expanded && root.face === 0
        repeat: true
        triggeredOnStart: true
        onTriggered: root._tickClock()
    }


    // ---- kapalı medya mini ekolayzırı -----------------------------
    property var _bars: [3, 5, 8, 5, 3]
    property int _eqTick: 0
    Timer {
        id: eqTimer
        interval: 120
        // Sessizken/duraklatılmışken 8 Hz'lik görselleştirici çizimi yapma.
        running: !root.expanded && root.face === 1 && root.playing
            && Math.max(AudioLevelService.peakLeft || 0, AudioLevelService.peakRight || 0) > 0.02
        repeat: true
        onRunningChanged: if (!running) root._bars = [3, 3, 3, 3, 3]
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
        color: "#000000"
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

                Item {
                    id: mainPages
                    anchors.fill: parent
                    clip: true

                    Loader {
                        id: calendarLoader
                        width: parent.width
                        height: parent.height
                        y: 0
                        x: root._mainX("calendar")
                        opacity: root._mainOpacity("calendar")
                        visible: root._mainVisible("calendar")
                        active: (root.expanded && (root.activeName === "calendar"
                            || root._preloadCalendar
                            || (root._mainAnimating && root._mainFrom === "calendar")))
                            || (root.isPopupScreen && root._keepCalendar)
                        sourceComponent: CalendarPopup {
                            theme: root.theme
                            open: root.expanded && (root.activeName === "calendar"
                                || (root._mainAnimating && root._mainFrom === "calendar"))
                        }
                        onLoaded: root._keepCalendar = true
                    }

                    Loader {
                        id: mediaLoader
                        width: parent.width
                        height: parent.height
                        y: 0
                        x: root._mainX("island-media")
                        opacity: root._mainOpacity("island-media")
                        visible: root._mainVisible("island-media")
                        active: root.expanded && (root.activeName === "island-media"
                            || root._preloadMedia
                            || (root._mainAnimating && root._mainFrom === "island-media"))
                        sourceComponent: IslandMediaContent {
                            theme: root.theme
                            expanded: root.expanded
                            onCloseRequested: root.closeRequested()
                        }
                    }

                    Loader {
                        id: weatherIslandLoader
                        width: parent.width
                        height: parent.height
                        y: 0
                        x: root._mainX("island-weather")
                        opacity: root._mainOpacity("island-weather")
                        visible: root._mainVisible("island-weather")
                        active: (root.expanded && (root.activeName === "island-weather"
                            || root._preloadWeather
                            || (root._mainAnimating && root._mainFrom === "island-weather")))
                            || (root.isPopupScreen && root._keepWeather)
                        sourceComponent: WeatherPopup {
                            theme: root.theme
                            open: true
                            islandMode: true
                            islandVisible: root.expanded && (root.activeName === "island-weather"
                                || (root._mainAnimating && root._mainFrom === "island-weather"))
                        }
                        onLoaded: root._keepWeather = true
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
        if (root.face === 0) root._tickClock()
        if (!root.expanded)
            root.faceSelected(root.face)
    }
    onActiveNameChanged: {
        var oldActive = root._prevActiveName
        root._prevActiveName = activeName
        var oldIndex = root._islandOrderIndex(oldActive)
        var newIndex = root._islandOrderIndex(activeName)
        if (root.expanded && oldIndex >= 0 && newIndex >= 0 && oldActive !== activeName) {
            var dir = root._pendingMainDir
            if (dir === 0)
                dir = newIndex === (oldIndex + 1) % 3 ? 1 : -1
            root._pendingMainDir = 0
            root._mainFrom = oldActive
            root._mainDir = dir
            root._mainProgress = 0
            root._mainAnimating = true
            mainPageAnim.restart()
        } else {
            root._pendingMainDir = 0
            mainPageAnim.stop()
            root._mainFrom = ""
            root._mainProgress = 1
            root._mainAnimating = false
        }
        if (activeName === "island-media") face = 1
        else if (activeName === "calendar") face = 0
        else if (activeName === "island-weather") face = 2
        if (root.expanded) {
            if (root._islandOrderIndex(activeName) >= 0)
                root._startPreload()
            if (!root._mainAnimating)
                root._pendingMainDelta = 0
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
