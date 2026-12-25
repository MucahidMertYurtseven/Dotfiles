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
    property double requestSeq: 0
    property bool found: false
    property bool synced: false
    property string artPath: ""
    property var lines: []
    property var instrumentalSegments: []
    property real positionMs: 0

    readonly property bool hasLyrics: found && lines.length > 0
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
        requestSeq = requestSeq + 1
        found = false
        synced = false
        lines = []
        instrumentalSegments = []
        artPath = ""
    }

    // Şarkı geçişinde eski sözleri beklemeden bırak; uçuştaki cevabı geçersiz kıl.
    function invalidate() {
        requestKey = ""
        requestSeq = requestSeq + 1
        found = false
        synced = false
        lines = []
        instrumentalSegments = []
        artPath = ""
    }

    function request() {
        var sig = _signature()
        if (sig === "") {
            if (requestKey !== "") clear()
            return
        }
        if (sig === requestKey) return
        requestKey = sig
        requestSeq = requestSeq + 1
        var nextId = requestSeq
        found = false
        synced = false
        lines = []
        instrumentalSegments = []
        artPath = ""
        var sent = core.send("lyrics_fetch", {
            requestId: requestSeq,
            title: PlayerService.trackTitle || "",
            artist: PlayerService.trackArtist || "",
            album: PlayerService.trackAlbum || "",
            duration: PlayerService.length || 0,
            artUrl: PlayerService.artUrl || "",
            videoId: _videoId(),
            trackUrl: PlayerService.trackUrl,
            trackId: PlayerService.trackId,
            playerApp: PlayerService.player
                ? [PlayerService.player.identity, PlayerService.player.desktopEntry,
                   PlayerService.player.dbusName].join(" ")
                : ""
        })
        sent = core.send("art_cache", {
            requestId: requestSeq,
            artUrl: PlayerService.artUrl || ""
        }) && sent
        // Soket henüz bağlı değilse imzayı bırak; sonraki tick tekrar denesin.
        if (!sent) requestKey = ""
    }

    function _videoId() {
        var candidates = [PlayerService.trackUrl, PlayerService.trackId,
            PlayerService.player && PlayerService.player.metadata
                ? String(PlayerService.player.metadata["xesam:url"] || "") : ""]
        for (var i = 0; i < candidates.length; i++) {
            var text = String(candidates[i] || "")
            if (/^[A-Za-z0-9_-]{11}$/.test(text)) return text
            var m = text.match(/[?&]v=([A-Za-z0-9_-]{11})/)
            if (m) return m[1]
            m = text.match(/youtu\.be\/([A-Za-z0-9_-]{11})/)
            if (m) return m[1]
        }
        return ""
    }

    function lineIndexAt(ms) {
        if (!lines || lines.length === 0) return -1
        // Şarkı/ilk satır başlamadan hiçbir satır aktif değildir; bir satır
        // başladıktan sonra sıradaki satır (veya enstrümantal işaret) başlayana
        // kadar aktif kalır (kısa aralıklarda söz kaybolmaz).
        var active = -1
        for (var i = 0; i < lines.length; i++) {
            if (ms < lines[i].startMs) break
            active = i
        }
        return active
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (!data || data.requestId === undefined || data.requestId !== root.requestSeq) return
            if (topic === "art") {
                if (data.path) root.artPath = String(data.path)
                return
            }
            if (topic !== "lyrics") return
            root.found = !!data.found
            root.synced = !!data.synced
            // Enstrümantal (♪) satırları da listede tutulur; medya kartı bunları
            // Aeri tarzı dolan nota olarak çizer. Boş söz satırları atılır.
            var rawLines = data.lines || []
            var shownLines = []
            for (var li = 0; li < rawLines.length; li++) {
                var ln = rawLines[li]
                if (!ln) continue
                if (ln.isInstrumental === true) {
                    shownLines.push(ln)
                    continue
                }
                if (String(ln.text || "").trim() === "" && (!ln.words || ln.words.length === 0)) continue
                shownLines.push(ln)
            }
            root.lines = shownLines
            root.instrumentalSegments = []
            if (data.artPath) root.artPath = String(data.artPath)
        }
    }

    Connections {
        target: core
        function onReadyChanged() {
            if (core.ready) {
                root.requestKey = ""
                root.request()
            }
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
        function onTrackTitleChanged() { root.invalidate() }
        function onTrackArtistChanged() { root.invalidate() }
        function onPlayerChanged() {
            root.positionMs = PlayerService.position * 1000
            root.invalidate()
            root.request()
        }
    }
}
