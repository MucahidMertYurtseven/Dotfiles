// ============================================================
// DİNAMİK ADA — genişlemiş medya oynatıcı
// Solid siyah zemin. Arkada gerçek ses seviyesine tepki veren
// ekolayzır çubukları; üzerinden kayan parça bilgisi.
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool expanded: false

    signal closeRequested()

    readonly property string _icons: Quickshell.shellDir + "/bar/icons/"
    readonly property var player: PlayerService.player
    readonly property bool hasPlayer: player !== null
    readonly property bool playing: hasPlayer ? player.isPlaying : false
    readonly property real length: hasPlayer ? Math.max(0, player.length || 0) : 0
    readonly property string cover: PlayerService.artUrl !== ""
        ? PlayerService.artUrl
        : _icons + "default_art.jpg"

    readonly property string dispText: {
        if (!hasPlayer) return "Medya yok"
        var t = PlayerService.trackTitle
        var a = PlayerService.trackArtist
        if (t !== "" && a !== "") return t + " - " + a
        if (t !== "") return t
        if (a !== "") return a
        return "Medya"
    }

    property real _pos: 0
    property bool dragging: false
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

    // ---- gerçek ses analizli ekolayzır ----------------------------
    property var _eq: []
    property int _eqBars: 64
    property int _eqTick: 0

    function _updateEq() {
        var n = root._eqBars
        if (root._eq.length !== n) {
            var zero = []
            for (var z = 0; z < n; z++) zero.push(0)
            root._eq = zero
        }
        var h = root._eq.slice()

        if (!root.playing) {
            for (var d = 0; d < n; d++) h[d] = h[d] * 0.86
            root._eq = h
            return
        }

        var peak = Math.max(AudioLevelService.peakLeft || 0, AudioLevelService.peakRight || 0)
        var vol = Math.pow(peak, 1.33) * 0.85
        var t = root._eqTick++

        for (var i = 0; i < n; i++) {
            if (vol < 0.04) {
                h[i] = h[i] * 0.86
                continue
            }
            var dist = Math.abs((n / 2) - i) / (n / 2)
            var bell = 1.0 - (dist * 0.25)
            var fast = Math.abs(Math.sin(i * 4.0 + t * 0.5))
            var slow = Math.abs(Math.cos(i * 2.0 - t * 0.2))
            var noise = fast * 0.55 + slow * 0.45
            var target = vol * noise * bell * 150
            target = Math.max(2, Math.min(150, target))
            if (target > h[i]) h[i] = h[i] * 0.25 + target * 0.75
            else h[i] = h[i] * 0.90 + target * 0.10
        }
        root._eq = h
    }

    Timer {
        interval: 70
        running: root.expanded
        repeat: true
        onTriggered: root._updateEq()
    }

    Timer {
        interval: 500
        running: root.expanded
        repeat: true
        onTriggered: {
            if (root.player && !root.dragging) {
                var p = root.player.position
                if (p >= 0) root._pos = p
            }
        }
    }

    Component.onCompleted: root._updateEq()
    onExpandedChanged: if (expanded) root._updateEq()
    onPlayerChanged: root._pos = player ? player.position : 0

    // ---- arka plan ekolayzır --------------------------------------
    Row {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.topMargin: 26
        anchors.bottomMargin: 6
        spacing: 2
        opacity: 0.16

        Repeater {
            model: root._eqBars
            Rectangle {
                width: (parent.width - (root._eqBars - 1) * 2) / root._eqBars
                height: root._eq.length > index ? root._eq[index] : 0
                anchors.verticalCenter: parent.verticalCenter
                radius: width / 2
                color: "#ffffff"
                Behavior on height { NumberAnimation { duration: 60 } }
            }
        }
    }

    // Kayan yazı — ekolayzırın üzerinden geçer
    component MarqueeText: Item {
        id: mq
        property string text: ""
        property color textColor: "#ffffff"
        property int pixelSize: 18
        property bool bold: true
        property string family: "monospace"
        implicitHeight: mtext.implicitHeight
        clip: true

        property real _x: width

        Text {
            id: mtext
            x: mq._x
            anchors.verticalCenter: parent.verticalCenter
            text: mq.text
            color: mq.textColor
            font.pixelSize: mq.pixelSize
            font.bold: mq.bold
            font.family: mq.family
        }

        Text {
            x: mtext.x + mtext.width + 80
            anchors.verticalCenter: parent.verticalCenter
            text: mq.text
            color: mq.textColor
            font.pixelSize: mq.pixelSize
            font.bold: mq.bold
            font.family: mq.family
            visible: mtext.width > 0
        }

        Timer {
            interval: 30
            running: mq.text !== "" && mq.width > 0
            repeat: true
            onTriggered: {
                mq._x -= 1
                if (mq._x + mtext.width < 0)
                    mq._x += mtext.width + 80
            }
        }

        onTextChanged: mq._x = mq.width
        onWidthChanged: if (mq._x > mq.width) mq._x = mq.width
    }

    // Üst tutamak: tıklayınca kapanır
    Item {
        width: parent.width
        height: 28
        anchors.top: parent.top
        z: 20
        Rectangle {
            width: 44; height: 5; radius: 2.5
            anchors.centerIn: parent
            color: "#555555"
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closeRequested()
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 34
        anchors.bottomMargin: 14
        spacing: 14

        Rectangle {
            Layout.preferredWidth: 132
            Layout.preferredHeight: 132
            Layout.alignment: Qt.AlignTop
            radius: 10
            color: "#111111"
            clip: true

            Image {
                anchors.fill: parent
                source: root.cover
                sourceSize.width: 300
                sourceSize.height: 300
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                visible: status === Image.Ready
            }

            ColorizedIcon {
                anchors.centerIn: parent
                source: root._icons + "music-note-symbolic.svg"
                iconSize: 42
                iconColor: "#666666"
                visible: !root.hasPlayer
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 5

            MarqueeText {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                text: root.dispText
                textColor: "#ffffff"
                pixelSize: 18
                bold: true
                family: root.theme ? root.theme.fontFamily : "monospace"
            }

            Text {
                Layout.fillWidth: true
                text: root.hasPlayer ? (root.player.identity || "MPRIS") : ""
                color: "#8f8f8f"
                font.pixelSize: 10
                font.family: root.theme ? root.theme.fontFamily : "monospace"
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    text: root.formatTime(root._pos)
                    color: "#9a9a9a"
                    font.pixelSize: 10
                    font.family: root.theme ? root.theme.fontFamily : "monospace"
                }
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 4
                        radius: 2
                        color: "#333333"
                        Rectangle {
                            width: parent.width * root.progress
                            height: parent.height
                            radius: parent.radius
                            color: "#ffffff"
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
                Text {
                    text: "-" + root.formatTime(Math.max(0, root.length - root._pos))
                    color: "#9a9a9a"
                    font.pixelSize: 10
                    font.family: root.theme ? root.theme.fontFamily : "monospace"
                }
            }

            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 18

                Rectangle {
                    width: 32; height: 32; radius: 16
                    color: "transparent"
                    anchors.verticalCenter: parent.verticalCenter
                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: root._icons + "media-skip-backward-symbolic.svg"
                        iconSize: 20
                        iconColor: "#ffffff"
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.hasPlayer
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player) root.player.previous()
                    }
                }

                Rectangle {
                    width: 44; height: 44; radius: 22
                    color: "#ffffff"
                    anchors.verticalCenter: parent.verticalCenter
                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: root._icons + (root.playing ? "media-playback-pause-symbolic.svg" : "media-playback-start-symbolic.svg")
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

                Rectangle {
                    width: 32; height: 32; radius: 16
                    color: "transparent"
                    anchors.verticalCenter: parent.verticalCenter
                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: root._icons + "media-skip-forward-symbolic.svg"
                        iconSize: 20
                        iconColor: "#ffffff"
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.hasPlayer
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player) root.player.next()
                    }
                }
            }
        }
    }
}
