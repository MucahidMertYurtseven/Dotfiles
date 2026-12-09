// ============================================================
// DİNAMİK ADA — medya oynatıcı (siyah tema, 520×300)
// Kapak · başlık · dalga formu · süreler · kontroller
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
    readonly property string identity: hasPlayer
        ? (player.identity || player.desktopEntry || "MPRIS")
        : "MPRIS"
    readonly property bool browserPlayer: /youtube|zen|firefox|chromium|chrome|brave|edge|opera/i
        .test(identity + " " + (hasPlayer ? (player.desktopEntry || "") + " " + (player.dbusName || "") : ""))
    readonly property string cover: PlayerService.artUrl !== ""
        ? PlayerService.artUrl
        : icons + "default_art.jpg"

    property real _pos: 0
    property bool dragging: false
    property var _wave: []

    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, _pos / length)) : 0

    readonly property bool shuffled: hasPlayer ? !!player.shuffle : false
    readonly property bool shuffleAvailable: hasPlayer ? !!player.shuffleSupported : false
    readonly property int loopState: hasPlayer ? player.loopState : MprisLoopState.None
    readonly property bool loopAvailable: hasPlayer ? !!player.loopSupported : false
    readonly property bool looping: loopState !== MprisLoopState.None

    readonly property color amber: "#F2A33A"
    readonly property color text2: "#A0A0A0"
    readonly property color text3: "#6E6E6E"

    readonly property int bars: 64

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
        if (!root.player || !root.player.canSeek || root.length <= 0) return
        root.player.position = Math.max(0, Math.min(1, ratio)) * root.length
        root._pos = root.player.position
    }

    function waveHeight(i) {
        return 5 + Math.abs(Math.sin(i * 0.83 + 0.4)) * 17
            + Math.abs(Math.cos(i * 0.31)) * 8
    }

    function cycleLoop() {
        if (!root.player || !root.player.loopSupported) return
        var s = root.player.loopState
        root.player.loopState = s === MprisLoopState.None
            ? MprisLoopState.Playlist
            : (s === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None)
    }

    Timer {
        interval: 400
        running: root.expanded && root.hasPlayer
        repeat: true
        onTriggered: {
            if (root.player && !root.dragging) {
                var p = root.player.position
                if (p >= 0) root._pos = p
            }
        }
    }

    onPlayerChanged: root._pos = player ? player.position : 0
    onExpandedChanged: if (expanded) root._pos = player ? player.position : 0

    // kart zemini (ada gövdesinin içinde ince bir gradyan)
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: 23
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#101010" }
            GradientStop { position: 1.0; color: "#070707" }
        }
    }

    // üst tutamak
    Item {
        width: parent.width
        height: 26
        anchors.top: parent.top
        z: 20
        Rectangle {
            width: 44; height: 4; radius: 2
            anchors.top: parent.top
            anchors.topMargin: 8
            anchors.horizontalCenter: parent.horizontalCenter
            color: "#3A3A3A"
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closeRequested()
        }
    }

    // kapak
    Rectangle {
        x: 20; y: 48; width: 160; height: 160
        radius: 12
        color: "#111111"
        border.color: "#262626"
        border.width: 1
        clip: true

        Image {
            anchors.fill: parent
            source: root.cover
            sourceSize.width: 400
            sourceSize.height: 400
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            visible: status === Image.Ready
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + "music-note-symbolic.svg"
            iconSize: 42
            iconColor: "#5E5E5E"
            visible: !root.hasPlayer
        }
    }

    // başlık
    Text {
        x: 200; y: 38; width: 300; height: 52
        text: root.hasPlayer ? (root.title !== "" ? root.title : "Bilinmeyen parça") : "Medya yok"
        color: "#FFFFFF"
        font.family: root.theme ? root.theme.fontFamily : "Inter"
        font.pixelSize: 20
        font.weight: Font.DemiBold
        lineHeight: 1.15
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        verticalAlignment: Text.AlignTop
    }

    // kaynak satırı
    Item {
        x: 200; y: 96; width: 16; height: 16
        Image {
            anchors.centerIn: parent
            width: 16; height: 16
            source: root.icons + "youtube-symbolic.svg"
            sourceSize.width: 32
            sourceSize.height: 32
            visible: root.browserPlayer
        }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + "music-note-symbolic.svg"
            iconSize: 13
            iconColor: "#8E8E8E"
            visible: !root.browserPlayer
        }
    }
    Text {
        x: 222; y: 94; width: 278; height: 18
        text: root.hasPlayer
            ? (root.artist !== "" ? root.artist : "Bilinmeyen sanatçı")
                + "  •  " + root.identity
            : "Bir oynatıcı başlat"
        color: root.text2
        font.family: root.theme ? root.theme.fontFamily : "Inter"
        font.pixelSize: 11
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }

    // dalga formu
    Item {
        x: 200; y: 126; width: 300; height: 32
        clip: true

        Repeater {
            model: root.bars
            Rectangle {
                x: index * (300 / root.bars)
                width: 2.4
                height: root.waveHeight(index)
                anchors.verticalCenter: parent.verticalCenter
                radius: 1.2
                color: index < root.progress * root.bars ? root.amber : "#3A3A3A"
                Behavior on color { ColorAnimation { duration: 100 } }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => {
                root.dragging = true
                root.seek(mouse.x / Math.max(1, width))
            }
            onPositionChanged: (mouse) => {
                if (pressed) root.seek(mouse.x / Math.max(1, width))
            }
            onReleased: root.dragging = false
        }
    }

    // süreler
    Text {
        x: 200; y: 164; width: 60; height: 16
        text: root.formatTime(root._pos)
        color: root.text2
        font.family: root.theme ? root.theme.fontFamily : "Inter"
        font.pixelSize: 10
        verticalAlignment: Text.AlignVCenter
    }
    Text {
        x: 440; y: 164; width: 60; height: 16
        text: "-" + root.formatTime(Math.max(0, root.length - root._pos))
        color: root.text2
        font.family: root.theme ? root.theme.fontFamily : "Inter"
        font.pixelSize: 10
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
    }

    // kontrol ikonları
    component IconControl: Item {
        id: control
        property string iconFile: ""
        property int iconSize: 18
        property bool active: false
        property color activeColor: root.amber
        signal clicked()
        signal wheeled(int delta)
        width: 32; height: 46

        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + control.iconFile
            iconSize: control.iconSize
            iconColor: control.active
                ? control.activeColor
                : (control.enabled ? (controlMouse.containsMouse ? "#FFFFFF" : "#D8D8D8") : "#5A5A5A")
        }
        MouseArea {
            id: controlMouse
            anchors.fill: parent
            enabled: control.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: control.clicked()
            onWheel: (event) => {
                control.wheeled(event.angleDelta.y)
                event.accepted = true
            }
        }
    }

    Row {
        y: 230
        anchors.right: parent.right
        anchors.rightMargin: 20
        spacing: 10

        IconControl {
            iconFile: "shuffle-symbolic.svg"
            active: root.shuffled
            enabled: root.shuffleAvailable
            onClicked: if (root.player) root.player.shuffle = !root.player.shuffle
        }

        IconControl {
            iconFile: "media-skip-backward-symbolic.svg"
            enabled: root.hasPlayer
            onClicked: if (root.player) root.player.previous()
        }

        Rectangle {
            id: playButton
            width: 46; height: 46; radius: 23
            color: "#FFFFFF"
            opacity: root.hasPlayer ? 1 : 0.4
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: root.amber
                shadowBlur: 0.85
                shadowOpacity: 0.75
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 0
            }

            ColorizedIcon {
                anchors.centerIn: parent
                source: root.icons + (root.playing
                    ? "media-playback-pause-symbolic.svg"
                    : "media-playback-start-symbolic.svg")
                iconSize: 20
                iconColor: "#000000"
            }
            MouseArea {
                anchors.fill: parent
                enabled: root.hasPlayer
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.player) root.player.togglePlaying()
            }
        }

        IconControl {
            iconFile: "media-skip-forward-symbolic.svg"
            enabled: root.hasPlayer
            onClicked: if (root.player) root.player.next()
        }

        IconControl {
            iconFile: "repeat-symbolic.svg"
            active: root.looping
            enabled: root.loopAvailable
            onClicked: root.cycleLoop()
            Text {
                visible: root.loopState === MprisLoopState.Track
                anchors.centerIn: parent
                text: "1"
                color: root.amber
                font.family: root.theme ? root.theme.fontFamily : "Inter"
                font.pixelSize: 8
                font.bold: true
            }
        }

        IconControl {
            iconFile: AudioService.muted
                ? "audio-volume-muted-symbolic.svg"
                : "audio-volume-high-symbolic.svg"
            iconSize: 20
            active: AudioService.muted
            activeColor: "#E08A8A"
            onClicked: AudioService.toggleMute()
            onWheeled: (delta) => {
                AudioService.setVolume(Math.max(0, Math.min(1,
                    AudioService.volume + (delta > 0 ? 0.05 : -0.05))))
            }
        }
    }
}
