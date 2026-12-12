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

    readonly property color text2: theme ? theme.textMuted : "#A8A8AD"
    readonly property color text3: theme ? theme.textMuted : "#6F6F75"
    readonly property color themeText: theme ? theme.text : "#E8E8EC"
    readonly property color themeBright: theme ? theme.textBright : "#FFFFFF"
    readonly property color themeMuted: theme ? theme.textMuted : "#A8A8AD"
    readonly property color accentColor: theme ? theme.accentBright : "#FFFFFF"
    property color activeFillColor: accentColor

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
                ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.15)
                : "transparent"
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + ctl.iconFile
            iconSize: ctl.iconSize
            iconColor: !ctl.available
                ? Qt.rgba(root.themeMuted.r, root.themeMuted.g, root.themeMuted.b, 0.55)
                : ctl.active ? root.accentColor
                : (ctlMouse.containsMouse ? root.themeBright : root.themeText)
        }
        Rectangle {
            visible: ctl.active && !ctl.badge
            width: 4; height: 4; radius: 2
            color: root.accentColor
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 0
        }
        Text {
            visible: ctl.active && ctl.badge
            text: "1"
            color: root.accentColor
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
            color: Qt.rgba(root.themeText.r, root.themeText.g, root.themeText.b, 0.20)
            Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, Math.min(1, progressBar.value))
                radius: parent.radius
                color: root.accentColor
            }
        }
        Rectangle {
            visible: progressBar.hovered
            width: 8; height: 8; radius: 4
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(parent.width - width,
                parent.width * Math.max(0, Math.min(1, progressBar.value)) - width / 2))
            color: root.accentColor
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
            color: Qt.rgba(root.themeText.r, root.themeText.g, root.themeText.b, 0.18)
            Behavior on height { NumberAnimation { duration: 120 } }
            Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, Math.min(1, mini.value))
                radius: parent.radius
                color: root.accentColor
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
            iconColor: root.themeMuted
            visible: coverImage.status !== Image.Ready
        }
    }

    // Saf koyu cam zemin
    Rectangle {
        anchors.fill: parent
        radius: 24
        color: "#0A0A0C"
        border.color: root.theme ? root.theme.border : "#1FFFFFFF"
        border.width: 1
    }

    // Üst tutamak
    Item {
        width: parent.width; height: 22; anchors.top: parent.top; z: 30
        Rectangle {
            width: 40; height: 3; radius: 1.5
            anchors.top: parent.top; anchors.topMargin: 5
            anchors.horizontalCenter: parent.horizontalCenter
            color: Qt.rgba(root.themeBright.r, root.themeBright.g, root.themeBright.b, 0.27)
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
            Text {
                x: 0; y: 182; width: parent.width; height: 20
                text: root.hasPlayer ? (root.title !== "" ? root.title : "Bilinmeyen parça") : "Medya yok"
                color: root.themeBright
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                font.pixelSize: 15
                font.weight: Font.Bold
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
            Text {
                x: 0; y: 205; width: parent.width; height: 16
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
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: Math.round(lyricsContainer.height * 0.38)
                preferredHighlightEnd: Math.round(lyricsContainer.height * 0.38) + 40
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
                                plainText.visible ? plainText.implicitHeight : 0,
                                instrumentRow.visible ? instrumentRow.height : 0)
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
                                            color: lineItem.isCurrentLine
                                                ? Qt.rgba(root.themeBright.r, root.themeBright.g, root.themeBright.b, 0.30)
                                                : Qt.rgba(root.themeBright.r, root.themeBright.g, root.themeBright.b, 0.26)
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
                                visible: !lineItem.line.isInstrumental
                                    && (lineItem.line.words || []).length === 0
                                x: 0
                                width: rowContent.width
                                topPadding: 6
                                bottomPadding: 6
                                leftPadding: 4
                                rightPadding: 16
                                text: lineItem.line.text || ""
                                color: lineItem.isCurrentLine ? root.activeFillColor
                                    : Qt.rgba(root.themeBright.r, root.themeBright.g, root.themeBright.b, 0.26)
                                font.family: root.theme ? root.theme.fontFamily : "Inter"
                                font.pixelSize: 17
                                font.weight: Font.Bold
                                wrapMode: Text.Wrap
                            }

                            Item {
                                id: instrumentRow
                                visible: lineItem.line.isInstrumental === true
                                width: rowContent.width
                                height: instrumentBase.implicitHeight + 28

                                Text {
                                    id: instrumentBase
                                    x: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "♪"
                                    color: lineItem.isCurrentLine
                                        ? Qt.rgba(root.themeBright.r, root.themeBright.g, root.themeBright.b, 0.30)
                                        : Qt.rgba(root.themeBright.r, root.themeBright.g, root.themeBright.b, 0.26)
                                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                                    font.pixelSize: 26
                                    font.weight: Font.Bold
                                }
                                Item {
                                    x: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: instrumentBase.implicitWidth * (lineItem.isCurrentLine
                                        ? Math.max(0, Math.min(1,
                                            (root.smoothPosMs - lineItem.line.startMs)
                                            / Math.max(1, lineItem.line.endMs - lineItem.line.startMs)))
                                        : 0)
                                    height: instrumentBase.implicitHeight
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

                            Text {
                                id: translationText
                                visible: !lineItem.line.isInstrumental
                                    && String(lineItem.line.translation || "").trim().length > 0
                                x: 0
                                y: rowContent.mainHeight + 2
                                width: rowContent.width
                                text: lineItem.line.translation || ""
                                color: root.themeBright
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
