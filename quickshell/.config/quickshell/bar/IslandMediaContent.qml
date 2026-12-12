// ============================================================
// DİNAMİK ADA — 580x340 medya kartı
// Üst sahne 248 px: kapak + sözler; alt bar 52 px: kontroller.
// ============================================================
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import qs.services
import qs.components

Item {
    id: root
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
    readonly property real playRate: hasPlayer ? Math.max(0.1, player.rate || 1) : 1

    // 60 FPS zaman enterpolasyonu
    property real smoothPosMs: 0
    property real anchorPosMs: 0
    property double anchorTimeMs: 0

    readonly property var instrumentalSegment: instrumentalAt(smoothPosMs)
    readonly property bool inInstrumental: syncedMode && instrumentalSegment !== null
    readonly property real instrumentalFill: {
        if (!instrumentalSegment) return 0
        var span = Math.max(1, instrumentalSegment.endMs - instrumentalSegment.startMs)
        return Math.max(0, Math.min(1,
            (smoothPosMs - instrumentalSegment.startMs) / span))
    }
    readonly property real progress: length > 0
        ? Math.max(0, Math.min(1, smoothPosMs / 1000 / length)) : 0

    readonly property bool shuffled: hasPlayer ? !!player.shuffle : false
    readonly property bool shuffleAvailable: hasPlayer ? !!player.shuffleSupported : false
    readonly property int loopState: hasPlayer ? player.loopState : MprisLoopState.None
    readonly property bool loopAvailable: hasPlayer ? !!player.loopSupported : false
    readonly property bool looping: loopState !== MprisLoopState.None

    readonly property color text2: "#A8A8AD"
    readonly property color text3: "#6F6F75"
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
    function instrumentalAt(ms) {
        var segs = LyricsService.instrumentalSegments || []
        for (var i = 0; i < segs.length; i++) {
            var s = segs[i]
            if (ms >= s.startMs && ms < s.endMs) return s
        }
        return null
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
    component Ctl: Item {
        id: ctl
        property string iconFile: ""
        property int iconSize: 16
        property bool active: false
        property bool available: true
        property bool badge: false
        signal clicked()
        width: 30; height: 28
        scale: ctlMouse.containsMouse && ctl.available ? 1.08 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Rectangle {
            anchors.fill: parent
            radius: 8
            color: ctl.active ? "#26FFFFFF" : "transparent"
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + ctl.iconFile
            iconSize: ctl.iconSize
            iconColor: !ctl.available ? "#4A4A50"
                : ctl.active ? "#FFFFFF"
                : (ctlMouse.containsMouse ? "#FFFFFF" : "#D8D8DC")
        }
        Rectangle {
            visible: ctl.active && !ctl.badge
            width: 4; height: 4; radius: 2
            color: "#FFFFFF"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
        }
        Text {
            visible: ctl.active && ctl.badge
            text: "1"
            color: "#FFFFFF"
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
        height: 14
        readonly property bool hovered: progressMouse.containsMouse || progressMouse.pressed
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: progressBar.hovered ? 4 : 2
            radius: height / 2
            color: "#33FFFFFF"
            Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, Math.min(1, progressBar.value))
                radius: parent.radius
                color: "#EFEFEF"
            }
        }
        Rectangle {
            visible: progressBar.hovered
            width: 8; height: 8; radius: 4
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(parent.width - width,
                parent.width * Math.max(0, Math.min(1, progressBar.value)) - width / 2))
            color: "#FFFFFF"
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
            height: mini.hovered ? 3 : 2
            radius: height / 2
            color: "#2EFFFFFF"
            Behavior on height { NumberAnimation { duration: 120 } }
            Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, Math.min(1, mini.value))
                radius: parent.radius
                color: "#D8D8DC"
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
        width: 188; height: 188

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

    // Saf koyu cam zemin
    Rectangle {
        anchors.fill: parent
        radius: 24
        color: "#0A0A0C"
        border.color: "#1FFFFFFF"
        border.width: 1
    }

    // Üst tutamak
    Item {
        width: parent.width; height: 22; anchors.top: parent.top; z: 30
        Rectangle {
            width: 40; height: 3; radius: 1.5
            anchors.top: parent.top; anchors.topMargin: 5
            anchors.horizontalCenter: parent.horizontalCenter
            color: "#44FFFFFF"
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closeRequested()
        }
    }

    // ============================================================
    // ÜST SAHNE — 540x248 (20 px yan boşluk)
    // ============================================================
    Item {
        id: topStage
        x: 0; y: 16
        width: 580; height: 248

        // ---- sol blok: kapak + şarkı bilgisi ----
        Item {
            id: leftBlock
            x: root.syncedMode ? 0 : (topStage.width - width) / 2
            y: 0
            width: 290; height: 248
            Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            AlbumCover {
                x: (parent.width - width) / 2
                y: 0
                source: root.cover
            }
            Text {
                x: 0; y: 200; width: parent.width; height: 20
                text: root.hasPlayer ? (root.title !== "" ? root.title : "Bilinmeyen parça") : "Medya yok"
                color: "#FFFFFF"
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                font.pixelSize: 15
                font.weight: Font.Bold
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
            Text {
                x: 0; y: 222; width: parent.width; height: 16
                text: root.hasPlayer
                    ? (root.artist !== "" ? root.artist : "Bilinmeyen sanatçı")
                    : "Bir oynatıcı başlat"
                color: root.text2
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }

        // ---- sağ blok: kelime karaoke ----
        Item {
            id: lyricsColumn
            x: 290; y: 0
            width: 290; height: 248
            opacity: root.syncedMode ? 1 : 0
            visible: opacity > 0
            enabled: root.syncedMode
            Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            ListView {
                id: lyricsList
                anchors.fill: parent
                clip: true
                spacing: 4
                model: LyricsService.lines
                currentIndex: Math.max(0, LyricsService.lineIndexAt(root.smoothPosMs))
                highlightFollowsCurrentItem: true
                highlightMoveDuration: 320
                highlightMoveVelocity: -1
                highlightRangeMode: ListView.StrictlyEnforceRange
                preferredHighlightBegin: 78
                preferredHighlightEnd: 118
                boundsBehavior: Flickable.StopAtBounds
                interactive: true

                highlight: Item { width: lyricsList.width; height: 40 }
                Behavior on contentY {
                    NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
                }

                delegate: Item {
                    id: lineItem
                    width: lyricsList.width
                    height: Math.max(30, wordsFlow.implicitHeight + 8)
                    property var line: modelData
                    property bool active: index === lyricsList.currentIndex
                    readonly property int distance: Math.abs(index - lyricsList.currentIndex)
                    readonly property real blurAmount: distance === 0 ? 0
                        : distance === 1 ? 0.24
                        : Math.min(0.85, 0.55 + (distance - 2) * 0.12)
                    readonly property real lineOpacity: distance === 0
                        ? (root.inInstrumental ? 0.0 : 1.0)
                        : distance === 1 ? 0.45
                        : Math.max(0.0, 0.25 - (distance - 2) * 0.05)
                    scale: active ? 1.03 : 1.0
                    transformOrigin: Item.Center

                    Item {
                        id: lineContent
                        width: parent.width
                        height: Math.max(30, wordsFlow.implicitHeight + 8)
                        visible: false

                        Flow {
                            id: wordsFlow
                            x: 4
                            width: parent.width - 8
                            spacing: 4
                            Repeater {
                                model: lineItem.line.words || []
                                delegate: Item {
                                    id: wordItem
                                    property var wordData: modelData
                                    property string cleanWord: String(wordData.word || "").trim()
                                    property bool activeLine: lineItem.active
                                    property real fill: {
                                        if (!activeLine || cleanWord === "") return 0
                                        var at = root.smoothPosMs
                                        if (at <= wordData.startMs) return 0
                                        if (at >= wordData.endMs) return 1
                                        return (at - wordData.startMs)
                                            / Math.max(1, wordData.endMs - wordData.startMs)
                                    }
                                    width: cleanWord === "" ? 0 : wordText.implicitWidth
                                    height: wordText.implicitHeight
                                    visible: cleanWord !== ""

                                    Text {
                                        id: wordText
                                        text: wordItem.cleanWord
                                        color: lineItem.active ? "#4DFFFFFF" : "#FFFFFFFF"
                                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                                        font.pixelSize: 17
                                        font.weight: Font.Bold
                                        textFormat: Text.PlainText
                                        wrapMode: Text.NoWrap
                                    }
                                    Item {
                                        width: wordText.implicitWidth * wordItem.fill
                                        height: wordText.implicitHeight
                                        clip: true
                                        Text {
                                            text: wordItem.cleanWord
                                            color: root.activeFillColor
                                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                                            font.pixelSize: 17
                                            font.weight: Font.Bold
                                            textFormat: Text.PlainText
                                            wrapMode: Text.NoWrap
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: (lineItem.line.words || []).length === 0
                            x: 4
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 8
                            text: lineItem.line.text || ""
                            color: lineItem.active ? root.activeFillColor : "#FFFFFFFF"
                            font.family: root.theme ? root.theme.fontFamily : "Inter"
                            font.pixelSize: 17
                            font.weight: Font.Bold
                            wrapMode: Text.Wrap
                        }
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: lineContent
                        blurEnabled: true
                        blur: lineItem.blurAmount
                        blurMax: 32
                        opacity: lineItem.lineOpacity
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.lineClicked(lineItem.line)
                    }
                }
            }

            // Enstrümantal aralıkta aktif satır hizasında dolan ♪
            Item {
                x: 4
                y: 70
                width: noteBase.implicitWidth
                height: noteBase.implicitHeight
                visible: root.inInstrumental
                Text {
                    id: noteBase
                    text: "♪"
                    color: "#44FFFFFF"
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.pixelSize: 26
                    font.weight: Font.Bold
                }
                Item {
                    width: noteBase.implicitWidth * root.instrumentalFill
                    height: noteBase.implicitHeight
                    clip: true
                    Text {
                        text: "♪"
                        color: root.activeFillColor
                        font.family: root.theme ? root.theme.fontFamily : "Inter"
                        font.pixelSize: 26
                        font.weight: Font.Bold
                    }
                }
            }
        }
    }

    // ============================================================
    // ALT KONTROL BARI — 540x52
    // ============================================================
    Item {
        x: 0; y: 272
        width: 580; height: 52

        Rectangle {
            anchors.top: parent.top
            width: parent.width
            height: 1
            color: "#0FFFFFFF"
        }

        Row {
            x: 34
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Ctl {
                iconFile: "shuffle-symbolic.svg"; iconSize: 14
                active: root.shuffled; available: root.shuffleAvailable
                onClicked: if (root.player) root.player.shuffle = !root.player.shuffle
            }
            Ctl {
                iconFile: "media-skip-backward-symbolic.svg"; iconSize: 15
                available: root.hasPlayer
                onClicked: if (root.player) root.player.previous()
            }
            Ctl {
                iconFile: root.playing
                    ? "media-playback-pause-symbolic.svg"
                    : "media-playback-start-symbolic.svg"
                iconSize: 18
                available: root.hasPlayer
                onClicked: if (root.player) root.player.togglePlaying()
            }
            Ctl {
                iconFile: "media-skip-forward-symbolic.svg"; iconSize: 15
                available: root.hasPlayer
                onClicked: if (root.player) root.player.next()
            }
            Ctl {
                iconFile: "repeat-symbolic.svg"; iconSize: 14
                active: root.looping; available: root.loopAvailable
                badge: root.loopState === MprisLoopState.Track
                onClicked: root.cyclingLoop()
            }
        }

        Text {
            x: 196
            anchors.verticalCenter: parent.verticalCenter
            width: 38
            text: root.formatTime(root.smoothPosMs / 1000)
            color: root.text3
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 9
        }
        ProgressBar {
            x: 238
            anchors.verticalCenter: parent.verticalCenter
            width: 170
            value: root.progress
            onMoved: (v) => root.seekRatio(v)
        }
        Text {
            x: 412
            anchors.verticalCenter: parent.verticalCenter
            width: 48
            text: "-" + root.formatTime(Math.max(0, root.length - root.smoothPosMs / 1000))
            color: root.text3
            horizontalAlignment: Text.AlignRight
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 9
        }

        Row {
            x: 470
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            ColorizedIcon {
                anchors.verticalCenter: parent.verticalCenter
                source: root.icons + (root.appVolume <= 0.001
                    ? "audio-volume-muted-symbolic.svg" : "audio-volume-high-symbolic.svg")
                iconSize: 12
                iconColor: root.text2
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._toggleAppMute()
                }
            }
            MiniSlider {
                width: 62
                anchors.verticalCenter: parent.verticalCenter
                value: root.appVolume
                onMoved: (v) => root._setAppVolume(v)
            }
        }
    }
}
