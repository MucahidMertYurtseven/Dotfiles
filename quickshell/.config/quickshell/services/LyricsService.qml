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
    readonly property bool mediaEnabled: SettingsService.loaded && SettingsService.modules.media !== false

    function _signature() {
        if (!root.mediaEnabled || !PlayerService.hasPlayer) return ""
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
    // artPath'i hemen temizleme: yeni kapak hazır olana kadar eski kapak görünür
    // kalsın ve uzaktaki artUrl'ye gereksiz geçiş (ek yükleme) olmasın.
    function invalidate() {
        requestKey = ""
        requestSeq = requestSeq + 1
        found = false
        synced = false
        lines = []
        instrumentalSegments = []
    }

    function request() {
        if (!root.mediaEnabled || !SettingsService.lyricsEnabled) {
            if (requestKey !== "") clear()
            return
        }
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
        if (String(PlayerService.artUrl || "") === "")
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
            if (!root.mediaEnabled) return
            if (!data || data.requestId === undefined || data.requestId !== root.requestSeq) return
            if (topic === "art") {
                root.artPath = data.path ? String(data.path) : ""
                return
            }
            if (topic !== "lyrics") return
            root.found = !!data.found
            root.synced = !!data.synced
            // Enstrümantal (♪) satırlarını dışarıda bırak; söz listesi yalnızca
            // söylenen satırlardan oluşsun. Uzun boşluklarda önceki söz bir
            // sonraki satır başlayana kadar yanık kalır.
            var rawLines = data.lines || []
            var vocalLines = []
            for (var li = 0; li < rawLines.length; li++) {
                var ln = rawLines[li]
                if (!ln || ln.isInstrumental === true) continue
                if (String(ln.text || "").trim() === "" && (!ln.words || ln.words.length === 0)) continue
                vocalLines.push(ln)
            }
            root.lines = vocalLines
            root.instrumentalSegments = []
            if (data.artPath) root.artPath = String(data.artPath)
        }
    }

    Connections {
        target: core
        function onReadyChanged() {
            if (core.ready && root.mediaEnabled) {
                root.requestKey = ""
                root.request()
            }
        }
    }

    Timer {
        // Şarkı değişimi sinyallerle anında tetiklenir; bu yalnızca geç gelen
        // metadata/soket yeniden bağlantısı için yedek yoklamadır.
        // Duraklatılmış oyuncuda yedek yoklama gereksiz (başlık/oynatıcı
        // sinyalleri durumu zaten anında tazeler).
        interval: 2000
        running: root.mediaEnabled && SettingsService.lyricsEnabled
            && PlayerService.hasPlayer && PlayerService.isPlaying
        repeat: true
        onTriggered: root.request()
    }

    Connections {
        target: SettingsService
        function onModulesChanged() {
            if (root.mediaEnabled) root.request()
            else root.clear()
        }
        function onLyricsEnabledChanged() {
            if (root.mediaEnabled && SettingsService.lyricsEnabled) root.request()
            else root.clear()
        }
    }

    Connections {
        target: PlayerService
        function onTrackTitleChanged() {
            if (!root.mediaEnabled) return
            root.invalidate(); root.request()
        }
        function onTrackArtistChanged() {
            if (!root.mediaEnabled) return
            root.invalidate(); root.request()
        }
        function onPlayerChanged() {
            if (!root.mediaEnabled) { root.clear(); return }
            root.positionMs = PlayerService.position * 1000
            root.invalidate()
            root.request()
        }
    }
}
