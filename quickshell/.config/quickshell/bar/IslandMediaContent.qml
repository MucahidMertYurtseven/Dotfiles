// ============================================================
// DİNAMİK ADA — medya oynatıcı
// Senkron söz varsa: 540x295, sol oynatıcı + sağ kelime akışı
// Söz yoksa: 310x345 ortalanmış kompakt kart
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
    readonly property string cover: PlayerService.artUrl !== ""
        ? PlayerService.artUrl
        : icons + "default_art.jpg"

    readonly property bool syncedMode: LyricsService.found && LyricsService.synced
        && LyricsService.lines.length > 0
    readonly property real positionMs: LyricsService.positionMs
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, positionMs / 1000 / length)) : 0

    readonly property bool shuffled: hasPlayer ? !!player.shuffle : false
    readonly property bool shuffleAvailable: hasPlayer ? !!player.shuffleSupported : false
    readonly property int loopState: hasPlayer ? player.loopState : MprisLoopState.None
    readonly property bool loopAvailable: hasPlayer ? !!player.loopSupported : false
    readonly property bool looping: loopState !== MprisLoopState.None

    readonly property color amber: "#F2A33A"
    readonly property color text2: "#B8B8B8"
    readonly property color text3: "#7A7A7A"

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
    function seek(ratio) {
        if (!player || !player.canSeek || length <= 0) return
        player.position = Math.max(0, Math.min(1, ratio)) * length
    }
    function cycleLoop() {
        if (!player || !player.loopSupported) return
        var s = player.loopState
        player.loopState = s === MprisLoopState.None
            ? MprisLoopState.Playlist
            : (s === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None)
    }
    function esc(s) {
        return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;")
            .replace(/>/g, "&gt;").replace(/\"/g, "&quot;")
    }
    function white(alpha) {
        var a = Math.round(Math.max(0, Math.min(1, alpha)) * 255)
        var h = a.toString(16).padStart(2, "0")
        return "#" + h + "FFFFFF"
    }
    function smooth(t) {
        t = Math.max(0, Math.min(1, t))
        return t * t * (3 - 2 * t)
    }
    function lineMarkup(line, pos, active) {
        var words = line.words || []
        if (!active || words.length === 0) return esc(line.text || "")
        var out = ""
        for (var i = 0; i < words.length; i++) {
            var w = words[i]
            var a = 0.42
            if (pos >= w.endMs) a = 1.0
            else if (pos > w.startMs) a = 0.42 + 0.58 * smooth((pos - w.startMs) / Math.max(1, w.endMs - w.startMs))
            out += "<span style=\"color:" + white(a) + "\">" + esc(w.word) + "</span>"
        }
        return out
    }
    function lineClicked(line) {
        if (!line) return
        seek(line.startMs / 1000 / Math.max(1, length))
    }

    // ---- ortak parçalar ----------------------------------------
    component Ctl: Item {
        id: ctl
        property string iconFile: ""
        property int iconSize: 15
        property bool active: false
        property bool available: true
        property color activeColor: "#FFFFFF"
        signal clicked()
        width: 26; height: 30
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + ctl.iconFile
            iconSize: ctl.iconSize
            iconColor: !ctl.available ? "#555555"
                : ctl.active ? ctl.activeColor
                : (ctlMouse.containsMouse ? "#FFFFFF" : "#E0E0E0")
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

    component ThinSlider: Item {
        id: slider
        property real value: 0
        signal moved(real v)
        height: 10
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 3; radius: 1.5
            color: "#33FFFFFF"
            Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: parent.width * Math.max(0, Math.min(1, slider.value))
                radius: 1.5; color: "#E8FFFFFF"
            }
        }
        Rectangle {
            width: 8; height: 8; radius: 4
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(parent.width - width,
                parent.width * Math.max(0, Math.min(1, slider.value)) - width / 2))
            color: "#FFFFFF"
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: (m) => slider.moved(Math.max(0, Math.min(1, m.x / Math.max(1, width))))
            onPositionChanged: (m) => { if (pressed) slider.moved(Math.max(0, Math.min(1, m.x / Math.max(1, width)))) }
        }
    }

    component Cover: Rectangle {
        property string source: ""
        property bool rounded: true
        color: "#181818"
        radius: rounded ? 14 : 0
        clip: true
        Image {
            anchors.fill: parent
            source: parent.source
            sourceSize.width: 420
            sourceSize.height: 420
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            visible: status === Image.Ready
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + "music-note-symbolic.svg"
            iconSize: Math.round(parent.width * 0.22)
            iconColor: "#6A6A6A"
            visible: !root.hasPlayer
        }
    }

    // ---- zemin --------------------------------------------------
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: 23
        gradient: Gradient {
            GradientStop { position: 0.0; color: LyricsService.bgPrimary }
            GradientStop { position: 1.0; color: LyricsService.bgSecondary }
        }
        Behavior on color { ColorAnimation { duration: 260 } }
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: 23
        color: "#66000000"
    }

    // üst tutamak
    Item {
        width: parent.width; height: 24; anchors.top: parent.top; z: 30
        Rectangle {
            width: 40; height: 3; radius: 1.5
            anchors.top: parent.top; anchors.topMargin: 5
            anchors.horizontalCenter: parent.horizontalCenter
            color: "#55FFFFFF"
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closeRequested()
        }
    }

    // ============================================================
    // A — senkron söz
    // ============================================================
    Item {
        id: syncedView
        anchors.fill: parent
        visible: opacity > 0
        opacity: root.syncedMode ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        // sol sütun
        Cover {
            x: 16; y: 32; width: 136; height: 136
            source: root.cover
        }
        Text {
            x: 16; y: 176; width: 200; height: 20
            text: root.hasPlayer ? (root.title !== "" ? root.title : "Bilinmeyen parça") : "Medya yok"
            color: "#FFFFFF"
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 14; font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            x: 16; y: 198; width: 200; height: 14
            text: root.hasPlayer ? (root.artist !== "" ? root.artist : "Bilinmeyen sanatçı")
                : "Bir oynatıcı başlat"
            color: root.text2
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 10
            elide: Text.ElideRight
        }

        ThinSlider {
            x: 16; y: 218; width: 200; height: 6
            value: root.progress
            onMoved: (v) => root.seek(v)
        }
        Text {
            x: 16; y: 226; width: 100; height: 12
            text: root.formatTime(root.positionMs / 1000)
            color: root.text3
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 9
        }
        Text {
            x: 116; y: 226; width: 100; height: 12
            text: "-" + root.formatTime(Math.max(0, root.length - root.positionMs / 1000))
            color: root.text3
            horizontalAlignment: Text.AlignRight
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 9
        }

        Row {
            x: 12; y: 244; spacing: 1
            Ctl {
                iconFile: "shuffle-symbolic.svg"; iconSize: 13
                active: root.shuffled; available: root.shuffleAvailable
                onClicked: if (root.player) root.player.shuffle = !root.player.shuffle
            }
            Ctl {
                iconFile: "media-skip-backward-symbolic.svg"; iconSize: 14
                available: root.hasPlayer
                onClicked: if (root.player) root.player.previous()
            }
            Rectangle {
                width: 34; height: 34; radius: 17
                color: "#FFFFFF"; opacity: root.hasPlayer ? 1 : 0.4
                anchors.verticalCenter: parent.verticalCenter
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: root.icons + (root.playing
                        ? "media-playback-pause-symbolic.svg"
                        : "media-playback-start-symbolic.svg")
                    iconSize: 16; iconColor: "#000000"
                }
                MouseArea {
                    anchors.fill: parent; enabled: root.hasPlayer
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.player) root.player.togglePlaying()
                }
            }
            Ctl {
                iconFile: "media-skip-forward-symbolic.svg"; iconSize: 14
                available: root.hasPlayer
                onClicked: if (root.player) root.player.next()
            }
            Ctl {
                iconFile: "repeat-symbolic.svg"; iconSize: 14
                active: root.looping; available: root.loopAvailable
                onClicked: root.cycleLoop()
                Text {
                    visible: root.loopState === MprisLoopState.Track
                    anchors.centerIn: parent; text: "1"; color: root.amber
                    font.pixelSize: 7; font.bold: true
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                }
            }
        }

        Row {
            x: 16; y: 282; width: 200; spacing: 6
            ColorizedIcon {
                anchors.verticalCenter: parent.verticalCenter
                source: root.icons + (AudioService.muted
                    ? "audio-volume-muted-symbolic.svg" : "audio-volume-high-symbolic.svg")
                iconSize: 12; iconColor: root.text2
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: AudioService.toggleMute()
                }
            }
            ThinSlider {
                width: 176; height: 10
                anchors.verticalCenter: parent.verticalCenter
                value: AudioService.muted ? 0 : AudioService.volume
                onMoved: (v) => AudioService.setVolume(v)
            }
        }

        // sağ sütun — kelime akışı
        ListView {
            id: lyricsList
            x: 236; y: 34; width: 288; height: 232
            clip: true
            spacing: 9
            model: LyricsService.lines
            currentIndex: LyricsService.lineIndexAt(root.positionMs)
            highlightFollowsCurrentItem: true
            highlightMoveDuration: 260
            highlightMoveVelocity: -1
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: height / 2 - 22
            preferredHighlightEnd: height / 2 + 22
            boundsBehavior: Flickable.StopAtBounds
            interactive: true

            highlight: Rectangle {
                width: lyricsList.width
                height: 40
                color: "#1BFFFFFF"
                radius: 8
            }

            delegate: Item {
                width: lyricsList.width
                height: Math.max(30, lineText.implicitHeight + 8)
                property var line: modelData
                property bool active: index === lyricsList.currentIndex

                Text {
                    id: lineText
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 12
                    x: 6
                    text: root.lineMarkup(parent.line, root.positionMs, parent.active)
                    textFormat: Text.StyledText
                    color: parent.active ? "#FFFFFF" : "#8AFFFFFF"
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                    font.pixelSize: parent.active ? 12 : 11
                    font.weight: parent.active ? Font.DemiBold : Font.Normal
                    wrapMode: Text.Wrap
                    lineHeight: 1.15
                    Behavior on color { ColorAnimation { duration: 220 } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.lineClicked(parent.line)
                }
            }

            // üst/alt yumuşak sönüm
            Rectangle {
                z: 20; width: parent.width; height: 30
                anchors.top: parent.top
                gradient: Gradient {
                    GradientStop { position: 0.0; color: LyricsService.bgPrimary }
                    GradientStop { position: 1.0; color: "transparent" }
                }
                enabled: false
            }
            Rectangle {
                z: 20; width: parent.width; height: 34
                anchors.bottom: parent.bottom
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: LyricsService.bgSecondary }
                }
                enabled: false
            }
        }
    }

    // ============================================================
    // B — söz yok / kompakt kart
    // ============================================================
    Item {
        id: compactView
        anchors.fill: parent
        visible: opacity > 0
        opacity: root.syncedMode ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        Cover {
            x: 67; y: 34; width: 176; height: 176
            radius: 16
            source: root.cover
        }

        ThinSlider {
            x: 35; y: 218; width: 240; height: 6
            value: root.progress
            onMoved: (v) => root.seek(v)
        }
        Text {
            x: 35; y: 226; width: 90; height: 12
            text: root.formatTime(root.positionMs / 1000)
            color: root.text3
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 9
        }
        Text {
            x: 185; y: 226; width: 90; height: 12
            text: "-" + root.formatTime(Math.max(0, root.length - root.positionMs / 1000))
            color: root.text3; horizontalAlignment: Text.AlignRight
            font.family: root.theme ? root.theme.fontFamily : "Inter"
            font.pixelSize: 9
        }

        Rectangle {
            x: 20; y: 242; width: 270; height: 48; radius: 10
            color: "#66000000"
            border.color: "#22FFFFFF"; border.width: 1
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top; anchors.topMargin: 8
                width: parent.width - 20
                text: root.hasPlayer ? (root.title !== "" ? root.title : "Bilinmeyen parça") : "Medya yok"
                color: "#FFFFFF"
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                font.pixelSize: 13; font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top; anchors.topMargin: 27
                width: parent.width - 20
                text: root.hasPlayer ? (root.artist !== "" ? root.artist : "Bilinmeyen sanatçı")
                    : "Bir oynatıcı başlat"
                color: root.text2
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                font.pixelSize: 9
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 294; spacing: 3
            Ctl {
                iconFile: "shuffle-symbolic.svg"; iconSize: 13
                active: root.shuffled; available: root.shuffleAvailable
                onClicked: if (root.player) root.player.shuffle = !root.player.shuffle
            }
            Ctl {
                iconFile: "media-skip-backward-symbolic.svg"; iconSize: 14
                available: root.hasPlayer
                onClicked: if (root.player) root.player.previous()
            }
            Rectangle {
                width: 32; height: 32; radius: 16
                color: "#FFFFFF"; opacity: root.hasPlayer ? 1 : 0.4
                anchors.verticalCenter: parent.verticalCenter
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: root.icons + (root.playing
                        ? "media-playback-pause-symbolic.svg"
                        : "media-playback-start-symbolic.svg")
                    iconSize: 15; iconColor: "#000000"
                }
                MouseArea {
                    anchors.fill: parent; enabled: root.hasPlayer
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.player) root.player.togglePlaying()
                }
            }
            Ctl {
                iconFile: "media-skip-forward-symbolic.svg"; iconSize: 14
                available: root.hasPlayer
                onClicked: if (root.player) root.player.next()
            }
            Ctl {
                iconFile: "repeat-symbolic.svg"; iconSize: 14
                active: root.looping; available: root.loopAvailable
                onClicked: root.cycleLoop()
                Text {
                    visible: root.loopState === MprisLoopState.Track
                    anchors.centerIn: parent; text: "1"; color: root.amber
                    font.pixelSize: 7; font.bold: true
                    font.family: root.theme ? root.theme.fontFamily : "Inter"
                }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 330; spacing: 6
            ColorizedIcon {
                anchors.verticalCenter: parent.verticalCenter
                source: root.icons + (AudioService.muted
                    ? "audio-volume-muted-symbolic.svg" : "audio-volume-high-symbolic.svg")
                iconSize: 11; iconColor: root.text2
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: AudioService.toggleMute()
                }
            }
            ThinSlider {
                width: 150; height: 10
                anchors.verticalCenter: parent.verticalCenter
                value: AudioService.muted ? 0 : AudioService.volume
                onMoved: (v) => AudioService.setVolume(v)
            }
        }
    }
}
