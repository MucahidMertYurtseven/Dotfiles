// ============================================================
// PANO SERVİSİ (Singleton) — qs-core clipboard
// cliphist list/decode + wl-copy işlemleri Rust tarafında.
// QML yalnızca komut gönderir ve yayınlanan sonucu gösterir.
// ============================================================
pragma Singleton
import QtQuick
import qs.components

Item {
    id: root
    visible: false

    // [{ id, raw, preview, label, kind, color, mime }]
    property var entries: []
    property bool loading: false
    property string lastError: ""

    property string previewId: ""
    property string previewKind: ""
    property string previewText: ""
    property string previewImage: ""
    property color previewColor: "transparent"
    property bool previewLoading: false

    signal copied()
    signal copyFailed(string message)

    function refresh() {
        loading = true
        lastError = ""
        core.send("clipboard_refresh", {})
    }

    function copyEntry(entry) {
        if (!entry || !/^[0-9]+$/.test(String(entry.id)))
            return
        core.send("clipboard_copy", {
            id: String(entry.id),
            mime: String(entry.mime || "")
        })
    }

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

        previewId = String(entry.id)
        previewKind = entry.kind
        previewText = ""
        previewImage = ""
        previewColor = entry.kind === "color" ? entry.color : "transparent"

        if (entry.kind === "image" || entry.kind === "text") {
            previewLoading = true
            core.send("clipboard_preview", {
                id: String(entry.id),
                kind: entry.kind
            })
        } else {
            previewLoading = false
        }
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (!data) return
            if (topic === "clipboard") {
                root.entries = data.entries !== undefined ? data.entries : []
                root.loading = false
                root.lastError = data.error !== undefined ? String(data.error) : ""
                return
            }
            if (topic === "clipboardPreview") {
                if (String(data.id || "") !== root.previewId)
                    return
                if (data.error !== undefined) {
                    root.previewText = String(data.error)
                    root.previewImage = ""
                } else if (data.image !== undefined && String(data.image) !== "") {
                    root.previewImage = String(data.image)
                    root.previewText = ""
                } else {
                    root.previewText = data.text !== undefined ? String(data.text) : ""
                    root.previewImage = ""
                }
                root.previewLoading = false
                return
            }
            if (topic === "clipboardCopy") {
                if (data.ok === true)
                    root.copied()
                else
                    root.copyFailed(data.error !== undefined
                        ? String(data.error) : "Panoya kopyalanamadı")
            }
        }
    }
}
