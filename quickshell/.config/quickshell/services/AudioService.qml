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
    property real volume: defaultOutput?.audio?.volume ?? 0
    property bool muted: defaultOutput?.audio?.muted ?? false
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

    function volumeIconName(value, muted) {
        if (muted || !value || value <= 0) return "volume_off.svg"
        if (value <= 0.33) return "volume_mute.svg"
        if (value <= 0.66) return "volume_down.svg"
        return "volume_up.svg"
    }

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
        if (a) a.volume = v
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
