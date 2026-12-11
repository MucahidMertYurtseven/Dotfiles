// ============================================================
// PARLAKLIK SERVİSİ (Singleton) — laptop + harici monitör
// Laptop: brightnessctl · Harici: ddcutil (DDC/CI)
// ============================================================
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    // Laptop
    property real value: 0
    property string deviceName: "Parlaklık"
    property var devices: []

    // Harici monitör
    property real externalValue: 0
    property bool externalAvailable: false
    property string externalName: "Harici Monitör"

    readonly property bool hasExternal: externalAvailable

    // Alt %10'luk kısım sıkıştırılır (en dibe kadar iner),
    // %10 ve üzeri ise ESKİSİ GİBİ lineerdir; normal parlaklık/canlılık değişmez.
    readonly property real lowMax: 0.1
    property int maxRaw: 30720

    function _toRawFraction(v) {
        v = Math.max(0.01, Math.min(1, v))
        if (v >= lowMax) return v
        return Math.pow(v, 3) / (lowMax * lowMax)
    }

    function _fromRawFraction(f) {
        f = Math.max(0, Math.min(1, f))
        if (f >= lowMax) return f
        return Math.pow(f * lowMax * lowMax, 1.0 / 3.0)
    }

    function setValue(v) {
        value = Math.max(0.01, Math.min(1, v))
        // Ham değere çevir; 0 yerine en az 1 bırak (ekran kapanmasın)
        var raw = Math.max(1, Math.round(_toRawFraction(value) * maxRaw))
        setProc.command = ["brightnessctl", "s", String(raw)]
        setProc.running = true
    }

    function setExternal(v) {
        externalValue = Math.max(0.01, Math.min(1, v))
        if (!externalAvailable) return
        externalSet.command = ["ddcutil", "setvcp", "10", String(Math.round(externalValue * 100))]
        externalSet.running = true
    }

    function setBoth(v) {
        setValue(v)
        if (externalAvailable) setExternal(v)
    }

    function step(delta) {
        setBoth(value + delta)
    }

    function refresh() {
        getProc.running = true
        if (externalAvailable) externalGet.running = true
    }

    // Laptop cihazlarını listele
    Process {
        id: listProc
        command: ["brightnessctl", "-l"]
        stdout: SplitParser {
            onRead: function(line) {
                var m = line.match(/Device '([^']+)' of class 'backlight'/)
                if (m) {
                    var n = m[1]
                    var exists = false
                    for (var i = 0; i < devices.length; i++) {
                        if (devices[i] === n) { exists = true; break }
                    }
                    if (!exists) devices = devices.concat([n])
                }
            }
        }
    }

    // Mevcut laptop parlaklığını oku
    Process {
        id: getProc
        command: ["brightnessctl", "-m"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var parts = line.split(",")
                if (parts.length >= 5) {
                    var cur = parseInt(parts[2]) || 0
                    var max = parseInt(parts[4]) || 0
                    if (max > 0) {
                        maxRaw = max
                        var frac = Math.max(0, Math.min(1, cur / max))
                        value = _fromRawFraction(frac)
                    }
                    if (parts[0]) deviceName = parts[0].replace(/_/g, " ")
                }
            }
        }
    }

    Process {
        id: setProc
        command: []
        // Yazma biter bitmez gerçek değeri oku (polling'i bekleme)
        onExited: getProc.running = true
    }

    // Harici monitör var mı?
    Process {
        id: ddcDetect
        command: ["sh", "-c", "command -v ddcutil >/dev/null 2>&1 || exit 1; ddcutil detect --brief 2>/dev/null | grep -q 'Display'"]
        running: true
        onExited: (exitCode, exitStatus) => {
            root.externalAvailable = (exitCode === 0)
            if (root.externalAvailable) {
                externalGet.running = true
                externalBootTimer.restart()
            }
        }
    }

    // Harici parlaklığı oku
    Process {
        id: externalGet
        command: ["sh", "-c", "ddcutil getvcp 10 --brief 2>/dev/null | tail -1"]
        running: false
        stdout: SplitParser {
            onRead: function(line) {
                var m = String(line).match(/([0-9]+)\s+([0-9]+)\s*$/)
                if (m) {
                    var cur = parseInt(m[1])
                    var max = parseInt(m[2])
                    if (max > 0) root.externalValue = Math.max(0.01, Math.min(1, cur / max))
                }
            }
        }
    }

    Process {
        id: externalSet
        command: []
        running: false
        onExited: externalRefreshTimer.restart()
    }

    Timer {
        id: externalRefreshTimer
        interval: 600
        onTriggered: if (root.externalAvailable) externalGet.running = true
    }

    Timer {
        id: externalBootTimer
        interval: 1200
        onTriggered: if (root.externalAvailable) externalGet.running = true
    }

    // 2 sn'de bir laptop değerini güncelle (yazma sonrası anında okunur)
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: refresh()
    }
}
