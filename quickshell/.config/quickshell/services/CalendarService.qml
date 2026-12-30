// ============================================================
// TAKVİM SERVİSİ (Singleton) — qs-core calendar
// Etkinlik store'u Rust'ta; UI aynı eventsFor/add/remove API'sini kullanır.
// ============================================================
pragma Singleton
import QtQuick
import qs.components

Item {
    id: root
    visible: false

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

    function _occursOn(ev, d) {
        var base = _dateOfKey(ev.date)
        if (!base) return false
        var day = new Date(d.getFullYear(), d.getMonth(), d.getDate())
        if (day < base) return false
        var rep = String(ev.repeat || "none")
        if (rep === "daily") return true
        if (rep === "weekly") {
            var idx = (day.getDay() + 6) % 7
            if (Array.isArray(ev.days) && ev.days.length > 0)
                return ev.days.indexOf(idx) >= 0
            return day.getDay() === base.getDay()
        }
        if (rep === "monthly") {
            var md = ev.monthDay > 0 ? Number(ev.monthDay) : base.getDate()
            return day.getDate() === md
        }
        if (rep === "days") {
            var idx2 = (day.getDay() + 6) % 7
            return (ev.days || []).indexOf(idx2) >= 0
        }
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
        var notifyEnd = o.notifyEnd === undefined ? true : !!o.notifyEnd
        var rep = String(o.repeat || "none")
        if (["none", "daily", "weekly", "monthly"].indexOf(rep) < 0) rep = "none"
        var list = events.slice()
        list.push({
            id: Date.now(),
            kind: "event",
            date: _key(date),
            time: tm,
            endTime: et,
            allDay: allDay,
            repeat: rep,
            alarm: alarm,
            title: t,
            reminded: false,
            lastReminded: "",
            notifyEnd: notifyEnd,
            endNotified: false,
            lastEndNotified: "",
            remindBefore: alarm ? Math.max(0, parseInt(remindBefore) || 0) : 0,
            color: color || "#D9D9D9",
            snoozeUntil: 0,
            snoozeKey: "",
            snoozeIsEnd: false,
            days: Array.isArray(o.days) ? o.days.slice() : [],
            monthDay: Math.max(0, Math.min(31, parseInt(o.monthDay) || 0)),
            snoozeMinutes: o.snoozeMinutes === undefined ? 9
                : Math.max(0, Math.min(180, parseInt(o.snoozeMinutes) || 0))
        })
        events = list
        _save()
    }

    // Bitişi olmayan bağımsız alarm/hatırlatıcı. Scheduler `kind:"alarm"`
    // kaydını seçilen gün/saatte tetikler; bitiş bildirimi yoktur.
    function addAlarm(date, time, title, repeat, color, days, monthDay, snoozeMinutes) {
        var t = String(title || "").trim()
        if (t === "") return
        var tm = _normTime(time)
        var rep = String(repeat || "none")
        if (["none", "daily", "weekly", "monthly", "days"].indexOf(rep) < 0) rep = "none"
        var dayList = ((rep === "weekly" || rep === "days") && Array.isArray(days)) ? days.slice() : []
        var md = (rep === "monthly") ? Math.max(1, Math.min(31, parseInt(monthDay) || date.getDate())) : 0
        var sn = snoozeMinutes === undefined ? 9 : Math.max(0, Math.min(180, parseInt(snoozeMinutes) || 0))
        var list = events.slice()
        list.push({
            id: Date.now(),
            kind: "alarm",
            date: _key(date),
            time: tm,
            endTime: "",
            allDay: false,
            repeat: rep,
            alarm: true,
            title: t,
            reminded: false,
            lastReminded: "",
            notifyEnd: false,
            endNotified: false,
            lastEndNotified: "",
            remindBefore: 0,
            color: color || "#E6E6E6",
            snoozeUntil: 0,
            snoozeKey: "",
            snoozeIsEnd: false,
            days: dayList,
            monthDay: md,
            snoozeMinutes: sn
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

    function _save() {
        core.send("calendar_set", { events: root.events })
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic !== "calendar" || !data) return
            if (data.events !== undefined)
                root.events = data.events
        }
    }
}
