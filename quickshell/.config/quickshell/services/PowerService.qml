// ============================================================
// GÜÇ SERVİSİ (Singleton) — qs-core power
// UPower/PPD Rust tarafında dinlenir; UI property adları korunur.
// ============================================================
pragma Singleton
import QtQuick
import Quickshell.Services.UPower
import qs.components

Item {
    id: root
    visible: false

    property string mode: "Balanced"
    property string optimisticMode: ""
    readonly property string displayMode: optimisticMode !== "" ? optimisticMode : mode
    readonly property var modes: ["Performance", "Balanced", "Power Saver"]
    readonly property var profileOrder: ["Power Saver", "Balanced", "Performance"]
    property int sleepMinutes: 10
    readonly property var sleepOptions: [5, 10, 15, 30, 60, 0]

    readonly property string modeLabel: displayMode === "Power Saver"
        ? "Tasarruf"
        : displayMode === "Performance" ? "Performans" : "Dengeli"
    readonly property string modeIcon: displayMode === "Power Saver"
        ? "eco-symbolic.svg"
        : displayMode === "Performance" ? "bolt-symbolic.svg" : "balance-symbolic.svg"

    function profileLabel(m) {
        switch (m) {
            case "Power Saver": return "Tasarruf"
            case "Performance": return "Performans"
            case "Balanced": return "Dengeli"
            default: return m || "Dengeli"
        }
    }

    function nextMode() {
        var i = profileOrder.indexOf(displayMode)
        if (i < 0) i = 1
        return profileOrder[(i + 1) % profileOrder.length]
    }

    readonly property var battery: UPower.displayDevice
    readonly property string batteryPercentText: "%" + Math.round((battery?.percentage || 0) * 100)
    property real batteryHealth: -1
    readonly property real health: batteryHealth
    property bool chargeLimitEnabled: false
    property bool chargeLimitSupported: true
    property int chargeThreshold: 80
    property bool chargeThresholdKnown: false
    property string chargeLimitError: ""
    property bool onBatteryPower: false
    property bool autoBatterySaver: true

    readonly property bool chargeLimitReached: {
        if (!battery || !battery.ready) return false
        if (chargeThreshold >= 100 || !chargeLimitEnabled) return false
        var pct = Math.round((battery.percentage || 0) * 100)
        return pct >= chargeThreshold - 1 && battery.state !== 1
    }

    readonly property string batteryIcon: {
        var p = Math.round((battery?.percentage || 0) * 100)
        if (chargeLimitReached) return "battery-limit-symbolic.svg"
        if (onBatteryPower === false) return "battery-android-frame-charging.svg"
        if (p > 90) return "battery-android-frame-full.svg"
        if (p > 50) return "battery-android-frame-5.svg"
        if (p > 20) return "battery-android-frame-3.svg"
        return "battery-android-frame-2.svg"
    }

    function setMode(m) {
        if (!m) return
        optimisticMode = m
        optimisticTimer.restart()
        core.send("power_profile_set", { profile: m })
    }

    function setSleepMinutes(m) {
        var n = parseInt(m)
        if (isNaN(n) || n < 0) n = 0
        sleepMinutes = n
        core.send("idle_set", { minutes: n })
    }

    function suspend() {
        core.send("suspend", {})
    }

    function setChargeLimit(on) {
        chargeLimitEnabled = !!on
        core.send("charge_limit_set", { on: !!on })
    }

    function toggleChargeLimit() {
        setChargeLimit(!chargeLimitEnabled)
    }

    function refresh() {
        core.send("power_refresh", {})
    }

    function setAutoBatterySaver(on) {
        autoBatterySaver = !!on
        core.send("auto_battery_set", { enabled: !!on })
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic !== "power" || !data) return
            if (data.mode !== undefined) {
                root.mode = data.mode
                if (root.optimisticMode !== "" && data.mode === root.optimisticMode) {
                    root.optimisticMode = ""
                    optimisticTimer.stop()
                }
            }
            if (data.batteryHealth !== undefined && data.batteryHealth > 0)
                root.batteryHealth = data.batteryHealth
            if (data.chargeLimitEnabled !== undefined)
                root.chargeLimitEnabled = data.chargeLimitEnabled
            if (data.chargeLimitSupported !== undefined)
                root.chargeLimitSupported = data.chargeLimitSupported
            if (data.chargeThreshold !== undefined)
                root.chargeThreshold = data.chargeThreshold
            if (data.chargeThresholdKnown !== undefined)
                root.chargeThresholdKnown = data.chargeThresholdKnown
            if (data.sleepMinutes !== undefined)
                root.sleepMinutes = data.sleepMinutes
            if (data.onBattery !== undefined) root.onBatteryPower = data.onBattery
            if (data.autoBatterySaver !== undefined) root.autoBatterySaver = data.autoBatterySaver
            root.chargeLimitError = data.error !== undefined ? String(data.error) : ""
        }
    }

    Timer {
        id: optimisticTimer
        interval: 2000
        repeat: false
        onTriggered: root.optimisticMode = ""
    }

    Timer {
        interval: 6000
        running: root.chargeLimitError.length > 0
        repeat: false
        onTriggered: root.chargeLimitError = ""
    }
}
