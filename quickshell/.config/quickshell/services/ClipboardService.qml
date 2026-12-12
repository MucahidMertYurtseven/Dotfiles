// ============================================================
// PANO SERVİSİ (Singleton)
// cliphist geçmişini okur, türlerini sınıflandırır ve seçilen
// girdiyi wl-copy ile panoya geri kopyalar.
//
// Görsel önizlemeler yalnızca seçildiğinde /tmp/quickshell-clip
// altına çözülür; 139 MB'lık veritabanı açılışı bekletmez.
// ============================================================
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    // [{ id, raw, preview, kind, color }]
    property var entries: []
    property bool loading: false
    property string lastError: ""

    // Seçili öğe önizlemesi
    property string previewId: ""
    property string previewKind: ""
    property string previewText: ""
    property string previewImage: ""   // file:///tmp/...
    property color previewColor: "transparent"
    property bool previewLoading: false

    signal copied()
    signal copyFailed(string message)

    readonly property int maxEntries: 200
    readonly property string cacheDir: "/tmp/quickshell-clip"

    property var _textCache: ({})
    property var _imageReady: ({})
    property string _imageTargetId: ""
    property string _textTargetId: ""
    property string _pendingImageId: ""
    property string _pendingTextId: ""
    property var _copyTarget: null

    // ------------------------------------------------------------
    // Geçmişi yenile
    // ------------------------------------------------------------
    function refresh() {
        if (listProc.running)
            return
        loading = true
        lastError = ""
        // 139 MB DB'de tüm geçmişi dökmemek için ilk 200 kayıt.
        listProc.command = ["sh", "-c", "cliphist list 2>/dev/null | head -n 200"]
        listProc.running = true
    }

    // ------------------------------------------------------------
    // Tür / renk yardımcıları
    // ------------------------------------------------------------
    function kindOf(preview) {
        var p = String(preview || "").trim()
        if (p.indexOf("[[ binary data") === 0)
            return "image"
        if (/^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(p)
                || /^rgba?\(/i.test(p))
            return "color"
        return "text"
    }

    function colorOf(preview) {
        var s = String(preview || "").trim()
        if (/^#[0-9a-fA-F]{3}$/.test(s))
            return "#" + s[1] + s[1] + s[2] + s[2] + s[3] + s[3]
        if (/^#[0-9a-fA-F]{6}$/.test(s))
            return s.toLowerCase()
        if (/^#[0-9a-fA-F]{8}$/.test(s))
            return "#" + s.substr(3, 6).toLowerCase()
        var m = /^rgba?\(\s*(\d+)\s*[, ]\s*(\d+)\s*[, ]\s*(\d+)/i.exec(s)
        if (m)
            return Qt.rgba(parseInt(m[1], 10) / 255,
                           parseInt(m[2], 10) / 255,
                           parseInt(m[3], 10) / 255, 1)
        return "transparent"
    }

    function _parseList(text) {
        var out = []
        var lines = String(text || "").split("\n")
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i]
            if (!line)
                continue
            var tab = line.indexOf("\t")
            var id = tab > 0 ? line.substring(0, tab) : ""
            var preview = tab > 0 ? line.substring(tab + 1) : line
            if (!/^[0-9]+$/.test(id))
                continue
            var kind = kindOf(preview)
            var label = preview
            if (kind === "image") {
                var m = /binary data.*?\b(png|jpe?g|webp|gif|bmp)\b\s+(\d+)x(\d+)/i.exec(preview)
                label = m
                    ? ("Görsel · " + m[1].toUpperCase() + " " + m[2] + "×" + m[3])
                    : "Görsel"
            }
            out.push({
                id: id,
                raw: line,
                preview: preview,
                label: label,
                kind: kind,
                color: kind === "color" ? colorOf(preview) : "transparent"
            })
            if (out.length >= maxEntries)
                break
        }
        entries = out
    }

    function _cleanText(text) {
        var s = String(text || "").replace(/\r\n/g, "\n").replace(/\r/g, "\n")
        if (s.length > 4000)
            s = s.substring(0, 4000) + "\n…"
        return s
    }

    function _mimeFor(entry) {
        var m = /\b(png|jpe?g|webp|gif|bmp)\b/i.exec(String(entry.preview || ""))
        if (!m)
            return ""
        var f = m[1].toLowerCase()
        if (f === "jpg" || f === "jpeg")
            return "image/jpeg"
        if (f === "png")
            return "image/png"
        if (f === "webp")
            return "image/webp"
        if (f === "gif")
            return "image/gif"
        if (f === "bmp")
            return "image/bmp"
        return ""
    }

    // ------------------------------------------------------------
    // Kopyalama
    // ------------------------------------------------------------
    function copyEntry(entry) {
        if (!entry || !/^[0-9]+$/.test(String(entry.id)))
            return
        _copyTarget = entry
        var pipeline = "cliphist decode " + entry.id + " | wl-copy"
        if (entry.kind === "image") {
            var mime = _mimeFor(entry)
            if (mime !== "")
                pipeline = "cliphist decode " + entry.id + " | wl-copy --type " + mime
        }
        copyProc.command = ["sh", "-c", pipeline]
        copyProc.running = true
    }

    // ------------------------------------------------------------
    // Seçili öğe önizlemesi (metin tam içerik, görsel dosyaya çöz)
    // Aynı anda tek süreç çalışır; hızlı seçimlerde son istek kuyruğa girer.
    // ------------------------------------------------------------
    function previewEntry(entry) {
        if (!entry) {
            previewId = ""
            previewKind = ""
            previewText = ""
            previewImage = ""
            previewColor = "transparent"
            previewLoading = false
            return
        }

        if (previewId === entry.id && previewKind === entry.kind) {
            // Aynı öğe: görsel zaten çözüldüyse tekrar iş yapma.
            if (entry.kind !== "image" || previewImage !== "" || previewLoading)
                return
        }

        previewId = entry.id
        previewKind = entry.kind
        previewText = ""
        previewImage = ""
        previewColor = entry.kind === "color" ? entry.color : "transparent"
        previewLoading = false

        if (entry.kind === "image") {
            if (_imageReady[entry.id]) {
                previewImage = "file://" + cacheDir + "/" + entry.id
                return
            }
            previewLoading = true
            if (imageProc.running) {
                _pendingImageId = entry.id
            } else {
                _startImage(entry.id)
            }
        } else if (entry.kind === "text") {
            if (_textCache[entry.id] !== undefined) {
                previewText = _textCache[entry.id]
                return
            }
            previewLoading = true
            if (textProc.running) {
                _pendingTextId = entry.id
            } else {
                _startText(entry.id)
            }
        }
    }

    function _startImage(id) {
        _imageTargetId = id
        imageProc.command = ["sh", "-c",
            "mkdir -p " + cacheDir + " && cliphist decode " + id +
            " > " + cacheDir + "/" + id]
        imageProc.running = true
    }

    function _startText(id) {
        _textTargetId = id
        // Tam metin önizlemesi için ilk 6 KB yeterli.
        textProc.command = ["sh", "-c",
            "cliphist decode " + id + " 2>/dev/null | head -c 6000"]
        textProc.running = true
    }

    // ------------------------------------------------------------
    // Süreçler
    // ------------------------------------------------------------
    Process {
        id: listProc
        running: false

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root._parseList(this.text)
        }

        onExited: function(code) {
            root.loading = false
            if (code !== 0)
                root.lastError = "Pano geçmişi okunamadı"
        }
    }

    Process {
        id: copyProc
        running: false

        onExited: function(code) {
            if (code === 0) {
                root.copied()
            } else {
                root.copyFailed("Panoya kopyalanamadı")
            }
            root._copyTarget = null
        }
    }

    Process {
        id: imageProc
        running: false

        onExited: function(code) {
            var target = root._imageTargetId
            if (code === 0)
                root._imageReady[target] = true
            if (target === root.previewId) {
                if (code === 0) {
                    root.previewImage = "file://" + root.cacheDir + "/" + target
                } else {
                    root.previewText = "Görsel önizlemesi açılamadı"
                }
                root.previewLoading = false
            }
            if (root._pendingImageId !== "") {
                var next = root._pendingImageId
                root._pendingImageId = ""
                root._startImage(next)
            }
        }
    }

    Process {
        id: textProc
        running: false

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var target = root._textTargetId
                if (target === "")
                    return
                var t = root._cleanText(this.text)
                root._textCache[target] = t
                if (target === root.previewId) {
                    root.previewText = t
                    root.previewLoading = false
                }
            }
        }

        onExited: function(code) {
            if (root._textTargetId === root.previewId && code !== 0)
                root.previewLoading = false
            if (root._pendingTextId !== "") {
                var next = root._pendingTextId
                root._pendingTextId = ""
                root._startText(next)
            }
        }
    }
}
