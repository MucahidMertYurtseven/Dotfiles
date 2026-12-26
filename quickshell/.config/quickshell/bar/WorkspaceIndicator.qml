// ============================================================
// BAR ÇALIŞMA ALANI GÖSTERGESİ — Hyprland workspace'leri
// Her bar yalnızca kendi monitörünün workspace'lerini gösterir.
// ============================================================
import Quickshell
import Quickshell.Hyprland
import QtQuick

Rectangle {
    id: root
    property Item theme: null
    property var monitor: null

    readonly property var workspaces: {
        if (!monitor) return []
        var all = Hyprland.workspaces.values
        var out = []
        for (var i = 0; i < all.length; i++) {
            var w = all[i]
            if (w.monitor && w.monitor.name === monitor.name)
                out.push(w)
        }
        out.sort(function(a, b) { return a.id - b.id })
        return out
    }

    height: 32
    width: wsRow.width + 20
    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
    color: "#000000"
    radius: height / 2
    border.color: "#2a2a2e"
    border.width: 1
    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

    Row {
        id: wsRow
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: root.workspaces

            Item {
                id: wsItem
                required property var modelData
                property var ws: modelData
                property bool isActive: ws ? ws.active : false
                property bool isUrgent: ws ? ws.urgent : false
                // Görsel nokta aynı kalır; tıklama alanı kapsül yüksekliğinin
                // tamamı ve noktanın iki yanındaki boşluğu kapsar.
                width: wsDot.width + 8
                height: 32

                Rectangle {
                    id: wsDot
                    anchors.centerIn: parent
                    width: wsItem.isActive ? 28 : 10
                    height: 10
                    radius: 5
                    color: wsItem.isUrgent
                        ? (theme ? theme.warn : "#E6E6E6")
                        : wsItem.isActive
                            ? (theme ? theme.accentBright : "#ffffff")
                            : (wsMouse.containsMouse ? "#35353B" : (theme ? theme.hover : "#1C1C1E"))

                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 200 } }
                }

                MouseArea {
                    id: wsMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: {
                        if (!wsItem.ws) return
                        // Hyprland 0.57 Lua dispatcher klasik "workspace N"
                        // metnini kabul etmiyor; Lua focus dispatcher'ını kullan.
                        Hyprland.dispatch("hl.dsp.focus({workspace=" + wsItem.ws.id + "})")
                    }
                }
            }
        }
    }
}
