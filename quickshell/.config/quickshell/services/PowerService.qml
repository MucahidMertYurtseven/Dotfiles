// ============================================================
// GÜÇ SERVİSİ (Singleton) — qs-core power
// UPower/PPD Rust tarafında dinlenir; UI property adları korunur.
// ============================================================
pragma Singleton
import QtQuick
import Quickshell.Services.UPower
import Quickshell.Io
import qs.components

Item {
    id: root
    visible: false

    property string mode: "Balanced"
    property string pendingMode: ""
    property string _confirmedMode: ""
    property double _confirmedAt: 0
    readonly property string displayMode: pendingMode !== "" ? pendingMode : mode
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
    readonly property real batteryPercent: Math.max(0, Math.min(1, battery?.percentage || 0))
    readonly property string batteryPercentText: "%" + Math.round((battery?.percentage || 0) * 100)
    property string batterySysStatus: ""
    readonly property bool batteryCharging: root.batterySysStatus === "Charging"
        || (battery && battery.state === 1)
    readonly property bool batteryFull: root.batterySysStatus === "Full"
        || (battery && battery.state === 4)
    readonly property bool batteryNotCharging: root.batterySysStatus === "Not charging"
        || (battery && battery.state === 5)
    readonly property bool batteryPlugged: !onBatteryPower
    readonly property string batteryStatusText: {
        if (onBatteryPower) return "Pilde"
        if (batteryCharging) return "Şarj oluyor"
        if (batteryFull) return "Prizde · Tam dolu"
        if (batteryNotCharging || (chargeLimitEnabled && chargeLimitReached))
            return "Prizde · Şarj durduruldu"
        return "Prizde"
    }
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
        if (root.batteryCharging) return "battery-android-frame-charging.svg"
        if (p > 90) return "battery-android-frame-full.svg"
        if (p > 70) return "battery-android-frame-6.svg"
        if (p > 50) return "battery-android-frame-5.svg"
        if (p > 30) return "battery-android-frame-4.svg"
        if (p > 10) return "battery-android-frame-3.svg"
        return "battery-android-frame-2.svg"
    }

    function _prettyProfile(raw) {
        if (raw === "power-saver") return "Power Saver"
        if (raw === "performance") return "Performance"
        return "Balanced"
    }

    function setMode(m) {
        if (!m) return
        pendingMode = m
        pendingTimer.restart()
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
                if (root.pendingMode !== "") {
                    if (data.mode === root.pendingMode) {
                        root.mode = data.mode
                        root._confirmedMode = data.mode
                        root._confirmedAt = Date.now()
                        root.pendingMode = ""
                        pendingTimer.stop()
                    }
                    // Eski/gecikmeli mod paketlerini yok say.
                } else if (root._confirmedMode !== ""
                           && data.mode !== root._confirmedMode
                           && Date.now() - root._confirmedAt < 2500) {
                    // Onaydan hemen sonra gelen eski paket: yok say.
                } else {
                    root.mode = data.mode
                    if (data.mode === root._confirmedMode)
                        root._confirmedMode = ""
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

    FileView {
        id: batteryStatusFile
        path: "/sys/class/power_supply/BAT0/status"
        watchChanges: true
        preload: true
        onTextChanged: root.batterySysStatus = String(text()).trim()
        onFileChanged: reload()
        Component.onCompleted: root.batterySysStatus = String(text()).trim()
    }

    Timer {
        id: pendingTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (root.pendingMode !== "") {
                root._confirmedMode = root.mode
                root._confirmedAt = Date.now()
                root.pendingMode = ""
            }
        }
    }

    Timer {
        interval: 6000
        running: root.chargeLimitError.length > 0
        repeat: false
        onTriggered: root.chargeLimitError = ""
    }
}
