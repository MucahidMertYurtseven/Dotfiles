// ============================================================
// DİNAMİK ADA — 640x360 medya kartı
// Üst sahne 300 px: kapak + sözler; alt bar 46 px: kontroller.
// ============================================================
import QtQuick
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.services
import qs.components

Item {
    id: root
    anchors.fill: parent
    property Item theme: null
    property bool expanded: false

    signal closeRequested()

    readonly property string icons: Quickshell.shellDir + "/bar/icons/"
    readonly property var player: PlayerService.player
    readonly property bool hasPlayer: player !== null
    readonly property bool playing: hasPlayer ? player.isPlaying : false
    readonly property real length: hasPlayer ? Math.max(0, player.length || 0) : 0
    readonly property string title: PlayerService.trackTitle
    readonly property string artist: PlayerService.trackArtist
    readonly property string cover: LyricsService.artPath !== ""
        ? LyricsService.artPath
        : (PlayerService.artUrl !== "" ? PlayerService.artUrl : icons + "default_art.jpg")

    readonly property bool syncedMode: LyricsService.found && LyricsService.synced
        && LyricsService.lines.length > 0
    // Süre bilgisi olmayan (plain) sözler de gösterilir; tüm satırlar söylenmiş gibi parlak.
    readonly property bool plainMode: LyricsService.found && !LyricsService.synced
        && LyricsService.lines.length > 0
    readonly property bool hasLyricsView: syncedMode || plainMode
    // Söz arayüzü ilk kez gerektiğinde yüklenir; bir kez kurulduktan sonra
    // şarkı değişimlerinde yeniden yaratılmaz.
    property bool _lyricsUiLoaded: false
    property bool _soloLoaded: false
    readonly property real playRate: hasPlayer ? Math.max(0.1, player.rate || 1) : 1

    // Kapak gerçek oranı (yüklenen görselden); sözsüz geniş video algısı için
    property real sourceAspect: 1.0
    readonly property bool wideMode: !hasLyricsView && sourceAspect > 1.25

    // 60 FPS zaman enterpolasyonu
    property real smoothPosMs: 0
    property real anchorPosMs: 0
    property double anchorTimeMs: 0
    // Aeri tarzı satır-senkron kaskad (yumuşatılmış): kelimeler satıra
    // girildiği anda soldan sağa 45 ms arayla, 400 ms'de sönümlenerek açılır.
    readonly property int lineWordStaggerMs: 45
    readonly property int lineWordFadeMs: 400
    // Liste, sıradaki satır başlamadan bu kadar önce yukarı kaymaya başlar;
    // vurgu ise gerçek satır başlangıcında kalır (Aeri early_scroll mantığı).
    readonly property int earlyScrollMs: 550

    // cubic-bezier(0.4, 0.0, 0.2, 1.0) — yumuşak giriş/çıkış eğrisi.
    function aeriEase(t) {
        if (t <= 0) return 0
        if (t >= 1) return 1
        var x1 = 0.4, y1 = 0.0, x2 = 0.2, y2 = 1.0
        var u = t
        for (var i = 0; i < 4; i++) {
            var inv = 1 - u
            var x = 3 * inv * inv * u * x1 + 3 * inv * u * u * x2 + u * u * u
            var dx = 3 * inv * inv * x1 + 6 * inv * u * (x2 - x1) + 3 * u * u * (1 - x2)
            if (Math.abs(dx) < 0.00001) break
            u = Math.max(0, Math.min(1, u - (x - t) / dx))
        }
        var k = 1 - u
        return 3 * k * k * u * y1 + 3 * k * u * u * y2 + u * u * u
    }

    readonly property real progress: length > 0
        ? Math.max(0, Math.min(1, smoothPosMs / 1000 / length)) : 0

    readonly property bool shuffled: hasPlayer ? !!player.shuffle : false
    readonly property bool shuffleAvailable: hasPlayer ? !!player.shuffleSupported : false
    readonly property int loopState: hasPlayer ? player.loopState : MprisLoopState.None
    readonly property bool loopAvailable: hasPlayer ? !!player.loopSupported : false
    readonly property bool looping: loopState !== MprisLoopState.None

    readonly property color text2: "#A8A8A8"
    readonly property color text3: "#717173"
    readonly property color controlAccent: theme ? theme.accentBright : "#FFFFFF"
    property color activeFillColor: "#FFFFFF"

    property real appVolume: 1
    property real _lastAppVolume: 1
    property bool appVolumeReady: false
    readonly property bool mprisVolume: hasPlayer && !!player.volumeSupported
    readonly property string mediaAppKey: {
        if (!root.player) return ""
        var p = root.player
        var parts = []
        if (p.identity) parts.push(String(p.identity))
        if (p.desktopEntry) parts.push(String(p.desktopEntry))
        if (p.dbusName) parts.push(String(p.dbusName))
        return parts.join("|")
    }

    function pad(n) { return n < 10 ? "0" + n : "" + n }
    function formatTime(s) {
        if (s <= 0 || !isFinite(s)) return "0:00"
        var t = Math.floor(s), h = Math.floor(t / 3600)
        var m = Math.floor((t % 3600) / 60), sec = t % 60
        if (h > 0) return h + ":" + pad(m) + ":" + pad(sec)
        return m + ":" + pad(sec)
    }
    function _anchor() {
        if (!player) {
            anchorPosMs = 0
            anchorTimeMs = Date.now()
            smoothPosMs = 0
            return
        }
        var p = player.position
        anchorPosMs = (p >= 0 && isFinite(p)) ? p * 1000 : 0
        anchorTimeMs = Date.now()
        smoothPosMs = anchorPosMs
    }
    function seekRatio(ratio) {
        if (!player || !player.canSeek || length <= 0) return
        var target = Math.max(0, Math.min(1, ratio)) * length
        anchorPosMs = target * 1000
        anchorTimeMs = Date.now()
        smoothPosMs = anchorPosMs
        player.position = target
    }
    function cyclingLoop() {
        if (!player || !player.loopSupported) return
        var s = player.loopState
        player.loopState = s === MprisLoopState.None
            ? MprisLoopState.Playlist
            : (s === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None)
    }
    function lineClicked(line) {
        if (!line) return
        seekRatio(line.startMs / 1000 / Math.max(1, length))
    }
    function _loadAppVolume() {
        if (!hasPlayer) {
            appVolume = 1
            appVolumeReady = false
            return
        }
        if (mprisVolume) {
            appVolume = Math.max(0, Math.min(1, player.volume))
            _lastAppVolume = appVolume
            appVolumeReady = true
        } else {
            core.send("media_volume_get", { app: mediaAppKey })
        }
    }
    function _setAppVolume(v) {
        var n = Math.max(0, Math.min(1, v))
        appVolume = n
        if (n > 0.001) _lastAppVolume = n
        if (mprisVolume)
            player.volume = n
        core.send("media_volume_set", { app: mediaAppKey, volume: n })
    }
    function _toggleAppMute() {
        if (appVolume > 0.001)
            _setAppVolume(0)
        else
            _setAppVolume(_lastAppVolume > 0.001 ? _lastAppVolume : 1)
    }

    Image {
        id: aspectProbe
        width: 100; height: 100
        source: root.cover
        sourceSize.width: 160
        sourceSize.height: 160
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        visible: false
        smooth: true
        property int _retryCount: 0
        onStatusChanged: {
            if (status === Image.Ready) {
                _retryCount = 0
                if (paintedHeight > 0)
                    root.sourceAspect = paintedWidth / paintedHeight
            } else if (status === Image.Error) {
                root.sourceAspect = 1.0
                if (_retryCount < 3 && root.cover !== "") {
                    _retryCount += 1
                    aspectRetryTimer.restart()
                }
            }
        }
        Timer {
            id: aspectRetryTimer
            interval: 160
            repeat: false
            onTriggered: {
                aspectProbe.source = ""
                Qt.callLater(function() { aspectProbe.source = root.cover })
            }
        }
        Connections {
            target: root
            function onCoverChanged() {
                aspectProbe._retryCount = 0
                aspectProbe.source = root.cover
            }
        }
    }

    Component.onCompleted: {
        _anchor()
        _loadAppVolume()
    }
    onPlayerChanged: {
        _anchor()
        _loadAppVolume()
    }

    FrameAnimation {
        running: root.playing
        onTriggered: {
            if (!root.hasPlayer) return
            if (root.playing)
                root.smoothPosMs = root.anchorPosMs
                    + (Date.now() - root.anchorTimeMs) * root.playRate
            else
                root.smoothPosMs = root.anchorPosMs
        }
    }

    Connections {
        target: root.player
        function onPositionChanged() { root._anchor() }
        function onPlaybackStateChanged() { root._anchor() }
        function onRateChanged() { root._anchor() }
        function onVolumeChanged() {
            if (root.mprisVolume) {
                root.appVolume = Math.max(0, Math.min(1, root.player.volume))
                root._lastAppVolume = root.appVolume
                root.appVolumeReady = true
            }
        }
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic !== "mediaVolume" || !data) return
            if (data.volume === null || data.volume === undefined) return
            root.appVolume = Math.max(0, Math.min(1, data.volume))
            if (root.appVolume > 0.001) root._lastAppVolume = root.appVolume
            root.appVolumeReady = true
        }
    }

    // ---- ortak parçalar ----------------------------------------
    // Sığmayan uzun metinleri kırpmak yerine yumuşakça kaydırır.
    component MarqueeText: Item {
        id: marquee
        property string text: ""
        property color color: "#FFFFFF"
        property string fontFamily: "Inter"
        property int pixelSize: 15
        property bool bold: false
        property real scrollX: 0

        clip: true

        readonly property real textWidth: measureText.implicitWidth
        readonly property bool overflowing: textWidth > width + 0.5
        readonly property real overflow: Math.max(0, textWidth - width)
        readonly property int scrollDuration: Math.max(1200,
            Math.round(overflow / 45 * 1000))

        Text {
            id: measureText
            visible: false
            text: marquee.text
            font.family: marquee.fontFamily
            font.pixelSize: marquee.pixelSize
            font.weight: marquee.bold ? Font.Bold : Font.Medium
        }

        Text {
            id: visibleText
            y: 0
            text: marquee.text
            color: marquee.color
            font.family: marquee.fontFamily
            font.pixelSize: marquee.pixelSize
            font.weight: marquee.bold ? Font.Bold : Font.Medium
            wrapMode: Text.NoWrap
            elide: Text.ElideNone
            x: marquee.overflowing
                ? marquee.scrollX
                : Math.max(0, (marquee.width - implicitWidth) / 2)
        }

        SequentialAnimation {
            id: marqueeAnim
            running: marquee.overflowing && marquee.visible && marquee.text !== ""
            loops: Animation.Infinite
            PauseAnimation { duration: 1200 }
            NumberAnimation {
                target: marquee
                property: "scrollX"
                from: 0
                to: -marquee.overflow
                duration: marquee.scrollDuration
                easing.type: Easing.InOutSine
            }
            PauseAnimation { duration: 1100 }
            NumberAnimation {
                target: marquee
                property: "scrollX"
                from: -marquee.overflow
                to: 0
                duration: marquee.scrollDuration
                easing.type: Easing.InOutSine
            }
        }

        onOverflowingChanged: {
            if (!overflowing) {
                marqueeAnim.stop()
                scrollX = 0
            }
        }
        onTextChanged: scrollX = 0
    }

    component Ctl: Item {
        id: ctl
        property string iconFile: ""
        property int iconSize: 16
        property bool active: false
        property bool available: true
        property bool badge: false
        signal clicked()
        width: 24; height: 24
        scale: ctlMouse.containsMouse && ctl.available ? 1.08 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: ctlMouse.containsMouse && ctl.available ? "#1E1E20" : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + ctl.iconFile
            iconSize: ctl.iconSize
            iconColor: !ctl.available ? "#4C4C4E"
                : ctl.active ? "#FFFFFF"
                : (ctlMouse.containsMouse ? "#F2F2F2" : "#C6C6C6")
        }
        Rectangle {
            visible: ctl.active && !ctl.badge
            width: 3; height: 3; radius: 1.5
            color: root.controlAccent
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
        }
        Text {
            visible: ctl.active && ctl.badge
            text: "1"
            color: root.controlAccent
            font.pixelSize: 7
            font.bold: true
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 0
        }
        MouseArea {
            id: ctlMouse
            anchors.fill: parent
            enabled: ctl.available
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ctl.clicked()
        }
    }

    component ProgressBar: Item {
        id: progressBar
        property real value: 0
        signal moved(real v)
        height: 12
        readonly property bool hovered: progressMouse.containsMouse || progressMouse.pressed
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: progressBar.hovered ? 6 : 4
            radius: height / 2
            color: "#33FFFFFF"
            Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, Math.min(1, progressBar.value))
                radius: parent.radius
                color: root.controlAccent
            }
        }
        Rectangle {
            visible: progressBar.hovered
            width: 8; height: 8; radius: 4
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(parent.width - width,
                parent.width * Math.max(0, Math.min(1, progressBar.value)) - width / 2))
            color: root.controlAccent
        }
        MouseArea {
            id: progressMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (m) => progressBar.moved(Math.max(0, Math.min(1, m.x / Math.max(1, width))))
            onPositionChanged: (m) => {
                if (pressed) progressBar.moved(Math.max(0, Math.min(1, m.x / Math.max(1, width))))
            }
        }
    }

    component MiniSlider: Item {
        id: mini
        property real value: 0
        signal moved(real v)
        height: 10
        readonly property bool hovered: miniMouse.containsMouse || miniMouse.pressed
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: mini.hovered ? 6 : 4
            radius: height / 2
            color: "#2EFFFFFF"
            Behavior on height { NumberAnimation { duration: 120 } }
            Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, Math.min(1, mini.value))
                radius: parent.radius
                color: root.controlAccent
            }
        }
        MouseArea {
            id: miniMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: (m) => mini.moved(Math.max(0, Math.min(1, m.x / Math.max(1, width))))
            onPositionChanged: (m) => {
                if (pressed) mini.moved(Math.max(0, Math.min(1, m.x / Math.max(1, width))))
            }
        }
    }

    // Quickshell ClippingRectangle (shader tabanlı AA) ile pürüzsüz yuvarlak kapak.
    // İki katmanlı kapak: eski kapak altta sabit kalır, yeni kapak hazır olunca
    // üstte 280 ms'de belirir. Böylece geçişte siyah boşluk/kesik atlama olmaz.
    component AlbumCover: Item {
        id: coverRoot
        property string source: ""
        property bool _hasLoaded: false
        property bool wide: false
        readonly property real coverRadius: wide ? 14 : 16
        width: 172; height: 172

        property string _slotA: ""
        property string _slotB: ""
        property string _wantedSource: ""
        property int _frontSlot: 0
        property int _fadingSlot: -1
        property int _retryCount: 0
        property int _retrySlot: -1

        function _slotSource(slot) {
            return slot === 0 ? coverRoot._slotA : coverRoot._slotB
        }
        function _assignSlot(slot, s) {
            if (slot === 0) coverRoot._slotA = s
            else coverRoot._slotB = s
        }
        function _applySource() {
            var s = coverRoot.source
            if (s === "" || s === coverRoot._wantedSource) return
            coverRoot._retryCount = 0
            coverRoot._wantedSource = s
            if (fadeAnim.running) {
                // Yarıda kalan geçişi iptal et; eski ön katman görünür kalsın.
                fadeAnim.stop()
                var inc = coverRoot._fadingSlot === 0 ? imgA : imgB
                var out = coverRoot._fadingSlot === 0 ? imgB : imgA
                inc.opacity = 0
                out.opacity = 1
                coverRoot._fadingSlot = -1
            }
            if (coverRoot._slotA === "" && coverRoot._slotB === "") {
                coverRoot._frontSlot = 0
                coverRoot._assignSlot(0, s)
                imgA.opacity = 1
                imgB.opacity = 0
            } else {
                var back = coverRoot._frontSlot === 0 ? 1 : 0
                coverRoot._assignSlot(back, s)
                var backImg = back === 0 ? imgA : imgB
                backImg.opacity = 0
            }
        }
        function _slotReady(slot) {
            var s = coverRoot._slotSource(slot)
            if (s !== coverRoot._wantedSource) return
            coverRoot._retryCount = 0
            if (slot === coverRoot._frontSlot) {
                coverRoot._hasLoaded = true
                return
            }
            if (fadeAnim.running) return
            coverRoot._fadingSlot = slot
            var incoming = slot === 0 ? imgA : imgB
            var outgoing = slot === 0 ? imgB : imgA
            incoming.z = 2
            outgoing.z = 1
            incoming.opacity = 0
            fadeAnim.target = incoming
            fadeAnim.restart()
        }
        function _slotFailed(slot) {
            var s = coverRoot._slotSource(slot)
            if (s === "" || s !== coverRoot._wantedSource) return
            if (coverRoot._retryCount < 3) {
                coverRoot._retryCount += 1
                coverRoot._retrySlot = slot
                retryTimer.restart()
            } else {
                var fb = root.icons + "default_art.jpg"
                if (s !== fb) {
                    coverRoot._wantedSource = fb
                    coverRoot._assignSlot(slot, fb)
                }
            }
        }
        function _finishFade() {
            if (coverRoot._fadingSlot < 0) return
            var inc = coverRoot._fadingSlot === 0 ? imgA : imgB
            var out = coverRoot._fadingSlot === 0 ? imgB : imgA
            out.opacity = 0
            inc.opacity = 1
            inc.z = 1
            out.z = 0
            coverRoot._frontSlot = coverRoot._fadingSlot
            coverRoot._fadingSlot = -1
            coverRoot._hasLoaded = true
        }

        NumberAnimation {
            id: fadeAnim
            property: "opacity"
            from: 0
            to: 1
            duration: 280
            easing.type: Easing.OutCubic
            onFinished: coverRoot._finishFade()
        }
        Timer {
            id: retryTimer
            interval: 160
            repeat: false
            onTriggered: {
                var slot = coverRoot._retrySlot
                if (slot < 0) return
                var s = coverRoot._wantedSource
                coverRoot._assignSlot(slot, "")
                Qt.callLater(function() {
                    if (coverRoot._wantedSource === s)
                        coverRoot._assignSlot(slot, s)
                })
            }
        }
        Component.onCompleted: _applySource()
        Connections {
            target: coverRoot
            function onSourceChanged() { coverRoot._applySource() }
        }

        ClippingRectangle {
            anchors.fill: parent
            radius: coverRoot.coverRadius
            antialiasing: true
            color: "#121214"

            Image {
                id: imgA
                anchors.fill: parent
                source: coverRoot._slotA
                sourceSize.width: Math.max(720, Math.round(coverRoot.width * 2))
                sourceSize.height: Math.max(720, Math.round(coverRoot.height * 2))
                fillMode: coverRoot.wide ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
                mipmap: true
                opacity: 1
                z: 1
                onStatusChanged: {
                    if (status === Image.Ready) coverRoot._slotReady(0)
                    else if (status === Image.Error) coverRoot._slotFailed(0)
                }
            }
            Image {
                id: imgB
                anchors.fill: parent
                source: coverRoot._slotB
                sourceSize.width: Math.max(720, Math.round(coverRoot.width * 2))
                sourceSize.height: Math.max(720, Math.round(coverRoot.height * 2))
                fillMode: coverRoot.wide ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
                mipmap: true
                opacity: 0
                z: 1
                onStatusChanged: {
                    if (status === Image.Ready) coverRoot._slotReady(1)
                    else if (status === Image.Error) coverRoot._slotFailed(1)
                }
            }
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + "music-note-symbolic.svg"
            iconSize: 34
            iconColor: "#575759"
            visible: !coverRoot._hasLoaded
                && (imgA.status === Image.Error || imgB.status === Image.Error)
        }
    }

    // Arka plan, kenarlık ve yuvarlak köşeler DynamicIsland'daki ortak bg
    // katmanından gelir (Takvim ile birebir aynı çerçeve).
    // Üst tutamak/klik alanı da DynamicIsland'daki ortak closeHandle'dan gelir;
    // burada ikinci bir tutamak çizme.

    // ============================================================
    // ÜST SAHNE — 640x300
    // ============================================================
    Item {
        id: topStage
        x: 0; y: 0
        width: 640; height: 300

        // ---- sözlü mod: sol blok (50/50, kare kapak + parça bilgisi) ----
        Loader {
            id: leftBlockLoader
            active: root.hasLyricsView || root._lyricsUiLoaded
            x: 16; y: 20
            width: 296; height: 278
            opacity: root.hasLyricsView ? 1 : 0
            visible: opacity > 0
            sourceComponent: Item {
                width: parent ? parent.width : 296
                height: parent ? parent.height : 278

            Item {
                anchors.centerIn: parent
                width: parent.width
                height: 212 + 12 + 24 + 2 + 18

                AlbumCover {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 0
                    width: 212; height: 212
                    source: root.cover
                }
                Text {
                    x: 12; y: 224; width: parent.width - 24; height: 24
                    text: root.hasPlayer ? (root.title !== "" ? root.title : "Bilinmeyen parça") : "Medya yok"
                    color: "#FFFFFF"
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                Text {
                    x: 12; y: 250; width: parent.width - 24; height: 18
                    text: root.hasPlayer
                        ? (root.artist !== "" ? root.artist : "Bilinmeyen sanatçı")
                        : "Bir oynatıcı başlat"
                    color: root.text2
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.pixelSize: 13
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
            }

            }
        }

        // ---- sözsüz mod: geniş video (16:9) veya kare kapak ortada ----
        Loader {
            id: soloStageLoader
            anchors.fill: parent
            active: !root.hasLyricsView || root._soloLoaded
            opacity: root.hasLyricsView ? 0 : 1
            visible: opacity > 0
            onLoaded: Qt.callLater(function() { root._soloLoaded = true })
            sourceComponent: Item {
                width: parent ? parent.width : 640
                height: parent ? parent.height : 300

            AlbumCover {
                id: soloCover
                x: (parent.width - width) / 2
                // Kare kapakta sözlü modun sol bloğuyla aynı dikey denge:
                // tutamaç ile alt kontrol şeridi arasında ortalı durur.
                y: root.wideMode ? 20 : 25
                width: root.wideMode ? 406 : 212
                height: root.wideMode ? 228 : 212
                wide: root.wideMode
                source: root.cover
            }
            Text {
                x: 24
                y: root.wideMode ? 258 : 249
                width: parent.width - 48
                height: root.wideMode ? 26 : 24
                text: root.hasPlayer ? (root.title !== "" ? root.title : "Bilinmeyen parça") : "Medya yok"
                color: "#FFFFFF"
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                font.pixelSize: root.wideMode ? 17 : 16
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
            Text {
                x: 24
                y: root.wideMode ? 280 : 275
                width: parent.width - 48
                height: root.wideMode ? 20 : 18
                text: root.hasPlayer
                    ? (root.artist !== "" ? root.artist : "Bilinmeyen sanatçı")
                    : "Bir oynatıcı başlat"
                color: root.text2
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }

            }
        }

        // ---- sağ blok: kelime karaoke ----
        Loader {
            id: lyricsLoader
            active: root.hasLyricsView || root._lyricsUiLoaded
            onLoaded: Qt.callLater(function() { root._lyricsUiLoaded = true })
            x: 328; y: 20
            width: 296; height: 278
            opacity: root.hasLyricsView ? 1 : 0
            visible: opacity > 0
            enabled: root.hasLyricsView
            Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            sourceComponent: Item {
                id: lyricsContainer
                width: parent ? parent.width : 296
                height: parent ? parent.height : 278

            // Saf native metin; yumuşak alpha OpacityMask ile üst/alt 68 px fade
            Item {
                id: lyricsViewport
                anchors.fill: parent
                layer.enabled: true
                layer.effect: OpacityMask { maskSource: lyricsFadeMask }

            ListView {
                id: lyricsList
                anchors.fill: parent
                clip: true
                spacing: 4
                leftMargin: 0
                rightMargin: 0
                reuseItems: false
                model: LyricsService.lines
                // Vurgu (renk/kaskad/ölçek) gerçek satır zamanında; kaydırma
                // ise sıradaki satıra 420 ms kala başlar (yumuşak geçiş).
                readonly property int activeIndex: root.syncedMode
                    ? LyricsService.lineIndexAt(root.smoothPosMs) : -1
                readonly property int scrollIndex: root.syncedMode
                    ? LyricsService.lineIndexAt(root.smoothPosMs + root.earlyScrollMs) : -1
                currentIndex: scrollIndex
                // Kullanıcı elle gezinirken otomatik takip ve zorunlu ortalamayı kapat.
                property bool browsing: false
                readonly property bool plainMode: root.plainMode
                readonly property int centerInset: Math.max(0, Math.round((height - 42) / 2))
                readonly property int plainInset: 44
                highlightFollowsCurrentItem: root.syncedMode && !browsing
                highlightMoveDuration: 420
                highlightMoveVelocity: -1
                // Aktif söz her zaman dikey merkezde kalır; ilk satır da
                // ortada başlar, son satır ortada bitirir.
                highlightRangeMode: root.syncedMode
                    ? (browsing ? ListView.NoHighlightRange : ListView.StrictlyEnforceRange)
                    : ListView.NoHighlightRange
                preferredHighlightBegin: centerInset
                preferredHighlightEnd: centerInset + 40
                header: Item {
                    width: lyricsList.width
                    height: root.syncedMode ? lyricsList.centerInset : lyricsList.plainInset
                }
                footer: Item {
                    width: lyricsList.width
                    height: root.syncedMode ? lyricsList.centerInset : lyricsList.plainInset
                }
                boundsBehavior: Flickable.StopAtBounds
                interactive: true

                highlight: Item { width: lyricsList.width; height: 42 }
                Behavior on contentY {
                    enabled: !lyricsList.browsing
                    NumberAnimation { duration: 420; easing.type: Easing.InOutCubic }
                }

                readonly property bool currentBelow: {
                    if (!currentItem)
                        return false
                    var target = currentItem.y + currentItem.height / 2 - height / 2
                    return target > contentY + 1
                }

                function _recenter() {
                    if (!root.syncedMode || browsing || count <= 0)
                        return
                    var idx = scrollIndex >= 0 ? scrollIndex : 0
                    positionViewAtIndex(Math.max(0, Math.min(count - 1, idx)), ListView.Center)
                }

                function _modelChanged() {
                    if (root.plainMode) {
                        browsing = false
                        contentY = 0
                    } else if (!browsing) {
                        _recenter()
                    }
                }

                function _returnToCurrent() {
                    if (!root.syncedMode || count <= 0)
                        return
                    var idx = activeIndex >= 0 ? activeIndex : (scrollIndex >= 0 ? scrollIndex : 0)
                    browsing = false
                    positionViewAtIndex(Math.max(0, Math.min(count - 1, idx)), ListView.Center)
                }

                onMovementStarted: browsing = true
                onFlickStarted: browsing = true
                onCountChanged: Qt.callLater(function() { lyricsList._modelChanged() })
                Component.onCompleted: Qt.callLater(function() { lyricsList._modelChanged() })

                WheelHandler {
                    id: lyricsWheel
                    onWheel: (event) => {
                        if (lyricsList.count <= 0)
                            return
                        lyricsList.browsing = true
                        var dy = event.pixelDelta.y !== 0
                            ? event.pixelDelta.y : event.angleDelta.y * 0.75
                        var maxY = Math.max(0, lyricsList.contentHeight - lyricsList.height)
                        lyricsList.contentY = Math.max(0, Math.min(maxY, lyricsList.contentY - dy))
                        event.accepted = true
                    }
                }

                Connections {
                    target: LyricsService
                    function onRequestSeqChanged() { lyricsList.browsing = false }
                    function onLinesChanged() {
                        Qt.callLater(function() { lyricsList._modelChanged() })
                    }
                    function onFoundChanged() {
                        Qt.callLater(function() { lyricsList._modelChanged() })
                    }
                    function onSyncedChanged() {
                        Qt.callLater(function() { lyricsList._modelChanged() })
                    }
                }

                delegate: Item {
                    id: lineItem
                    width: lyricsList.width - lyricsList.leftMargin - lyricsList.rightMargin
                    height: rowContent.implicitHeight + 2
                    property var line: modelData
                    readonly property bool isCurrentLine: lyricsList.plainMode
                        || index === lyricsList.activeIndex
                    // Tüm söylenmeyen/geçmiş satırlar aynı sabit renkte ve netsiz
                    // görünür; mesafeye göre renk/opaklık/blur değişmez.
                    opacity: 1.0
                    // Aeri tarzı: aktif satır çok hafif büyüyerek öne çıkar.
                    scale: isCurrentLine ? 1.0 : 0.97
                    transformOrigin: Item.Left
                    Behavior on scale {
                        NumberAnimation { duration: 340; easing.type: Easing.InOutCubic }
                    }

                    Item {
                        id: blurSource
                        anchors.fill: parent
                        anchors.margins: -28
                        visible: false

                        Item {
                            id: rowContent
                            x: 40; y: 28
                            width: lyricsList.width - 34
                            // blurSource gizli olduğu için çocukların `visible` değeri
                            // efektif olarak false döner; yükseklik hesabında açık bayrak kullan.
                            readonly property bool hasWords: (lineItem.line.words || []).length > 0
                            // Satır-senkron sözler: kelimeler kelime zamanı olmadan
                            // soldan sağa kaskadla açılır (plainMode hariç).
                            readonly property bool lineCascade: !hasWords && !lyricsList.plainMode
                            readonly property var lineTokens: {
                                if (!lineCascade) return []
                                var text = String(lineItem.line.text || "").trim()
                                return text === "" ? [] : text.split(/\s+/)
                            }
                            readonly property bool hasTranslation: String(lineItem.line.translation || "").trim().length > 0
                            readonly property real mainHeight: {
                                if (hasWords) return Math.max(30, wordsFlow.implicitHeight + 12)
                                if (lineCascade) return Math.max(30, lineWordsFlow.implicitHeight + 12)
                                return Math.max(30, plainText.implicitHeight)
                            }
                            implicitHeight: mainHeight + (hasTranslation
                                ? translationText.implicitHeight + 2 : 0)
                            height: implicitHeight

                            Flow {
                                id: wordsFlow
                                x: 0
                                y: 6
                                width: rowContent.width
                                spacing: 4
                                visible: rowContent.hasWords
                                Repeater {
                                    model: lineItem.line.words || []
                                    delegate: Item {
                                        id: wordItem
                                        property var wordData: modelData
                                        property string cleanWord: String(wordData.word || "").trim()
                                        property bool activeLine: lineItem.isCurrentLine
                                        property real fill: {
                                            if (!activeLine || cleanWord === "") return 0
                                            var at = root.smoothPosMs
                                            if (at <= wordData.startMs) return 0
                                            if (at >= wordData.endMs) return 1
                                            return (at - wordData.startMs)
                                                / Math.max(1, wordData.endMs - wordData.startMs)
                                        }
                                        readonly property real availWidth: rowContent.width
                                        readonly property bool wraps: cleanWord !== ""
                                            && wordText.implicitWidth > availWidth
                                        width: cleanWord === "" ? 0
                                            : Math.min(wordText.implicitWidth, availWidth)
                                        height: wordText.height
                                        visible: cleanWord !== ""

                                        Text {
                                            id: wordText
                                            width: wordItem.width
                                            text: wordItem.cleanWord
                                            color: "#4DFFFFFF"
                                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                                            font.pixelSize: 17
                                            font.weight: Font.Bold
                                            textFormat: Text.PlainText
                                            wrapMode: wordItem.wraps ? Text.Wrap : Text.NoWrap
                                        }
                                        Item {
                                            width: wordItem.activeLine
                                                ? wordText.width * wordItem.fill : 0
                                            height: wordText.height
                                            clip: true
                                            Text {
                                                width: wordText.width
                                                text: wordItem.cleanWord
                                                color: root.activeFillColor
                                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                                                font.pixelSize: 17
                                                font.weight: Font.Bold
                                                textFormat: Text.PlainText
                                                wrapMode: wordText.wrapMode
                                            }
                                        }
                                    }
                                }
                            }

                            // Satır-senkron (kelime zamanı olmayan) sözler: Aeri
                            // tarzı soldan sağa kaskad. Her kelime satır başından
                            // itibaren 50 ms arayla 330 ms'de sönümlenerek beyaza döner.
                            Flow {
                                id: lineWordsFlow
                                x: 0
                                y: 6
                                width: rowContent.width
                                spacing: 4
                                visible: rowContent.lineCascade
                                Repeater {
                                    model: rowContent.lineTokens
                                    delegate: Item {
                                        id: lineWordItem
                                        property string cleanWord: String(modelData || "")
                                        property int wordIndex: index
                                        property bool activeLine: lineItem.isCurrentLine
                                        property real lit: {
                                            if (!activeLine || cleanWord === "") return 0
                                            var at = root.smoothPosMs
                                            var lineStart = Number(lineItem.line.startMs || 0)
                                            if (at < lineStart) return 0
                                            var startAt = lineStart + wordIndex * root.lineWordStaggerMs
                                            if (at <= startAt) return 0
                                            var t = Math.min(1, (at - startAt) / root.lineWordFadeMs)
                                            return root.aeriEase(t)
                                        }
                                        readonly property real availWidth: rowContent.width
                                        readonly property bool wraps: cleanWord !== ""
                                            && lineWordText.implicitWidth > availWidth
                                        width: cleanWord === "" ? 0
                                            : Math.min(lineWordText.implicitWidth, availWidth)
                                        height: lineWordText.height
                                        visible: cleanWord !== ""

                                        Text {
                                            id: lineWordText
                                            width: lineWordItem.width
                                            text: lineWordItem.cleanWord
                                            color: "#4DFFFFFF"
                                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                                            font.pixelSize: 17
                                            font.weight: Font.Bold
                                            textFormat: Text.PlainText
                                            wrapMode: lineWordItem.wraps ? Text.Wrap : Text.NoWrap
                                        }
                                        Text {
                                            width: lineWordText.width
                                            text: lineWordText.text
                                            color: root.activeFillColor
                                            opacity: lineWordItem.lit
                                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                                            font.pixelSize: 17
                                            font.weight: Font.Bold
                                            textFormat: Text.PlainText
                                            wrapMode: lineWordText.wrapMode
                                        }
                                    }
                                }
                            }

                            Text {
                                id: plainText
                                visible: lyricsList.plainMode
                                x: 0
                                width: rowContent.width
                                topPadding: 6
                                bottomPadding: 6
                                leftPadding: 4
                                rightPadding: 16
                                text: lineItem.line.text || ""
                                color: lineItem.isCurrentLine ? root.activeFillColor : "#4DFFFFFF"
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                                font.pixelSize: 17
                                font.weight: Font.Bold
                                wrapMode: Text.Wrap
                            }

                            Text {
                                id: translationText
                                visible: rowContent.hasTranslation
                                x: 0
                                y: rowContent.mainHeight + 2
                                width: rowContent.width
                                text: lineItem.line.translation || ""
                                color: lineItem.isCurrentLine ? "#FFFFFFFF" : "#4DFFFFFF"
                                opacity: lineItem.isCurrentLine ? 0.55 : 1.0
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                            }
                        }

                    MultiEffect {
                        anchors.fill: blurSource
                        source: blurSource
                        visible: true
                        blurEnabled: false
                        autoPaddingEnabled: false
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.lineClicked(lineItem.line)
                    }
                }
            }

            }

            // 68 px üst/alt eased alpha maske (0.0 → 0.08 → 0.25 → 0.55 → 0.85 → 1.0)
            Item {
                id: lyricsFadeMask
                anchors.fill: parent
                visible: false
                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: parent.top
                    height: 68
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: "#00FFFFFF" }
                        GradientStop { position: 0.08; color: "#14FFFFFF" }
                        GradientStop { position: 0.25; color: "#40FFFFFF" }
                        GradientStop { position: 0.55; color: "#8CFFFFFF" }
                        GradientStop { position: 0.85; color: "#D9FFFFFF" }
                        GradientStop { position: 1.0; color: "#FFFFFFFF" }
                    }
                }
                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: parent.top; anchors.bottom: parent.bottom
                    anchors.topMargin: 68; anchors.bottomMargin: 68
                    color: "#FFFFFFFF"
                }
                Rectangle {
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 68
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: "#FFFFFFFF" }
                        GradientStop { position: 0.15; color: "#D9FFFFFF" }
                        GradientStop { position: 0.45; color: "#8CFFFFFF" }
                        GradientStop { position: 0.75; color: "#40FFFFFF" }
                        GradientStop { position: 0.92; color: "#14FFFFFF" }
                        GradientStop { position: 1.0; color: "#00FFFFFF" }
                    }
                }
            }

            // Elle gezinirken mevcut söze dönüş oku
            Rectangle {
                id: jumpToCurrent
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                width: 34; height: 34; radius: 17
                z: 20
                visible: opacity > 0
                enabled: root.syncedMode && lyricsList.browsing && lyricsList.count > 0
                opacity: enabled ? 1 : 0
                scale: enabled ? 1 : 0.85
                color: jumpMouse.containsMouse ? "#2C2C2F" : "#1E1E20"
                border.color: "#303033"
                border.width: 1
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 120 } }

                ColorizedIcon {
                    anchors.centerIn: parent
                    source: root.icons + "chevron-left-symbolic.svg"
                    iconSize: 16
                    iconColor: "#E6E6E6"
                    rotation: lyricsList.currentBelow ? -90 : 90
                }
                MouseArea {
                    id: jumpMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: lyricsList._returnToCurrent()
                }
            }



            }
        }
    }

    // ============================================================
    // ALT KONTROL ŞERİDİ — 640x46, bottomMargin 8
    // ============================================================
    Item {
        x: 0; y: 306
        width: 640; height: 46

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            spacing: 14

            Row {
                Layout.alignment: Qt.AlignVCenter
                spacing: 10
                Ctl {
                    iconFile: "shuffle-symbolic.svg"; iconSize: 15
                    active: root.shuffled; available: root.shuffleAvailable
                    onClicked: if (root.player) root.player.shuffle = !root.player.shuffle
                }
                Ctl {
                    iconFile: "media-skip-backward-symbolic.svg"; iconSize: 18
                    available: root.hasPlayer
                    onClicked: if (root.player) root.player.previous()
                }
                Ctl {
                    iconFile: root.playing
                        ? "media-playback-pause-symbolic.svg"
                        : "media-playback-start-symbolic.svg"
                    iconSize: 20
                    available: root.hasPlayer
                    onClicked: if (root.player) root.player.togglePlaying()
                }
                Ctl {
                    iconFile: "media-skip-forward-symbolic.svg"; iconSize: 18
                    available: root.hasPlayer
                    onClicked: if (root.player) root.player.next()
                }
                Ctl {
                    iconFile: "repeat-symbolic.svg"; iconSize: 15
                    active: root.looping; available: root.loopAvailable
                    badge: root.loopState === MprisLoopState.Track
                    onClicked: root.cyclingLoop()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 8
                Text {
                    Layout.preferredWidth: 36
                    text: root.formatTime(root.smoothPosMs / 1000)
                    color: root.text3
                    horizontalAlignment: Text.AlignRight
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.pixelSize: 11
                }
                ProgressBar {
                    Layout.fillWidth: true
                    value: root.progress
                    onMoved: (v) => root.seekRatio(v)
                }
                Text {
                    Layout.preferredWidth: 40
                    text: "-" + root.formatTime(Math.max(0, root.length - root.smoothPosMs / 1000))
                    color: root.text3
                    horizontalAlignment: Text.AlignLeft
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.pixelSize: 11
                }
            }

            Row {
                Layout.alignment: Qt.AlignVCenter
                spacing: 8
                ColorizedIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: root.icons + (root.appVolume <= 0.001
                        ? "audio-volume-muted-symbolic.svg" : "audio-volume-high-symbolic.svg")
                    iconSize: 15
                    iconColor: root.text2
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._toggleAppMute()
                    }
                }
                MiniSlider {
                    width: 84
                    anchors.verticalCenter: parent.verticalCenter
                    value: root.appVolume
                    onMoved: (v) => root._setAppVolume(v)
                }
            }
        }
    }
}
