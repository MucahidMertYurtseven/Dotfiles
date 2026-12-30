// ============================================================
// AYARLAR SERVİSİ (Singleton) — qs-core hub "settings" konusu
// settings.json içindeki paylaşılabilir tercihleri (bar.*) canlı
// olarak Quickshell bileşenlerine taşır. qs-core yoksa Bento
// varsayılanları geçerlidir.
// ============================================================
pragma Singleton
import QtQuick
import qs.components

Item {
    id: root
    visible: false

    property bool loaded: false
    property var settings: ({})
    property var modules: ({
        workspaces: true,
        sysmon: true,
        right_capsule: true,
        media: true,
        weather: true,
        clock: true,
        notifications: true
    })
    readonly property bool leftBarEnabled: modules.workspaces !== false || modules.sysmon !== false
    readonly property bool rightBarEnabled: modules.right_capsule !== false
    readonly property bool islandFaceEnabled: modules.clock !== false
        || modules.media !== false || modules.weather !== false
    readonly property bool mediaEnabled: modules.media !== false
    property int sysmonIntervalAc: 2
    property int sysmonIntervalBattery: 5
    property bool lyricsEnabled: true

    function _clampInt(v, fallback) {
        var n = Number(v)
        if (!isFinite(n) || n < 1 || n > 60) return fallback
        return Math.round(n)
    }

    function applySettings(data) {
        if (!data || typeof data !== "object" || !data.settings) return
        var s = data.settings
        var b = s.bar || {}
        var m = b.modules || {}
        modules = {
            workspaces: m.workspaces !== false,
            sysmon: m.sysmon !== false,
            right_capsule: m.right_capsule !== false,
            media: m.media !== false,
            weather: m.weather !== false,
            clock: m.clock !== false,
            notifications: m.notifications !== false
        }
        sysmonIntervalAc = _clampInt(b.sysmon_interval_ac, 2)
        sysmonIntervalBattery = _clampInt(b.sysmon_interval_battery, 5)
        lyricsEnabled = b.lyrics !== false
        settings = s
        loaded = true
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic === "settings") root.applySettings(data)
        }
    }
}
