// ============================================================
// SİSTEM SERVİSİ (Singleton) — qs-core sysmon
// CPU/RAM/sıcaklık/uptime verileri Rust servisinden push edilir.
// ============================================================
pragma Singleton
import QtQuick
import qs.components

Item {
    id: root
    visible: false

    property real cpuLoad: 0
    property real ramUsed: 0
    property string ramUsedText: "0 GB"
    property int temp: 0
    property string uptime: "0H 0M"

    CoreClient {
        onMessage: function(topic, data) {
            if (topic !== "sysmon" || !data) return
            root.cpuLoad = data.cpu !== undefined ? data.cpu : root.cpuLoad
            root.ramUsed = data.ram !== undefined ? data.ram : root.ramUsed
            root.ramUsedText = data.ramText !== undefined ? data.ramText : root.ramUsedText
            root.temp = data.temp !== undefined ? data.temp : root.temp
            root.uptime = data.uptime !== undefined ? data.uptime : root.uptime
        }
    }
}
