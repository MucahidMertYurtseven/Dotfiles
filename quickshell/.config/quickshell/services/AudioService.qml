// ============================================================
// SES SERVİSİ (Singleton) — Pipewire ses kontrolü
// Varsayılan çıkış/giriş, cihaz seçimi ve uygulama miksırı.
// ============================================================
pragma Singleton
import QtQuick
import Quickshell.Services.Pipewire
import qs.components

Item {
    id: root
    visible: false

    property bool ready: Pipewire.ready ?? false

    readonly property var defaultOutput: Pipewire.defaultAudioSink
    readonly property var defaultInput: Pipewire.defaultAudioSource

    // Hoparlör / çıkış
    readonly property real maxVolume: 1.5   // %150'ye kadar yazılımsal yükseltme
    // Düşük yüzdelerin duyulabilir kalması için UI -> ham ses eğrisi (0.55 üssü).
    readonly property real curveExponent: 0.55
    readonly property real rawVolume: defaultOutput?.audio?.volume ?? 0
    readonly property real volume: rawToUi(rawVolume)
    property bool muted: defaultOutput?.audio?.muted ?? false
    function rawToUi(raw) {
        var r = Math.max(0, raw)
        if (r <= 0) return 0
        if (r <= 1.0) return Math.pow(r, 1.0 / root.curveExponent)
        return Math.min(root.maxVolume, r)
    }
    function uiToRaw(ui) {
        var u = Math.max(0, Math.min(root.maxVolume, ui))
        if (u <= 1.0) return Math.pow(u, root.curveExponent)
        return u
    }
    property string deviceName: defaultOutput?.description
        ?? defaultOutput?.name ?? "Ses"

    // Mikrofon / giriş
    property real micVolume: defaultInput?.audio?.volume ?? 0
    property bool micMuted: defaultInput?.audio?.muted ?? false
    property string micName: defaultInput?.description
        ?? defaultInput?.name ?? "Mikrofon"

    // ThinkPad F1 LED'i ALSA Master mute'unu izler; PipeWire değişimini
    // ALSA'ya yansıt (qs-core üzerinden, shell/process yok).
    onMutedChanged: if (coreAudio.ready) coreAudio.send("alsa_mute_sync", { muted: root.muted })

    function _label(n) {
        if (!n) return ""
        return n.description || n.nickname || n.name || "Bilinmeyen cihaz"
    }

    function _sortedDevices(list, defaultNode) {
        var arr = list.slice()
        arr.sort(function(a, b) {
            if (a === defaultNode) return -1
            if (b === defaultNode) return 1
            return String(root._label(a)).localeCompare(String(root._label(b)))
        })
        return arr
    }

    readonly property var outputDevices: {
        var out = []
        var nodes = Pipewire.nodes.values
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i]
            if (n.audio && !n.isStream && n.isSink)
                out.push(n)
        }
        return _sortedDevices(out, defaultOutput)
    }

    readonly property var inputDevices: {
        var out = []
        var nodes = Pipewire.nodes.values
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i]
            // Monitor kaynakları (loopback) mikrofon listesine girmesin.
            if (n.audio && !n.isStream && !n.isSink
                    && String(n.name || "").indexOf(".monitor") < 0)
                out.push(n)
        }
        return _sortedDevices(out, defaultInput)
    }

    // Uygulama başına tek satır: aynı isimli çoklu stream'ler tek grupta
    readonly property var appStreams: {
        var out = []
        var seen = {}
        var nodes = Pipewire.nodes.values
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i]
            if (!n.audio || !n.isStream || !n.isSink) continue
            var name = n.name || ""
            if (name === "" || name === "quickshell" || name.toLowerCase().indexOf("peak detect") >= 0)
                continue
            if (seen[name]) continue
            seen[name] = true
            out.push(n)
        }
        out.sort(function(a, b) { return String(a.name).localeCompare(String(b.name)) })
        return out
    }

    function setVolume(v) {
        var a = defaultOutput?.audio
        if (a) a.volume = root.uiToRaw(v)
    }

    function toggleMute() {
        var a = defaultOutput?.audio
        if (a) a.muted = !a.muted
    }

    function toggleMicMute() {
        var a = defaultInput?.audio
        if (a) a.muted = !a.muted
    }

    function setMicVolume(v) {
        var a = defaultInput?.audio
        if (a) a.volume = v
    }

    function setDefaultOutput(node) {
        if (node)
            Pipewire.preferredDefaultAudioSink = node
    }

    function setDefaultInput(node) {
        if (node)
            Pipewire.preferredDefaultAudioSource = node
    }

    // Aynı uygulamanın tüm playback stream'lerini birlikte ayarla
    function setAppVolume(node, v) {
        if (!node) return
        var nodes = Pipewire.nodes.values
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i]
            if (n.isStream && n.audio && n.isSink && n.name === node.name)
                n.audio.volume = v
        }
    }

    function setAppMuted(node, m) {
        if (!node) return
        var nodes = Pipewire.nodes.values
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i]
            if (n.isStream && n.audio && n.isSink && n.name === node.name)
                n.audio.muted = m
        }
    }

    function toggleAppMute(node) {
        if (!node || !node.audio) return
        setAppMuted(node, !node.audio.muted)
    }

    // Varsayılan cihazları otomatik takip et
    PwObjectTracker {
        objects: [ Pipewire.defaultAudioSink, Pipewire.defaultAudioSource ]
    }
    PwObjectTracker { objects: root.outputDevices }
    PwObjectTracker { objects: root.inputDevices }
    PwObjectTracker { objects: root.appStreams }

    CoreClient { id: coreAudio }
}
