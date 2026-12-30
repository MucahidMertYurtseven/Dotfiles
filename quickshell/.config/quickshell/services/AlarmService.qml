// ============================================================
// ALARM SERVİSİ (Singleton)
// qs-core `alarm` konusunu dinler; aynı anda gelen alarmları sıraya alır.
// Alarm overlay'i `current` dolu olduğunda görünür.
// ============================================================
pragma Singleton
import QtQuick
import qs.components

Item {
    id: root
    visible: false

    property var current: null
    property var queue: []

    readonly property bool hasAlarm: current !== null

    function _repeatLabel(rep, days) {
        if (rep === "daily") return "Her gün"
        if (rep === "weekly") {
            var wdNames = ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]
            var wdOut = []
            var wdArr = Array.isArray(days) ? days : []
            for (var wi = 0; wi < wdArr.length; wi++) {
                var wIdx = Number(wdArr[wi])
                if (wIdx >= 0 && wIdx < 7) wdOut.push(wdNames[wIdx])
            }
            if (wdOut.length > 0) return wdOut.join(", ")
            return "Her hafta"
        }
        if (rep === "monthly") return "Her ay"
        if (rep === "days") {
            var names = ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]
            var out = []
            var arr = Array.isArray(days) ? days : []
            for (var i = 0; i < arr.length; i++) {
                var idx = Number(arr[i])
                if (idx >= 0 && idx < 7) out.push(names[idx])
            }
            return out.length > 0 ? out.join(", ") : "Belirli günler"
        }
        return ""
    }

    function _describe(item) {
        if (!item) return ""
        var when = item.allDay ? "Tüm gün" : (item.time !== "" ? item.time : "—")
        if (item.kind === "end") return "Sona erdi · " + when
        if (item.kind === "start") return "Başlıyor · " + when
        var rep = root._repeatLabel(item.repeat, item.days)
        return "Alarm · " + when + (rep !== "" ? " · " + rep : "")
    }

    function _makeItem(data) {
        var item = {
            id: Number(data.id || 0),
            occurrence: String(data.occurrence || ""),
            kind: String(data.kind || "alarm"),
            title: String(data.title || "Alarm"),
            time: String(data.time || ""),
            allDay: !!data.allDay,
            repeat: String(data.repeat || "none"),
            days: Array.isArray(data.days) ? data.days.slice() : [],
            monthDay: Number(data.monthDay || 0),
            snoozeMinutes: data.snoozeMinutes === undefined ? 9 : Number(data.snoozeMinutes),
            snoozed: !!data.snoozed
        }
        item.description = root._describe(item)
        return item
    }

    function _ingest(data) {
        if (!data) return
        // Hub son yayını önbelleğe alır; Quickshell yeniden başlarsa eski
        // alarmı tekrar göstermemek için eski zaman damgalı yayınları yok say.
        var fired = Number(data.firedAt || 0)
        if (fired > 0 && Math.abs(Date.now() / 1000 - fired) > 120) return
        var item = root._makeItem(data)
        if (root.current && root.current.id === item.id
                && root.current.occurrence === item.occurrence
                && root.current.kind === item.kind)
            return
        for (var i = 0; i < root.queue.length; i++) {
            var q = root.queue[i]
            if (q.id === item.id && q.occurrence === item.occurrence && q.kind === item.kind)
                return
        }
        if (root.current === null) {
            root.current = item
        } else {
            root.queue = root.queue.concat([item])
        }
    }

    function dismiss() {
        if (!root.current) return
        if (root.queue.length > 0) {
            // Kuyrukta alarm varsa ada kapanıp açılmasın; içerik yerinde
            // bir sonraki alarmla güncellenir.
            var q = root.queue.slice()
            root.current = q.shift()
            root.queue = q
        } else {
            root.current = null
        }
    }

    function snooze(minutes) {
        if (!root.current) return
        var m = (minutes === undefined || minutes === null)
            ? Number(root.current.snoozeMinutes) : Number(minutes)
        if (!(m > 0)) return
        core.send("calendar_snooze", {
            id: root.current.id,
            occurrence: root.current.occurrence,
            kind: root.current.kind,
            minutes: m
        })
        root.dismiss()
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic !== "alarm" || !data) return
            root._ingest(data)
        }
    }
}
