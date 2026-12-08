// ============================================================
// MEDYA POPUP'I — yatay oynatıcı (referans tasarım)
// Albüm kapağı · dalga formu · kontroller · oynatıcı seçimi
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false

    readonly property string _icons: Quickshell.shellDir + "/bar/icons/"

    readonly property var player: PlayerService.player
    readonly property bool hasPlayer: player !== null
    readonly property string title: hasPlayer ? (player.trackTitle || "") : ""
    readonly property string artist: hasPlayer ? (player.trackArtist || "") : ""
    readonly property bool playing: hasPlayer ? player.isPlaying : false
    readonly property real length: hasPlayer ? Math.max(0, player.length || 0) : 0
    readonly property string cover: PlayerService.artUrl !== ""
        ? PlayerService.artUrl
        : _icons + "default_art.jpg"

    property real _pos: 0
    property bool _dragging: false

    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, _pos / length)) : 0

    property var _wave: []
    property int _waveTick: 0
    readonly property int _waveBars: 52

    function _updateWave() {
        var n = _waveBars
        var peak = Math.max(AudioLevelService.peakLeft || 0, AudioLevelService.peakRight || 0)
        var vol = Math.pow(peak, 1.3)
        var arr = []
        var t = _waveTick++
        for (var i = 0; i < n; i++) {
            if (vol < 0.02) {
                arr.push(2 + 2 * Math.abs(Math.sin(i * 0.7 + t * 0.05)))
                continue
            }
            var a = Math.abs(Math.sin(i * 1.7 + t * 0.8))
            var b = Math.abs(Math.cos(i * 0.9 - t * 0.45))
            var c = Math.abs(Math.sin(i * 0.35 + t * 0.2))
            var noise = a * 0.5 + b * 0.3 + c * 0.2
            arr.push(Math.max(2, Math.min(26, 2 + vol * noise * 36)))
        }
        _wave = arr
    }

    Timer {
        interval: 90
        running: root.visible && root.playing
        repeat: true
        onTriggered: root._updateWave()
    }

    Component.onCompleted: _updateWave()

    Timer {
        interval: 500
        running: root.visible
        repeat: true
        onTriggered: {
            if (root.player && !root._dragging) {
                var p = root.player.position
                if (p >= 0) root._pos = p
            }
        }
    }

    onPlayerChanged: _pos = player ? player.position : 0

    function formatTime(s) {
        if (s <= 0 || !isFinite(s)) return "0:00"
        var t = Math.floor(s)
        var h = Math.floor(t / 3600)
        var m = Math.floor((t % 3600) / 60)
        var sec = t % 60
        if (h > 0) return h + ":" + (m < 10 ? "0" : "") + m + ":" + (sec < 10 ? "0" : "") + sec
        return m + ":" + (sec < 10 ? "0" : "") + sec
    }

    function seek(ratio) {
        if (!root.player || !root.player.canSeek || root.length <= 0) return
        root.player.position = Math.max(0, Math.min(1, ratio)) * root.length
        root._pos = root.player.position
    }

    function playerLabel(p) {
        if (!p) return ""
        return p.identity || p.desktopEntry || p.dbusName || "Oynatıcı"
    }

    anchors.fill: parent

    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgPopupBlur : "#b2102935"
        radius: theme ? theme.popupRadius : 12
        border.color: theme ? theme.border : "#66376075"
        border.width: 1
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: theme?.popupPad ?? 14
        spacing: 14

        // Sol: albüm kapağı
        Rectangle {
            Layout.preferredWidth: 160
            Layout.preferredHeight: 160
            Layout.alignment: Qt.AlignTop
            radius: 10
            color: theme ? theme.empty : "#336279"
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
                source: root._icons + "music-note-symbolic.svg"
                iconSize: 52
                iconColor: theme ? theme.textMuted : "#7fa8bc"
                visible: !root.hasPlayer
            }

            Rectangle {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: 8
                width: 28; height: 17
                radius: 4
                color: "#99000000"
                Text {
                    anchors.centerIn: parent
                    text: "HQ"
                    color: "#ffffff"
                    font.pixelSize: 8
                    font.bold: true
                    font.family: theme ? theme.fontFamily : "monospace"
                }
            }
        }

        // Orta: parça bilgisi + dalga + kontroller
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                text: root.title !== "" ? root.title : (root.hasPlayer ? "Bilinmeyen parça" : "Medya yok")
                color: theme ? theme.textBright : "#f7f7f7"
                font.pixelSize: 21
                font.bold: true
                font.family: theme ? theme.fontFamily : "monospace"
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    Layout.fillWidth: true
                    text: root.artist !== "" ? root.artist : (root.hasPlayer ? "\u2014" : "Bir oynatıcı başlat")
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 11
                    font.family: theme ? theme.fontFamily : "monospace"
                    elide: Text.ElideRight
                }

                Rectangle {
                    visible: root.hasPlayer
                    implicitWidth: badgeText.implicitWidth + 12
                    implicitHeight: 17
                    radius: 9
                    color: "transparent"
                    border.color: theme ? theme.border : "#66376075"
                    border.width: 1
                    Text {
                        id: badgeText
                        anchors.centerIn: parent
                        text: root.player ? (root.player.identity || "MPRIS") : ""
                        color: theme ? theme.textMuted : "#7fa8bc"
                        font.pixelSize: 8
                        font.family: theme ? theme.fontFamily : "monospace"
                        elide: Text.ElideRight
                    }
                }
            }

            Item { Layout.fillHeight: true }

            // Dalga formu + süreler
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.formatTime(root._pos)
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34

                    Row {
                        anchors.fill: parent
                        spacing: 1
                        Repeater {
                            model: root._waveBars
                            Rectangle {
                                width: (parent.width - (root._waveBars - 1)) / root._waveBars
                                height: root._wave.length > index ? root._wave[index] : 2
                                anchors.verticalCenter: parent.verticalCenter
                                radius: width / 2
                                color: index / root._waveBars <= root.progress
                                    ? (root.theme ? root.theme.active : "#a6cadd")
                                    : (root.theme ? root.theme.textMuted : "#7fa8bc")
                                opacity: index / root._waveBars <= root.progress ? 1 : 0.3
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onPressed: (mouse) => {
                            root._dragging = true
                            root.seek(mouse.x / Math.max(1, width))
                        }
                        onPositionChanged: (mouse) => {
                            if (pressed) root.seek(mouse.x / Math.max(1, width))
                        }
                        onReleased: root._dragging = false
                    }
                }

                Text {
                    text: root.formatTime(root.length)
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                }
            }

            Row {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                spacing: 11

                Rectangle {
                    width: 30; height: 30; radius: 15
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.player && root.player.shuffle
                        ? (root.theme ? root.theme.active : "#a6cadd")
                        : (root.theme ? root.theme.empty : "#336279")
                    opacity: root.player && root.player.shuffleSupported ? 1 : 0.4
                    Text {
                        anchors.centerIn: parent
                        text: "⇄"
                        color: root.player && root.player.shuffle
                            ? (root.theme ? root.theme.activeText : "#272727")
                            : (root.theme ? root.theme.text : "#c2c5c6")
                        font.pixelSize: 15
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.player && root.player.shuffleSupported
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.player.shuffle = !root.player.shuffle
                    }
                }

                Rectangle {
                    width: 38; height: 38; radius: 19
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.theme ? root.theme.empty : "#336279"
                    opacity: root.hasPlayer ? 1 : 0.45
                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: root._icons + "media-skip-backward-symbolic.svg"
                        iconSize: 17
                        iconColor: root.theme ? root.theme.textBright : "#f7f7f7"
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.hasPlayer
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player) root.player.previous()
                    }
                }

                Rectangle {
                    width: 52; height: 52; radius: 26
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.theme ? root.theme.active : "#a6cadd"
                    opacity: root.hasPlayer ? 1 : 0.45
                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: root._icons + (root.playing ? "media-playback-pause-symbolic.svg" : "media-playback-start-symbolic.svg")
                        iconSize: 24
                        iconColor: root.theme ? root.theme.activeText : "#272727"
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.hasPlayer
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player) root.player.togglePlaying()
                    }
                }

                Rectangle {
                    width: 38; height: 38; radius: 19
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.theme ? root.theme.empty : "#336279"
                    opacity: root.hasPlayer ? 1 : 0.45
                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: root._icons + "media-skip-forward-symbolic.svg"
                        iconSize: 17
                        iconColor: root.theme ? root.theme.textBright : "#f7f7f7"
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.hasPlayer
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player) root.player.next()
                    }
                }

                Rectangle {
                    width: 30; height: 30; radius: 15
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.player && root.player.loopState !== MprisLoopState.None
                        ? (root.theme ? root.theme.active : "#a6cadd")
                        : (root.theme ? root.theme.empty : "#336279")
                    opacity: root.player && root.player.loopSupported ? 1 : 0.4
                    Text {
                        anchors.centerIn: parent
                        text: "⟳"
                        color: root.player && root.player.loopState !== MprisLoopState.None
                            ? (root.theme ? root.theme.activeText : "#272727")
                            : (root.theme ? root.theme.text : "#c2c5c6")
                        font.pixelSize: 15
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.player && root.player.loopSupported
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.player) return
                            var s = root.player.loopState
                            root.player.loopState = s === MprisLoopState.None
                                ? MprisLoopState.Playlist
                                : (s === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None)
                        }
                    }
                }
            }
        }

        // Sağ: oynatıcı seçimi + ses
        ColumnLayout {
            Layout.preferredWidth: 142
            Layout.fillHeight: true
            spacing: 6

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: "ŞİMDİ ÇALIYOR"
                color: theme ? theme.textMuted : "#7fa8bc"
                font.pixelSize: 9
                font.family: theme ? theme.fontFamily : "monospace"
            }

            Flow {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: PlayerService.players
                    DeviceChip {
                        theme: root.theme
                        label: root.playerLabel(modelData)
                        selected: PlayerService.player === modelData
                        onClicked: PlayerService.select(modelData)
                    }
                }
            }

            Item { Layout.fillHeight: true }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: root.player && root.player.identity ? root.player.identity : ""
                color: theme ? theme.textMuted : "#7fa8bc"
                font.pixelSize: 8
                font.family: theme ? theme.fontFamily : "monospace"
                elide: Text.ElideRight
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                ColorizedIcon {
                    source: AudioService.muted
                        ? root._icons + "audio-volume-muted-symbolic.svg"
                        : root._icons + "audio-volume-high-symbolic.svg"
                    iconSize: 15
                    iconColor: AudioService.muted
                        ? (theme ? theme.warn : "#d09caa")
                        : (theme ? theme.text : "#c2c5c6")
                }

                LevelSlider {
                    Layout.fillWidth: true
                    theme: root.theme
                    value: AudioService.volume
                    muted: AudioService.muted
                    onMoved: function(v) { AudioService.setVolume(v) }
                }

                Rectangle {
                    width: 24; height: 22; radius: 5
                    color: AudioService.muted
                        ? (theme ? theme.hover : "#5394b6")
                        : (theme ? theme.empty : "#336279")
                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: AudioService.muted
                            ? root._icons + "audio-volume-muted-symbolic.svg"
                            : root._icons + "audio-volume-high-symbolic.svg"
                        iconSize: 11
                        iconColor: AudioService.muted
                            ? (theme ? theme.warn : "#d09caa")
                            : (theme ? theme.text : "#c2c5c6")
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: AudioService.toggleMute()
                    }
                }
            }
        }
    }
}
