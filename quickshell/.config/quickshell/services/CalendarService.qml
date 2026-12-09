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

    function _dateOfKey(k) {
        var p = String(k || "").split("-")
        if (p.length !== 3) return null
        return new Date(parseInt(p[0]), parseInt(p[1]) - 1, parseInt(p[2]))
    }

    function _normTime(s) {
        var m = /^(\d{1,2}):(\d{2})$/.exec(String(s || "").trim())
        if (!m) return "12:00"
        var h = Math.max(0, Math.min(23, parseInt(m[1])))
        var mi = Math.max(0, Math.min(59, parseInt(m[2])))
        return String(h).padStart(2, "0") + ":" + String(mi).padStart(2, "0")
    }

    function _plusHour(tm) {
        var m = /^(\d{1,2}):(\d{2})$/.exec(String(tm || "12:00"))
        var h = m ? parseInt(m[1]) : 12
        return String((h + 1) % 24).padStart(2, "0") + ":" + (m ? m[2] : "00")
    }

    // Etkinlik seçilen güne denk geliyor mu? (tekrar kuralları dahil)
    function _occursOn(ev, d) {
        var base = _dateOfKey(ev.date)
        if (!base) return false
        var day = new Date(d.getFullYear(), d.getMonth(), d.getDate())
        if (day < base) return false
        var rep = String(ev.repeat || "none")
        if (rep === "daily") return true
        if (rep === "weekly") return day.getDay() === base.getDay()
        if (rep === "monthly") return day.getDate() === base.getDate()
        return _key(day) === _key(base)
    }

    function eventsFor(date) {
        var out = []
        for (var i = 0; i < events.length; i++) {
            if (_occursOn(events[i], date))
                out.push(events[i])
        }
        out.sort(function(a, b) {
            if ((!!a.allDay) !== (!!b.allDay)) return a.allDay ? -1 : 1
            return String(a.time).localeCompare(String(b.time))
        })
        return out
    }

    function addEvent(date, time, title, remindBefore, color, opts) {
        var t = String(title || "").trim()
        if (t === "") return
        var o = opts || {}
        var allDay = !!o.allDay
        var tm = allDay ? "00:00" : _normTime(time)
        var et = allDay ? "23:59" : _normTime(o.endTime || _plusHour(tm))
        var alarm = o.alarm === undefined ? true : !!o.alarm
        var rep = String(o.repeat || "none")
        if (["none", "daily", "weekly", "monthly"].indexOf(rep) < 0) rep = "none"
        var list = events.slice()
        list.push({
            id: Date.now(),
            date: _key(date),
            time: tm,
            endTime: et,
            allDay: allDay,
            repeat: rep,
            alarm: alarm,
            title: t,
            reminded: false,
            lastReminded: "",
            remindBefore: alarm ? Math.max(0, parseInt(remindBefore) || 0) : 0,
            color: color || "#D9D9D9"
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

    function updateEvent(id, patch) {
        var list = events.slice()
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === id) {
                list[i] = Object.assign({}, list[i], patch || {})
                break
            }
        }
        events = list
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
            var todayKey = _key(now)
            var changed = false
            var list = events.slice()
            for (var i = 0; i < list.length; i++) {
                var ev = list[i]
                if (ev.alarm === false) continue
                var rep = String(ev.repeat || "none")
                if (rep === "none") {
                    if (ev.reminded) continue
                } else if (ev.lastReminded === todayKey) {
                    continue
                }
                if (!_occursOn(ev, now)) continue
                var tp = String(ev.allDay ? "09:00" : ev.time).split(":")
                if (tp.length !== 2) continue
                var d = new Date(now.getFullYear(), now.getMonth(), now.getDate(),
                                parseInt(tp[0]) || 0, parseInt(tp[1]) || 0)
                var lead = parseInt(ev.remindBefore) || 0
                var notifyAt = d.getTime() - lead * 60000
                if (nowMs >= notifyAt && nowMs - notifyAt < 3600000) {
                    var body = (ev.allDay ? "Tüm gün" : ev.time)
                        + (lead > 0 ? " · " + lead + " dk önce" : " · şimdi")
                    Quickshell.execDetached(["notify-send", "-a", "Takvim", "-u", "normal", ev.title, body])
                    list[i] = Object.assign({}, ev, {
                        reminded: true,
                        lastReminded: todayKey
                    })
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
