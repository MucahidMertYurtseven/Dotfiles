// ============================================================
// PARLAKLIK SERVİSİ (Singleton) — qs-core brightness
// sysfs/inotify Rust tarafında; burada yalnızca state + komut.
// ============================================================
pragma Singleton
import QtQuick
import qs.components

Item {
    id: root
    visible: false

    property real value: 0
    property string deviceName: "Parlaklık"
    property var devices: []

    property real externalValue: 0
    property bool externalAvailable: false
    property bool externalToolAvailable: true
    property string externalName: "Harici Monitör"

    readonly property bool hasExternal: externalAvailable

    function _clamp(v) { return Math.max(0.01, Math.min(1, v)) }

    function setValue(v) {
        var n = _clamp(v)
        value = n
        core.send("brightness_set", { value: n })
    }

    function setExternal(v) {
        var n = _clamp(v)
        externalValue = n
        core.send("brightness_external_set", { value: n })
    }

    function setBoth(v) {
        var n = _clamp(v)
        value = n
        externalValue = n
        core.send("brightness_set", { value: n, external: externalAvailable, both: true })
    }

    function step(delta) {
        var n = _clamp(value + delta)
        value = n
        core.send("brightness_step", { delta: delta })
    }

    function refresh() {
        core.send("brightness_refresh", {})
    }

    function detectExternal() {
        core.send("brightness_external_detect", {})
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic !== "brightness" || !data) return
            if (data.value !== undefined) root.value = data.value
            if (data.device !== undefined) root.deviceName = data.device
            if (data.devices !== undefined) root.devices = data.devices
            if (data.externalValue !== undefined) root.externalValue = data.externalValue
            if (data.externalAvailable !== undefined) root.externalAvailable = data.externalAvailable
            if (data.externalToolAvailable !== undefined) root.externalToolAvailable = data.externalToolAvailable
            if (data.externalName !== undefined) root.externalName = data.externalName
        }
    }
}
