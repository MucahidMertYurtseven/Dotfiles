// ============================================================
// TAKVİM SERVİSİ (Singleton) — yerel etkinlikler ve hatırlatıcılar
// Veri: ~/.local/share/quickshell/events.json
// ============================================================
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    readonly property string _path: (Quickshell.env("HOME") || "/home/mert") + "/.local/share/quickshell/events.json"

    property var events: []

    function _key(d) {
        var y = d.getFullYear()
        var m = String(d.getMonth() + 1).padStart(2, "0")
        var day = String(d.getDate()).padStart(2, "0")
        return y + "-" + m + "-" + day
    }

    function _todayKey() { return _key(new Date()) }

    function eventsFor(date) {
        var k = _key(date)
        var out = []
        for (var i = 0; i < events.length; i++) {
            if (events[i].date === k)
                out.push(events[i])
        }
        out.sort(function(a, b) { return String(a.time).localeCompare(String(b.time)) })
        return out
    }

    function addEvent(date, time, title, remindBefore, color) {
        var t = String(title || "").trim()
        if (t === "") return
        var tm = String(time || "").trim()
        if (!/^\d{1,2}:\d{2}$/.test(tm)) tm = "12:00"
        var parts = tm.split(":")
        tm = String(parseInt(parts[0])).padStart(2, "0") + ":" + parts[1]
        var list = events.slice()
        list.push({
            id: Date.now(),
            date: _key(date),
            time: tm,
            title: t,
            reminded: false,
            remindBefore: Math.max(0, parseInt(remindBefore) || 0),
            color: color || "#a6cadd"
        })
        events = list
        _save()
    }

    function removeEvent(id) {
        var out = []
        for (var i = 0; i < events.length; i++)
            if (events[i].id !== id) out.push(events[i])
        events = out
        _save()
    }

    function _parse(raw) {
        try {
            var data = JSON.parse(String(raw || "[]"))
            root.events = Array.isArray(data) ? data : []
        } catch (e) {
            root.events = []
        }
    }

    function _save() {
        Quickshell.execDetached([
            "python3",
            Quickshell.shellDir + "/scripts/events_save.py",
            JSON.stringify(root.events, null, 2)
        ])
    }

    FileView {
        id: eventFile
        path: root._path
        preload: true
        watchChanges: true
        onFileChanged: reload()
        onTextChanged: root._parse(text())
        onLoadFailed: root.events = []
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            var now = new Date()
            var nowMs = now.getTime()
            var changed = false
            var list = events.slice()
            for (var i = 0; i < list.length; i++) {
                var ev = list[i]
                if (ev.reminded) continue
                var parts = String(ev.date).split("-")
                var tp = String(ev.time).split(":")
                if (parts.length !== 3 || tp.length !== 2) continue
                var d = new Date(parseInt(parts[0]), parseInt(parts[1]) - 1, parseInt(parts[2]),
                                parseInt(tp[0]), parseInt(tp[1]))
                var notifyAt = d.getTime() - (parseInt(ev.remindBefore) || 0) * 60000
                if (nowMs >= notifyAt && nowMs - notifyAt < 3600000) {
                    var lead = (parseInt(ev.remindBefore) || 0)
                    var body = ev.time + (lead > 0 ? " · " + lead + " dk önce" : " · şimdi")
                    Quickshell.execDetached(["notify-send", "-a", "Takvim", "-u", "normal", ev.title, body])
                    list[i] = Object.assign({}, ev, { reminded: true })
                    changed = true
                }
            }
            if (changed) {
                events = list
                _save()
            }
        }
    }
}
