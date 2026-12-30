// ============================================================
// MEDYA OYNATICI SERVİSİ (Singleton) — MPRIS oynatıcı seçimi
// Tarayıcı/WhatsApp gibi uygulamalar yerine müzik oynatıcısını
// tercih eder; kullanıcı manuel seçim yapabilir.
// ============================================================
pragma Singleton
import QtQuick
import Quickshell.Services.Mpris

Item {
    id: root
    visible: false

    readonly property bool mediaActive: SettingsService.loaded && SettingsService.modules.media !== false
    readonly property var players: mediaActive ? Mpris.players.values : []
    property var player: null
    property bool manualSelection: false

    readonly property bool hasPlayer: mediaActive && player !== null
    readonly property string trackTitle: hasPlayer ? player.trackTitle : ""
    readonly property string trackArtist: hasPlayer ? player.trackArtist : ""
    readonly property string trackAlbum: hasPlayer ? (player.trackAlbum || "") : ""
    readonly property var metadata: hasPlayer ? (player.metadata || ({})) : ({})
    readonly property string trackUrl: String(metadata["xesam:url"] || "")
    readonly property string trackId: String(metadata["mpris:trackid"] || "")
    readonly property bool isPlaying: hasPlayer ? player.isPlaying : false
    readonly property real position: hasPlayer ? player.position : 0
    readonly property real length: hasPlayer ? player.length : 0
    readonly property string artUrl: hasPlayer ? (player.trackArtUrl || "") : ""

    function _identity(p) {
        return String((p.identity || "") + " " + (p.desktopEntry || "") + " " + (p.dbusName || "")).toLowerCase()
    }

    function _score(p) {
        if (!p) return -10000
        var id = _identity(p)
        var score = 0
        if (p.isPlaying) score += 100
        else if (p.playbackState === MprisPlaybackState.Paused) score += 20
        if (/spotify|youtube|music|vlc|mpv|strawberry|elisa|amberol|audacious|cmus|mpd|rhythmbox|clementine|foobar/.test(id))
            score += 60
        if (/whatsapp|discord|telegram|signal|zoom|teams|slack/.test(id))
            score -= 130
        if (p.trackTitle && p.trackArtist) score += 30
        else if (p.trackTitle) score += 5
        else score -= 45
        if (p === root.player) score += 8
        return score
    }

    function refresh() {
        if (!mediaActive) {
            if (player !== null) player = null
            manualSelection = false
            return
        }
        var list = players
        if (list.length === 0) {
            player = null
            return
        }
        var currentExists = false
        for (var i = 0; i < list.length; i++) {
            if (list[i] === player) { currentExists = true; break }
        }
        if (currentExists && manualSelection) return

        var best = null
        var bestScore = -100000
        for (var j = 0; j < list.length; j++) {
            var sc = _score(list[j])
            if (sc > bestScore) {
                bestScore = sc
                best = list[j]
            }
        }
        if (currentExists) {
            // Mevcut oynatıcı hâlâ iyi skorda ise onu koru (gereksiz geçiş yapma)
            if (_score(player) >= bestScore - 8) return
        }
        if (best !== player) {
            player = best
            manualSelection = false
        }
    }

    function select(p) {
        if (!mediaActive || !p) return
        player = p
        manualSelection = true
    }

    Connections {
        target: SettingsService
        function onModulesChanged() {
            if (!root.mediaActive) {
                root.player = null
                root.manualSelection = false
            } else {
                root.refresh()
            }
        }
    }

    Component.onCompleted: refresh()
    Timer {
        interval: 1500
        running: root.mediaActive && root.players.length > 0
        repeat: true
        onTriggered: root.refresh()
    }
}
