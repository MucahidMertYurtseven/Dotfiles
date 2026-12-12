// ============================================================
// ŞARKI SÖZÜ SERVİSİ — qs-core lyrics motoru
// Kelime zamanlamalı LRC + albüm rengi; UI'ı kilitlemeden.
// ============================================================
pragma Singleton
import QtQuick
import qs.components

Item {
    id: root
    visible: false

    property string requestKey: ""
    property int requestSeq: 0
    property bool found: false
    property bool synced: false
    property string bgPrimary: "#12141a"
    property string bgSecondary: "#1e2230"
    property var lines: []
    property real positionMs: 0

    readonly property bool hasLyrics: found && synced && lines.length > 0
    readonly property bool hasPlayer: PlayerService.hasPlayer

    function _signature() {
        if (!PlayerService.hasPlayer) return ""
        var title = String(PlayerService.trackTitle || "")
        if (title === "") return ""
        return title + "\u0001" + String(PlayerService.trackArtist || "")
            + "\u0001" + String(PlayerService.trackAlbum || "")
            + "\u0001" + String(Math.round(PlayerService.length || 0))
            + "\u0001" + String(PlayerService.artUrl || "")
    }

    function clear() {
        requestKey = ""
        requestSeq++
        found = false
        synced = false
        lines = []
        bgPrimary = "#12141a"
        bgSecondary = "#1e2230"
    }

    function request() {
        var sig = _signature()
        if (sig === "") {
            if (requestKey !== "") clear()
            return
        }
        if (sig === requestKey) return
        requestKey = sig
        requestSeq++
        found = false
        synced = false
        lines = []
        bgPrimary = "#12141a"
        bgSecondary = "#1e2230"
        core.send("lyrics_fetch", {
            requestId: requestSeq,
            title: PlayerService.trackTitle || "",
            artist: PlayerService.trackArtist || "",
            album: PlayerService.trackAlbum || "",
            duration: PlayerService.length || 0,
            artUrl: PlayerService.artUrl || ""
        })
    }

    function lineIndexAt(ms) {
        if (!lines || lines.length === 0) return -1
        for (var i = 0; i < lines.length; i++) {
            var l = lines[i]
            if (ms < l.startMs) return Math.max(0, i - 1)
            if (ms <= l.endMs) return i
        }
        return lines.length - 1
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic !== "lyrics" || !data) return
            if (data.requestId === undefined || data.requestId !== root.requestSeq) return
            root.found = !!data.found
            root.synced = !!data.synced
            root.lines = data.lines || []
            if (data.bgPrimary) root.bgPrimary = String(data.bgPrimary)
            if (data.bgSecondary) root.bgSecondary = String(data.bgSecondary)
        }
    }

    Timer {
        interval: 600
        running: true
        repeat: true
        onTriggered: root.request()
    }

    Timer {
        interval: 80
        running: root.hasPlayer
        repeat: true
        onTriggered: {
            if (PlayerService.player) {
                var p = PlayerService.player.position
                if (p >= 0) root.positionMs = p * 1000
            }
        }
    }

    Connections {
        target: PlayerService
        function onPlayerChanged() {
            root.positionMs = PlayerService.position * 1000
            root.request()
        }
    }
}
