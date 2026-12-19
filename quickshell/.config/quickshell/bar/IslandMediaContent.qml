// ============================================================
// DİNAMİK ADA — 560x316 medya kartı
// Üst sahne 256 px: kapak + sözler; alt bar 44 px: kontroller.
// ============================================================
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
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

    // Albüm kapağı kenarlarından türetilen ambilight renkleri (qs-core).
    readonly property var artGlow: LyricsService.artGlow || ({})
    readonly property bool hasArtGlow: !!(artGlow && artGlow.left)
    readonly property color glowLeft: hasArtGlow ? String(artGlow.left) : "transparent"
    readonly property color glowRight: hasArtGlow ? String(artGlow.right) : "transparent"
    readonly property color glowTop: hasArtGlow ? String(artGlow.top) : "transparent"
    readonly property color glowBottom: hasArtGlow ? String(artGlow.bottom) : "transparent"

    readonly property bool syncedMode: LyricsService.found && LyricsService.synced
        && LyricsService.lines.length > 0
    readonly property real playRate: hasPlayer ? Math.max(0.1, player.rate || 1) : 1

    // 60 FPS zaman enterpolasyonu
    property real smoothPosMs: 0
    property real anchorPosMs: 0
    property double anchorTimeMs: 0

    readonly property real progress: length > 0
        ? Math.max(0, Math.min(1, smoothPosMs / 1000 / length)) : 0

    readonly property bool shuffled: hasPlayer ? !!player.shuffle : false
    readonly property bool shuffleAvailable: hasPlayer ? !!player.shuffleSupported : false
    readonly property int loopState: hasPlayer ? player.loopState : MprisLoopState.None
    readonly property bool loopAvailable: hasPlayer ? !!player.loopSupported : false
    readonly property bool looping: loopState !== MprisLoopState.None

    readonly property color text2: "#A8A8AD"
    readonly property color text3: "#6F6F75"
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
            radius: 8
            color: ctl.active
                ? Qt.rgba(root.controlAccent.r, root.controlAccent.g, root.controlAccent.b, 0.15)
                : "transparent"
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + ctl.iconFile
            iconSize: ctl.iconSize
            iconColor: !ctl.available ? "#4A4A50"
                : ctl.active ? root.controlAccent
                : (ctlMouse.containsMouse ? "#FFFFFF" : "#D8D8DC")
        }
        Rectangle {
            visible: ctl.active && !ctl.badge
            width: 4; height: 4; radius: 2
            color: root.controlAccent
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 0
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

    // MultiEffect + layer mask ile gerçek yuvarlak kapak.
    component AlbumCover: Item {
        id: coverRoot
        property string source: ""
        width: 172; height: 172

        // Kapak kenar renklerinden yumuşak ambilight halesi.
        Item {
            id: glowLayer
            x: -24; y: -14
            width: coverRoot.width + 48
            height: coverRoot.height + 24
            opacity: root.hasArtGlow ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

            Item {
                id: glowSource
                anchors.fill: parent
                visible: false

                Rectangle { // sol kenar
                    x: 0; y: 0; width: 24; height: parent.height
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop {
                            position: 1.0
                            color: root.glowLeft
                            Behavior on color { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
                        }
                    }
                }
                Rectangle { // sağ kenar
                    x: glowSource.width - 24; y: 0; width: 24; height: parent.height
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {
                            position: 0.0
                            color: root.glowRight
                            Behavior on color { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
                        }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
                Rectangle { // üst kenar
                    x: 24; y: 0; width: coverRoot.width; height: 14
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop {
                            position: 1.0
                            color: root.glowTop
                            Behavior on color { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
                        }
                    }
                }
                Rectangle { // alt kenar
                    x: 24; y: 14 + coverRoot.height
                    width: coverRoot.width; height: 10
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop {
                            position: 0.0
                            color: root.glowBottom
                            Behavior on color { ColorAnimation { duration: 420; easing.type: Easing.OutCubic } }
                        }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
            }

            MultiEffect {
                anchors.fill: glowSource
                source: glowSource
                blurEnabled: true
                blurMax: 22
                blur: 0.95
                autoPaddingEnabled: false
                opacity: 0.58
            }
        }

        Image {
            id: coverImage
            anchors.fill: parent
            source: coverRoot.source
            sourceSize.width: 360
            sourceSize.height: 360
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            visible: false
        }
        Rectangle {
            id: coverMask
            anchors.fill: parent
            radius: 16
            color: "#FFFFFF"
            layer.enabled: true
            visible: true
            z: -1
        }
        MultiEffect {
            anchors.fill: parent
            source: coverImage
            maskEnabled: true
            maskSource: coverMask
            visible: coverImage.status === Image.Ready
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + "music-note-symbolic.svg"
            iconSize: 34
            iconColor: "#55555C"
            visible: coverImage.status !== Image.Ready
        }
    }

    // Arka plan, kenarlık ve yuvarlak köşeler DynamicIsland'daki ortak bg
    // katmanından gelir (Takvim ile birebir aynı çerçeve).

    // Üst tutamak
    Item {
        width: parent.width; height: 22; anchors.top: parent.top; z: 30
        Rectangle {
            width: 40; height: 3; radius: 1.5
            anchors.top: parent.top; anchors.topMargin: 5
            anchors.horizontalCenter: parent.horizontalCenter
            color: Qt.rgba(1, 1, 1, 0.14)
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closeRequested()
        }
    }

    // ============================================================
    // ÜST SAHNE — 560x256
    // ============================================================
    Item {
        id: topStage
        x: 0; y: 0
        width: 560; height: 256

        // ---- sol blok: kapak + şarkı bilgisi ----
        Item {
            id: leftBlock
            x: root.syncedMode ? 0 : (topStage.width - width) / 2
            y: 18
            width: 280; height: 238
            Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            AlbumCover {
                x: (parent.width - width) / 2
                y: 0
                source: root.cover
            }
            MarqueeText {
                x: 12; y: 182; width: parent.width - 24; height: 20
                text: root.hasPlayer ? (root.title !== "" ? root.title : "Bilinmeyen parça") : "Medya yok"
                color: "#FFFFFF"
                fontFamily: root.theme ? root.theme.fontFamily : "Inter"
                pixelSize: 15
                bold: true
            }
            MarqueeText {
                x: 12; y: 205; width: parent.width - 24; height: 16
                text: root.hasPlayer
                    ? (root.artist !== "" ? root.artist : "Bilinmeyen sanatçı")
                    : "Bir oynatıcı başlat"
                color: root.text2
                fontFamily: root.theme ? root.theme.fontFamily : "Inter"
                pixelSize: 12
                bold: false
            }
        }

        // ---- sağ blok: kelime karaoke ----
        Item {
            id: lyricsContainer
            x: 280; y: 14
            width: 280; height: 244
            opacity: root.syncedMode ? 1 : 0
            visible: opacity > 0
            enabled: root.syncedMode
            Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            // Saf native metin; sönüm viewport gradyanlarıyla
            ListView {
                id: lyricsList
                anchors.fill: parent
                clip: true
                spacing: 4
                leftMargin: 0
                rightMargin: 0
                reuseItems: false
                model: LyricsService.lines
                currentIndex: Math.max(0, LyricsService.lineIndexAt(root.smoothPosMs))
                highlightFollowsCurrentItem: true
                highlightMoveDuration: 320
                highlightMoveVelocity: -1
                // Aktif söz her zaman dikey merkezde kalır; ilk satır da
                // ortada başlar, son satır ortada bitirir.
                highlightRangeMode: ListView.StrictlyEnforceRange
                preferredHighlightBegin: Math.round((lyricsContainer.height - 40) / 2)
                preferredHighlightEnd: Math.round((lyricsContainer.height - 40) / 2) + 40
                header: Item {
                    width: lyricsList.width
                    height: Math.max(0, Math.round((lyricsContainer.height - 40) / 2))
                }
                footer: Item {
                    width: lyricsList.width
                    height: Math.max(0, Math.round((lyricsContainer.height - 40) / 2))
                }
                boundsBehavior: Flickable.StopAtBounds
                interactive: true

                highlight: Item { width: lyricsList.width; height: 40 }
                Behavior on contentY {
                    NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
                }

                delegate: Item {
                    id: lineItem
                    width: lyricsList.width - lyricsList.leftMargin - lyricsList.rightMargin
                    height: rowContent.implicitHeight + 2
                    property var line: modelData
                    readonly property bool isCurrentLine: index === lyricsList.currentIndex
                    readonly property int lineDistance: index - lyricsList.currentIndex
                    readonly property bool isPastLine: lineDistance < 0
                    readonly property int distAbs: Math.abs(lineDistance)
                    readonly property real blurAmount: isCurrentLine ? 0.0
                        : isPastLine ? (lineDistance === -1 ? 0.14 : 0.24)
                        : distAbs === 1 ? 0.08
                        : distAbs === 2 ? 0.15
                        : distAbs === 3 ? 0.23
                        : 0.30
                    readonly property real lineOpacity: isCurrentLine ? 1.0
                        : isPastLine ? (lineDistance === -1 ? 0.26 : 0.14)
                        : distAbs === 1 ? 0.78
                        : distAbs === 2 ? 0.55
                        : distAbs === 3 ? 0.32
                        : 0.15
                    opacity: lineOpacity
                    scale: 1.0

                    Item {
                        id: blurSource
                        anchors.fill: parent
                        anchors.margins: -28
                        visible: false

                        Item {
                            id: rowContent
                            x: 40; y: 28
                            width: lyricsList.width - 34
                            readonly property real mainHeight: Math.max(30,
                                wordsFlow.implicitHeight + 12,
                                plainText.visible ? plainText.implicitHeight : 0)
                            implicitHeight: mainHeight + (translationText.visible
                                ? translationText.implicitHeight + 2 : 0)
                            height: implicitHeight

                            Flow {
                                id: wordsFlow
                                x: 0
                                y: 6
                                width: rowContent.width
                                spacing: 4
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
                                            color: lineItem.isCurrentLine ? "#4DFFFFFF" : "#42FFFFFF"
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

                            Text {
                                id: plainText
                                visible: (lineItem.line.words || []).length === 0
                                x: 0
                                width: rowContent.width
                                topPadding: 6
                                bottomPadding: 6
                                leftPadding: 4
                                rightPadding: 16
                                text: lineItem.line.text || ""
                                color: lineItem.isCurrentLine ? root.activeFillColor : "#42FFFFFF"
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                                font.pixelSize: 17
                                font.weight: Font.Bold
                                wrapMode: Text.Wrap
                            }

                            Text {
                                id: translationText
                                visible: String(lineItem.line.translation || "").trim().length > 0
                                x: 0
                                y: rowContent.mainHeight + 2
                                width: rowContent.width
                                text: lineItem.line.translation || ""
                                color: "#FFFFFFFF"
                                opacity: 0.55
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
                        blurEnabled: !lineItem.isCurrentLine
                        blurMax: 24
                        blur: lineItem.blurAmount
                        autoPaddingEnabled: false
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.lineClicked(lineItem.line)
                    }
                }
            }

            // Sabit viewport gradyanları: satır piksel konumundan bağımsız
            Rectangle {
                anchors.top: parent.top
                width: parent.width
                height: 32
                z: 10
                enabled: false
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: "#FF0A0A0C" }
                    GradientStop { position: 0.33; color: "#B80A0A0C" }
                    GradientStop { position: 0.66; color: "#400A0A0C" }
                    GradientStop { position: 1.0; color: "#000A0A0C" }
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 40
                z: 10
                enabled: false
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: "#000A0A0C" }
                    GradientStop { position: 0.33; color: "#400A0A0C" }
                    GradientStop { position: 0.66; color: "#B80A0A0C" }
                    GradientStop { position: 1.0; color: "#FF0A0A0C" }
                }
            }

        }
    }

    // ============================================================
    // ALT KONTROL ŞERİDİ — 560x44, bottomMargin 8
    // ============================================================
    Item {
        x: 0; y: 264
        width: 560; height: 44

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            spacing: 12

            Row {
                Layout.alignment: Qt.AlignVCenter
                spacing: 8
                Ctl {
                    iconFile: "shuffle-symbolic.svg"; iconSize: 15
                    active: root.shuffled; available: root.shuffleAvailable
                    onClicked: if (root.player) root.player.shuffle = !root.player.shuffle
                }
                Ctl {
                    iconFile: "media-skip-backward-symbolic.svg"; iconSize: 16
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
                    iconFile: "media-skip-forward-symbolic.svg"; iconSize: 16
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
                    Layout.preferredWidth: 34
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
                    Layout.preferredWidth: 38
                    text: "-" + root.formatTime(Math.max(0, root.length - root.smoothPosMs / 1000))
                    color: root.text3
                    horizontalAlignment: Text.AlignLeft
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.pixelSize: 11
                }
            }

            Row {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6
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
                    width: 64
                    anchors.verticalCenter: parent.verticalCenter
                    value: root.appVolume
                    onMoved: (v) => root._setAppVolume(v)
                }
            }
        }
    }
}
