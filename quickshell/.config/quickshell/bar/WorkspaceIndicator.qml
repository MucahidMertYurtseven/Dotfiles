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
    width: wsRow.width + 24
    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
    color: theme ? theme.bgBar : "#7f102935"
    radius: 14
    border.color: theme ? theme.border : "#66376075"
    border.width: 1
    Behavior on color { ColorAnimation { duration: 250; easing.type: Easing.OutCubic } }

    Row {
        id: wsRow
        anchors.centerIn: parent
        spacing: 10

        Repeater {
            model: root.workspaces

            Rectangle {
                id: wsDot
                required property var modelData
                property var ws: modelData
                property bool isActive: ws ? ws.active : false
                property bool isUrgent: ws ? ws.urgent : false
                property bool isOccupied: {
                    if (!ws) return false
                    if (ws.lastIpcObject && ws.lastIpcObject.windows !== undefined)
                        return ws.lastIpcObject.windows > 0
                    if (ws.toplevels && ws.toplevels.values !== undefined)
                        return ws.toplevels.values.length > 0
                    return false
                }

                width: isActive ? 28 : 10
                height: 10
                radius: 5
                color: isUrgent
                    ? (theme ? theme.warn : "#d09caa")
                    : isActive
                        ? (theme ? theme.active : "#a6cadd")
                        : isOccupied
                            ? (theme ? theme.textMuted : "#9a9a9a")
                            : "transparent"

                // Boş workspace: içi boş halka (dolu/aktif ile karışmaz)
                border.width: (!isActive && !isOccupied) ? 1 : 0
                border.color: theme ? Qt.rgba(1, 1, 1, 0.28) : "#5a5a5a"

                Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 200 } }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: if (wsDot.ws) wsDot.ws.activate()
                }
            }
        }
    }
}
