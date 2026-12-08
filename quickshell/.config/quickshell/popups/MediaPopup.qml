// ============================================================
// MEDYA POPUP'I — yatay oynatıcı, albüm kapağı, kontroller
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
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

    onPlayerChanged: {
        _pos = player ? player.position : 0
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
        anchors.margins: theme?.popupPad ?? 12
        spacing: 14

        // Sol: kapak + parça bilgisi
        ColumnLayout {
            Layout.preferredWidth: 200
            Layout.fillHeight: true
            spacing: 7

            Rectangle {
                Layout.preferredWidth: 180
                Layout.preferredHeight: 180
                Layout.alignment: Qt.AlignHCenter
                radius: 10
                color: theme ? theme.empty : "#336279"
                clip: true

                Image {
                    anchors.fill: parent
                    source: root.cover
                    sourceSize.width: 360
                    sourceSize.height: 360
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    visible: status === Image.Ready
                }

                ColorizedIcon {
                    anchors.centerIn: parent
                    source: root._icons + "music-note-symbolic.svg"
                    iconSize: 56
                    iconColor: theme ? theme.textMuted : "#7fa8bc"
                    visible: !root.hasPlayer
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.title !== "" ? root.title : (root.hasPlayer ? "Bilinmeyen parça" : "Medya yok")
                color: theme ? theme.textBright : "#f7f7f7"
                font.pixelSize: 14
                font.bold: true
                font.family: theme ? theme.fontFamily : "monospace"
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Text {
                Layout.fillWidth: true
                text: root.artist !== "" ? root.artist : (root.hasPlayer ? "\u2014" : "Bir oynatıcı başlat")
                color: theme ? theme.textMuted : "#7fa8bc"
                font.pixelSize: 11
                font.family: theme ? theme.fontFamily : "monospace"
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: root.formatTime(root._pos)
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.formatTime(root.length)
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                }
            }

            LevelSlider {
                Layout.fillWidth: true
                theme: root.theme
                value: root.progress
                onMoved: function(v) {
                    root._dragging = true
                    root.seek(v)
                }
            }
        }

        // Sağ: oynatıcı seçimi + kontroller + ses
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "ŞİMDİ ÇALIYOR"
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                    Layout.fillWidth: true
                }
                Text {
                    text: PlayerService.manualSelection ? "elle seçildi" : ""
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 8
                    font.family: theme ? theme.fontFamily : "monospace"
                }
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

            // Kontroller
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12

                Repeater {
                    model: [
                        { icon: "media-skip-backward-symbolic.svg", action: "prev", size: 18 },
                        { icon: root.playing ? "media-playback-pause-symbolic.svg" : "media-playback-start-symbolic.svg", action: "toggle", size: 24 },
                        { icon: "media-skip-forward-symbolic.svg", action: "next", size: 18 }
                    ]

                    Rectangle {
                        width: modelData.action === "toggle" ? 48 : 38
                        height: modelData.action === "toggle" ? 48 : 38
                        radius: width / 2
                        color: modelData.action === "toggle"
                            ? (root.theme ? root.theme.active : "#a6cadd")
                            : (root.theme ? root.theme.empty : "#336279")
                        border.color: root.theme ? root.theme.border : "#66376075"
                        border.width: 1
                        opacity: root.hasPlayer ? 1 : 0.45

                        ColorizedIcon {
                            anchors.centerIn: parent
                            source: root._icons + modelData.icon
                            iconSize: modelData.size
                            iconColor: modelData.action === "toggle"
                                ? (root.theme ? root.theme.activeText : "#272727")
                                : (root.theme ? root.theme.textBright : "#f7f7f7")
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: root.hasPlayer
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!root.player) return
                                if (modelData.action === "prev") root.player.previous()
                                else if (modelData.action === "next") root.player.next()
                                else root.player.togglePlaying()
                            }
                        }
                    }
                }
            }

            // Sistem sesi
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ColorizedIcon {
                    source: AudioService.muted
                        ? root._icons + "audio-volume-muted-symbolic.svg"
                        : root._icons + "audio-volume-high-symbolic.svg"
                    iconSize: 16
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
                    width: 28; height: 24; radius: 5
                    color: AudioService.muted
                        ? (theme ? theme.hover : "#5394b6")
                        : (theme ? theme.empty : "#336279")
                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: AudioService.muted
                            ? root._icons + "audio-volume-muted-symbolic.svg"
                            : root._icons + "audio-volume-high-symbolic.svg"
                        iconSize: 12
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
