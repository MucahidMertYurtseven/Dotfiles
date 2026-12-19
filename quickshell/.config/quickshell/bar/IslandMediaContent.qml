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
        property int iconSize: 15
        property bool active: false
        property bool available: true
        property bool badge: false
        signal clicked()
        width: 28; height: 28
        scale: ctlMouse.pressed && ctl.available ? 0.9
            : (ctlMouse.containsMouse && ctl.available ? 1.06 : 1)
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: ctl.active
                ? Qt.rgba(root.controlAccent.r, root.controlAccent.g, root.controlAccent.b, 0.14)
                : (ctlMouse.containsMouse && ctl.available ? "#1F1F24" : "transparent")
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + ctl.iconFile
            iconSize: ctl.iconSize
            iconColor: !ctl.available ? "#3A3A40"
                : ctl.active ? root.controlAccent
                : (ctlMouse.containsMouse ? "#F0F0F4" : "#9A9AA2")
            Behavior on iconColor { ColorAnimation { duration: 120 } }
        }
        Rectangle {
            visible: ctl.active && !ctl.badge
            width: 3; height: 3; radius: 1.5
            color: root.controlAccent
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
        }
        Rectangle {
            visible: ctl.active && ctl.badge
            width: 11; height: 11; radius: 5.5
            color: root.controlAccent
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -1
            Text {
                anchors.centerIn: parent
                text: "1"
                color: "#0A0A0C"
                font.pixelSize: 7
                font.bold: true
                font.family: root.theme ? root.theme.fontFamily : "Inter"
            }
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

    component PlayButton: Item {
        id: playBtn
        property string iconFile: ""
        property bool available: true
        signal clicked()
        width: 34; height: 34
        scale: playMouse.pressed && playBtn.available ? 0.92
            : (playMouse.containsMouse && playBtn.available ? 1.06 : 1)
        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: !playBtn.available ? "#242429"
                : (playMouse.containsMouse ? "#FFFFFF" : root.controlAccent)
            Behavior on color { ColorAnimation { duration: 130 } }
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + playBtn.iconFile
            iconSize: 18
            iconColor: playBtn.available ? "#0A0A0C" : "#55555C"
        }
        MouseArea {
            id: playMouse
            anchors.fill: parent
            enabled: playBtn.available
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: playBtn.clicked()
        }
    }

    component ProgressBar: Item {
        id: progressBar
        property real value: 0
        signal moved(real v)
        height: 16
        readonly property bool hovered: progressMouse.containsMouse || progressMouse.pressed
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: progressBar.hovered ? 5 : 3
            radius: height / 2
            color: "#26FFFFFF"
            Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, Math.min(1, progressBar.value))
                radius: parent.radius
                color: root.controlAccent
            }
        }
        Rectangle {
            visible: progressBar.hovered
            width: 9; height: 9; radius: 4.5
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
        height: 16
        readonly property bool hovered: miniMouse.containsMouse || miniMouse.pressed
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: mini.hovered ? 5 : 3
            radius: height / 2
            color: "#26FFFFFF"
            Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, Math.min(1, mini.value))
                radius: parent.radius
                color: root.controlAccent
            }
        }
        Rectangle {
            visible: mini.hovered
            width: 8; height: 8; radius: 4
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(parent.width - width,
                parent.width * Math.max(0, Math.min(1, mini.value)) - width / 2))
            color: "#FFFFFF"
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
                // Kullanıcı elle gezinirken otomatik takip ve zorunlu ortalamayı kapat.
                property bool browsing: false
                readonly property int centerInset: Math.max(0, Math.round((height - 40) / 2))
                highlightFollowsCurrentItem: !browsing
                highlightMoveDuration: 320
                highlightMoveVelocity: -1
                // Aktif söz her zaman dikey merkezde kalır; ilk satır da
                // ortada başlar, son satır ortada bitirir.
                highlightRangeMode: browsing
                    ? ListView.NoHighlightRange
                    : ListView.StrictlyEnforceRange
                preferredHighlightBegin: centerInset
                preferredHighlightEnd: centerInset + 40
                header: Item {
                    width: lyricsList.width
                    height: lyricsList.centerInset
                }
                footer: Item {
                    width: lyricsList.width
                    height: lyricsList.centerInset
                }
                boundsBehavior: Flickable.StopAtBounds
                interactive: true

                highlight: Item { width: lyricsList.width; height: 40 }
                Behavior on contentY {
                    enabled: !lyricsList.browsing
                    NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
                }

                readonly property bool currentBelow: {
                    if (!currentItem)
                        return false
                    var target = currentItem.y + currentItem.height / 2 - height / 2
                    return target > contentY + 1
                }

                function _recenter() {
                    if (browsing || count <= 0)
                        return
                    positionViewAtIndex(Math.max(0, Math.min(count - 1, currentIndex)), ListView.Center)
                }

                function _returnToCurrent() {
                    if (count <= 0)
                        return
                    var idx = Math.max(0, Math.min(count - 1, currentIndex))
                    browsing = false
                    positionViewAtIndex(idx, ListView.Center)
                }

                onMovementStarted: browsing = true
                onFlickStarted: browsing = true
                onCountChanged: {
                    if (!browsing)
                        Qt.callLater(function() { lyricsList._recenter() })
                }
                Component.onCompleted: {
                    if (!browsing)
                        Qt.callLater(function() { lyricsList._recenter() })
                }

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
                        if (!lyricsList.browsing)
                            Qt.callLater(function() { lyricsList._recenter() })
                    }
                }

                delegate: Item {
                    id: lineItem
                    width: lyricsList.width - lyricsList.leftMargin - lyricsList.rightMargin
                    height: rowContent.implicitHeight + 2
                    property var line: modelData
                    readonly property bool isCurrentLine: index === lyricsList.currentIndex
                    // Tüm söylenmeyen/geçmiş satırlar aynı sabit renkte ve netsiz
                    // görünür; mesafeye göre renk/opaklık/blur değişmez.
                    opacity: 1.0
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
                                color: lineItem.isCurrentLine ? root.activeFillColor : "#4DFFFFFF"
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

            // Elle gezinirken mevcut söze dönüş oku
            Rectangle {
                id: jumpToCurrent
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                width: 36; height: 36; radius: 18
                z: 20
                visible: opacity > 0
                enabled: lyricsList.browsing && lyricsList.count > 0
                opacity: enabled ? 1 : 0
                scale: enabled ? (jumpMouse.containsMouse ? 1.08 : 1.0) : 0.85
                color: jumpMouse.containsMouse ? "#2A2A30" : "#1F1F24"
                border.color: jumpMouse.containsMouse ? "#3A3A42" : "#26262B"
                border.width: 1
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 120 } }

                ColorizedIcon {
                    anchors.centerIn: parent
                    source: root.icons + "chevron-left-symbolic.svg"
                    iconSize: 17
                    iconColor: "#E4E4E8"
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

            // Sabit viewport gradyanları: söz alanının üst/alt kenarında kalır,
            // kaydırma sırasında da yerinde durur.
            Rectangle {
                anchors.top: parent.top
                width: parent.width
                height: 40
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

        // Modern yüzen kontrol hapı
        Rectangle {
            x: 16; y: 0
            width: parent.width - 32; height: parent.height
            radius: 16
            color: "#141418"
            border.color: "#1F1F24"
            border.width: 1
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 28
            anchors.rightMargin: 28
            spacing: 10

            Row {
                Layout.alignment: Qt.AlignVCenter
                spacing: 5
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
                Item {
                    width: 34; height: 34
                    anchors.verticalCenter: parent.verticalCenter
                    PlayButton {
                        anchors.fill: parent
                        iconFile: root.playing
                            ? "media-playback-pause-symbolic.svg"
                            : "media-playback-start-symbolic.svg"
                        available: root.hasPlayer
                        onClicked: if (root.player) root.player.togglePlaying()
                    }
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
                    Layout.preferredWidth: 32
                    text: root.formatTime(root.smoothPosMs / 1000)
                    color: root.text2
                    horizontalAlignment: Text.AlignRight
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                ProgressBar {
                    Layout.fillWidth: true
                    value: root.progress
                    onMoved: (v) => root.seekRatio(v)
                }
                Text {
                    Layout.preferredWidth: 36
                    text: "-" + root.formatTime(Math.max(0, root.length - root.smoothPosMs / 1000))
                    color: root.text3
                    horizontalAlignment: Text.AlignLeft
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                width: 88; height: 28; radius: 14
                color: "#1F1F24"
                border.color: "#26262B"
                border.width: 1
                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    ColorizedIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        source: root.icons + (root.appVolume <= 0.001
                            ? "audio-volume-muted-symbolic.svg" : "audio-volume-high-symbolic.svg")
                        iconSize: 15
                        iconColor: muteMouse.containsMouse ? "#F0F0F4" : "#B8B8C0"
                        MouseArea {
                            id: muteMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._toggleAppMute()
                        }
                    }
                    MiniSlider {
                        width: 48
                        anchors.verticalCenter: parent.verticalCenter
                        value: root.appVolume
                        onMoved: (v) => root._setAppVolume(v)
                    }
                }
            }
        }
    }
}
