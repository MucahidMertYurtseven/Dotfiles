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

    property real _pendingInternal: -1
    property real _pendingExternal: -1
    property bool _internalDirty: false
    property bool _externalDirty: false

    function brightnessIconName(v) {
        var n = Math.max(0, Math.min(1, v || 0))
        if (n <= 0.33) return "brightness_low.svg"
        if (n <= 0.66) return "brightness_medium.svg"
        return "brightness_high.svg"
    }

    function _clamp(v) { return Math.max(0.01, Math.min(1, v)) }

    function setValue(v) {
        var n = _clamp(v)
        value = n
        _pendingInternal = n
        _internalDirty = true
        if (!internalTimer.running)
            internalTimer.start()
    }

    function setExternal(v) {
        var n = _clamp(v)
        externalValue = n
        _pendingExternal = n
        _externalDirty = true
        if (!externalTimer.running)
            externalTimer.start()
    }

    function setBoth(v) {
        var n = _clamp(v)
        value = n
        externalValue = n
        _pendingInternal = n
        _pendingExternal = n
        _internalDirty = true
        _externalDirty = true
        if (!internalTimer.running)
            internalTimer.start()
        if (!externalTimer.running)
            externalTimer.start()
    }

    function flushValue() {
        internalTimer.stop()
        if (_pendingInternal >= 0) {
            core.send("brightness_set", { value: _pendingInternal })
            _pendingInternal = -1
            _internalDirty = false
        }
    }

    function flushExternal() {
        externalTimer.stop()
        if (_pendingExternal >= 0) {
            core.send("brightness_external_set", { value: _pendingExternal })
            _pendingExternal = -1
            _externalDirty = false
        }
    }

    function flushBoth() {
        flushValue()
        flushExternal()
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

    Timer {
        id: internalTimer
        interval: 50
        repeat: true
        running: false
        onTriggered: {
            if (!root._internalDirty) {
                internalTimer.stop()
                return
            }
            root._internalDirty = false
            core.send("brightness_set", { value: root._pendingInternal })
        }
    }

    Timer {
        id: externalTimer
        interval: 150
        repeat: true
        running: false
        onTriggered: {
            if (!root._externalDirty) {
                externalTimer.stop()
                return
            }
            root._externalDirty = false
            core.send("brightness_external_set", { value: root._pendingExternal })
        }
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
