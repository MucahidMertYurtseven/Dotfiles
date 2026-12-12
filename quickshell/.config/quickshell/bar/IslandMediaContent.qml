// ============================================================
// DİNAMİK ADA — sabit 560x270 medya kartı
// Sözlü: 265 + 265 iki sütun. Sözsüz: sol sütun ortaya kayar.
// ============================================================
import QtQuick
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
    readonly property real positionMs: LyricsService.positionMs
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, positionMs / 1000 / length)) : 0

    readonly property bool shuffled: hasPlayer ? !!player.shuffle : false
    readonly property bool shuffleAvailable: hasPlayer ? !!player.shuffleSupported : false
    readonly property int loopState: hasPlayer ? player.loopState : MprisLoopState.None
    readonly property bool loopAvailable: hasPlayer ? !!player.loopSupported : false
    readonly property bool looping: loopState !== MprisLoopState.None

    readonly property color text2: "#A8A8AD"
    readonly property color text3: "#6F6F75"
    property color activeFillColor: "#FFFFFF"

    function pad(n) { return n < 10 ? "0" + n : "" + n }
    function formatTime(s) {
        if (s <= 0 || !isFinite(s)) return "0:00"
        var t = Math.floor(s)
        var h = Math.floor(t / 3600)
        var m = Math.floor((t % 3600) / 60)
        var sec = t % 60
        if (h > 0) return h + ":" + pad(m) + ":" + pad(sec)
        return m + ":" + pad(sec)
    }
    function seekRatio(ratio) {
        if (!player || !player.canSeek || length <= 0) return
        player.position = Math.max(0, Math.min(1, ratio)) * length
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

    component Ctl: Item {
        id: ctl
        property string iconFile: ""
        property int iconSize: 16
        property bool active: false
        property bool available: true
        signal clicked()
        width: 30; height: 28
        scale: ctlMouse.containsMouse && ctl.available ? 1.08 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + ctl.iconFile
            iconSize: ctl.iconSize
            iconColor: !ctl.available ? "#4A4A50"
                : ctl.active ? "#FFFFFF"
                : (ctlMouse.containsMouse ? "#FFFFFF" : "#D8D8DC")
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
            id: progressTrack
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
        height: 8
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

    component Cover: Rectangle {
        property string source: ""
        color: "#151519"
        radius: 14
        clip: true
        Image {
            id: coverImage
            anchors.fill: parent
            source: parent.source
            sourceSize.width: 320
            sourceSize.height: 320
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            visible: status === Image.Ready
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + "music-note-symbolic.svg"
            iconSize: 28
            iconColor: "#55555C"
            visible: !root.hasPlayer || coverImage.status !== Image.Ready
        }
    }

    // Saf koyu cam zemin — albüm rengi yok.
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: 23
        color: "#0A0A0C"
        border.color: "#1FFFFFFF"
        border.width: 1
    }

    // Üst tutamak
    Item {
        width: parent.width; height: 24; anchors.top: parent.top; z: 30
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
    // SOL SÜTUN — sözsüzken 280 ms ile kartın ortasına kayar
    // ============================================================
    Item {
        id: leftColumn
        y: 26
        width: 265
        height: 240
        x: root.syncedMode ? 15 : (root.width - width) / 2
        Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

        Cover {
            x: (parent.width - width) / 2
            y: 0
            width: 124; height: 124
            source: root.cover
        }

        Text {
            x: 10; y: 130; width: 245; height: 20
            text: root.hasPlayer ? (root.title !== "" ? root.title : "Bilinmeyen parça") : "Medya yok"
            color: "#FFFFFF"
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 15
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }
        Text {
            x: 10; y: 151; width: 245; height: 14
            text: root.hasPlayer
                ? (root.artist !== "" ? root.artist : "Bilinmeyen sanatçı")
                : "Bir oynatıcı başlat"
            color: root.text2
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 10
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        ProgressBar {
            x: 17; y: 171
            width: 231
            value: root.progress
            onMoved: (v) => root.seekRatio(v)
        }
        Text {
            x: 17; y: 184; width: 110; height: 12
            text: root.formatTime(root.positionMs / 1000)
            color: root.text3
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 9
        }
        Text {
            x: 138; y: 184; width: 110; height: 12
            text: "-" + root.formatTime(Math.max(0, root.length - root.positionMs / 1000))
            color: root.text3
            horizontalAlignment: Text.AlignRight
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 9
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 198
            spacing: 6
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
                onClicked: root.cyclingLoop()
                Text {
                    visible: root.loopState === MprisLoopState.Track
                    anchors.centerIn: parent
                    text: "1"
                    color: "#FFFFFF"
                    font.pixelSize: 7
                    font.bold: true
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 228
            spacing: 7
            ColorizedIcon {
                anchors.verticalCenter: parent.verticalCenter
                source: root.icons + (AudioService.muted
                    ? "audio-volume-muted-symbolic.svg" : "audio-volume-high-symbolic.svg")
                iconSize: 11
                iconColor: root.text2
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: AudioService.toggleMute()
                }
            }
            MiniSlider {
                width: 150; height: 8
                anchors.verticalCenter: parent.verticalCenter
                value: AudioService.muted ? 0 : AudioService.volume
                onMoved: (v) => AudioService.setVolume(v)
            }
        }
    }

    // ============================================================
    // SAĞ SÜTUN — kelime bazlı karaoke akışı, kutusuz/şeritsiz
    // ============================================================
    Item {
        id: lyricsColumn
        x: 280
        y: 26
        width: 265
        height: 238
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
            currentIndex: Math.max(0, LyricsService.lineIndexAt(root.positionMs))
            highlightFollowsCurrentItem: true
            highlightMoveDuration: 300
            highlightMoveVelocity: -1
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: 36
            preferredHighlightEnd: 74
            boundsBehavior: Flickable.StopAtBounds
            interactive: true

            // Yalnızca konum için görünmez highlight.
            highlight: Item { width: lyricsList.width; height: 38 }

            Behavior on contentY {
                NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
            }

            delegate: Item {
                id: lineItem
                width: lyricsList.width
                height: Math.max(30, wordsFlow.implicitHeight + 8)
                property var line: modelData
                property bool active: index === lyricsList.currentIndex
                readonly property real viewY: y - lyricsList.contentY
                readonly property real edgeFade: {
                    if (viewY < 34)
                        return Math.max(0, Math.min(1, viewY / 34))
                    if (viewY + height > lyricsList.height - 48)
                        return Math.max(0, Math.min(1,
                            (lyricsList.height - 48 - viewY) / Math.max(1, height)))
                    return 1
                }
                opacity: (active ? 1.0 : 0.28) * edgeFade
                scale: active ? 1.02 : 1.0
                transformOrigin: Item.Center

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
                                var at = root.positionMs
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
                                font.pixelSize: 18
                                font.weight: Font.Bold
                                textFormat: Text.PlainText
                                wrapMode: Text.NoWrap
                            }

                            // Okunan kısmı soldan sağa dolduran üst katman.
                            Item {
                                width: wordText.implicitWidth * wordItem.fill
                                height: wordText.implicitHeight
                                clip: true
                                Text {
                                    text: wordItem.cleanWord
                                    color: root.activeFillColor
                                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                                    font.pixelSize: 18
                                    font.weight: Font.Bold
                                    textFormat: Text.PlainText
                                    wrapMode: Text.NoWrap
                                }
                            }
                        }
                    }
                }

                // Kelime dizisi boşsa (beklenmez) düz metin yedeği.
                Text {
                    visible: (lineItem.line.words || []).length === 0
                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 8
                    text: lineItem.line.text || ""
                    color: lineItem.active ? root.activeFillColor : "#FFFFFFFF"
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.pixelSize: 18
                    font.weight: Font.Bold
                    wrapMode: Text.Wrap
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.lineClicked(lineItem.line)
                }
            }
        }
    }
}
