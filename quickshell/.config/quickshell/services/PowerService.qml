// ============================================================
// GÜÇ SERVİSİ (Singleton) — güç profili, uyku zamanlayıcısı,
// pil sağlığı ve şarj sınırı.
// ============================================================
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

Item {
    id: root
    visible: false

    // Güç profili
    property string mode: "Balanced"
    readonly property var modes: ["Performance", "Balanced", "Power Saver"]

    // Uyku zamanlayıcısı (dakika, 0 = kapalı)
    property int sleepMinutes: 10
    readonly property var sleepOptions: [5, 10, 15, 30, 60, 0]

    // Pil / şarj
    readonly property var battery: UPower.displayDevice
    property real batteryHealth: -1
    readonly property real health: batteryHealth
    property bool chargeLimitEnabled: false
    property bool chargeLimitSupported: true
    property int chargeThreshold: 80
    property bool chargeThresholdKnown: false

    // Pil, eşiğe ulaşıp şarj kesildi mi? (ikon ve UI bunu kullanır)
    readonly property bool chargeLimitReached: {
        if (!battery || !battery.ready) return false
        if (chargeThreshold >= 100) return false
        var pct = Math.round((battery.percentage || 0) * 100)
        return pct >= chargeThreshold - 1 && battery.state !== 1
    }

    function _batteryPath() {
        return "/org/freedesktop/UPower/devices/battery_BAT0"
    }

    function refresh() { getProc.running = true }

    function setMode(m) {
        mode = m
        var arg = m.toLowerCase().replace(" ", "-")
        setProc.command = ["powerprofilesctl", "set", arg]
        setProc.running = true
    }

    function setSleepMinutes(m) {
        var n = parseInt(m)
        if (isNaN(n) || n < 0) n = 0
        sleepMinutes = n
        Quickshell.execDetached([
            "/bin/sh",
            Quickshell.shellDir + "/scripts/set_idle.sh",
            String(n)
        ])
    }

    function suspend() {
        Quickshell.execDetached(["systemctl", "suspend"])
    }

    function setChargeLimit(on) {
        chargeLimitEnabled = !!on
        chargeSet.command = [
            "busctl", "--system", "call",
            "org.freedesktop.UPower", root._batteryPath(),
            "org.freedesktop.UPower.Device",
            "EnableChargeThreshold", "b", on ? "true" : "false"
        ]
        chargeSet.running = true
    }

    function toggleChargeLimit() {
        setChargeLimit(!chargeLimitEnabled)
    }

    // Mevcut güç modunu oku
    Process {
        id: getProc
        command: ["powerprofilesctl", "get"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var m = line.trim()
                var map = {
                    "performance": "Performance",
                    "balanced": "Balanced",
                    "power-saver": "Power Saver"
                }
                mode = map[m] || m || "Balanced"
            }
        }
    }

    Process {
        id: setProc
        command: []
        running: false
    }

    // Uyku süresini diskten yükle; yoksa varsayılan 10 dk
    Process {
        id: idleLoad
        command: ["cat", (Quickshell.env("HOME") || "/home/mert") + "/.cache/quickshell/idle_minutes"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var n = parseInt(String(line).trim())
                if (!isNaN(n) && n >= 0 && n <= 240)
                    root.sleepMinutes = n
            }
        }
        onExited: root.setSleepMinutes(root.sleepMinutes)
    }

    // Şarj sınırı durumunu oku
    Process {
        id: chargeCheck
        command: [
            "busctl", "--system", "get-property",
            "org.freedesktop.UPower", root._batteryPath(),
            "org.freedesktop.UPower.Device", "ChargeThresholdEnabled"
        ]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var t = String(line)
                if (t.indexOf("true") >= 0) {
                    root.chargeLimitEnabled = true
                    root.chargeLimitSupported = true
                } else if (t.indexOf("false") >= 0) {
                    root.chargeLimitEnabled = false
                    root.chargeLimitSupported = true
                }
            }
        }
    }

    // Şarj kesme eşiğini sysfs'ten oku (ThinkPad: BAT0)
    Process {
        id: thresholdRead
        command: ["cat", "/sys/class/power_supply/BAT0/charge_control_end_threshold"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var n = parseInt(String(line).trim())
                if (!isNaN(n) && n > 0 && n <= 100) {
                    root.chargeThreshold = n
                    root.chargeThresholdKnown = true
                }
            }
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: thresholdRead.running = true
    }

    // Pil sağlığı (UPower Capacity)
    Process {
        id: healthCheck
        command: [
            "busctl", "--system", "get-property",
            "org.freedesktop.UPower", root._batteryPath(),
            "org.freedesktop.UPower.Device", "Capacity"
        ]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var m = String(line).match(/([0-9]+(?:\.[0-9]+)?)/)
                if (m) root.batteryHealth = parseFloat(m[1])
            }
        }
    }

    Timer {
        interval: 300000
        running: true
        repeat: true
        onTriggered: healthCheck.running = true
    }

    Process {
        id: chargeSet
        command: []
        running: false
        onExited: { chargeCheck.running = true }
    }
}
