// ============================================================
// TAKVİM — 640×360 Dynamic Island görünümü (Ay / Gün)
// Sağdaki etkinlik düzenleyici, 12 px boşlukla ayrı yüzen kart.
// Apple Takvim + Hatırlatıcılar karışımı, sade ve kullanışlı.
// ============================================================
import QtQuick
import QtQuick.Controls
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false

    signal closeRequested()

    readonly property string fontFamily: theme ? theme.fontFamily : "Inter"
    readonly property string icons: Quickshell.shellDir + "/bar/icons/"

    // Monokrom Bento paleti
    readonly property color surface: "#0A0A0C"
    readonly property color raised: "#131315"
    readonly property color raised2: "#1E1E20"
    readonly property color chipBg: "#121214"
    readonly property color border: "#262628"
    readonly property color borderSoft: "#1C1C1E"
    readonly property color gridColor: "#131315"
    readonly property color textMain: "#F2F2F2"
    readonly property color text2: "#9C9C9E"
    readonly property color text3: "#6E6E70"
    readonly property color timeText: "#A6A6AE"

    readonly property color monthAccent: "#FF453A"
    readonly property color accent: theme ? theme.accentBright : "#E6E6E6"
    readonly property color accentText: theme ? theme.accentText : "#DEDEDE"
    readonly property color accentFill: theme ? theme.active : "#E6E6E6"
    readonly property color onAccent: theme ? theme.activeText : "#0A0A0C"

    readonly property var monthsShort: ["OCA", "ŞUB", "MAR", "NİS", "MAY", "HAZ", "TEM", "AĞU", "EYL", "EKİ", "KAS", "ARA"]
    readonly property var monthsLong: ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]
    readonly property var weekdaysShort: ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]
    readonly property var weekdaysLong: ["Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi", "Pazar"]

    // 0 = Ay, 1 = Gün (sekme sırası: Gün solda, Ay sağda; varsayılan Gün)
    property int viewMode: 1
    property int viewFrom: 1
    property int viewCurrent: 1
    property int viewDir: 0
    property real viewProgress: 1
    property bool viewAnimating: false
    onViewModeChanged: {
        Qt.callLater(resetScroll)
        if (viewMode === viewCurrent) return
        viewFrom = viewCurrent
        viewDir = viewMode < viewCurrent ? 1 : -1
        viewCurrent = viewMode
        viewProgress = 0
        viewAnimating = true
        viewAnim.restart()
    }
    NumberAnimation {
        id: viewAnim
        target: root
        property: "viewProgress"
        from: 0; to: 1
        duration: 360
        easing.type: Easing.OutBack
        easing.overshoot: 0.25
        onFinished: {
            root.viewFrom = root.viewMode
            root.viewAnimating = false
        }
    }
    function viewX(mode) {
        if (!root.viewAnimating) return 0
        var p = root.viewProgress
        if (mode === root.viewMode) return root.viewDir * root.width * (1 - p)
        if (mode === root.viewFrom) return -root.viewDir * root.width * p
        return root.viewDir * root.width
    }
    function viewOpacity(mode) {
        if (!root.viewAnimating) return mode === root.viewMode ? 1 : 0
        var p = Math.max(0, Math.min(1, root.viewProgress))
        if (mode === root.viewMode) return 0.55 + 0.45 * p
        if (mode === root.viewFrom) return 1.0 - 0.45 * p
        return 0
    }
    function viewVisible(mode) {
        return root.viewAnimating ? (mode === root.viewMode || mode === root.viewFrom) : mode === root.viewMode
    }
    property date selectedDate: new Date()
    property date monthView: new Date(selectedDate.getFullYear(), selectedDate.getMonth(), 1)
    property var now: new Date()

    // yeni etkinlik / detay kartı
    property bool addOpen: false
    readonly property bool addPanelOpen: addOpen
    property var editingId: -1
    readonly property bool editMode: editingId >= 0
    property date editingDate: new Date()
    property string draftTitle: ""
    property string draftTime: "12:00"
    property string draftEnd: "13:00"
    property bool draftAllDay: false
    property string draftRepeat: "none"
    property int draftReminder: 15          // -1 = hatırlatıcı yok
    property bool draftNotifyEnd: true      // etkinlik bitince bildirim
    property string draftColor: "#E6E6E6"
    property bool draftAlarmOnly: false     // bitişi olmayan bağımsız alarm
    property var draftDays: []              // haftalık seçili günler (0=Pzt..6=Paz)
    property int draftMonthDay: 1           // aylık tekrar günü (1..31)
    property int draftSnoozeMinutes: 9      // alarm erteleme: 0/5/9/15
    property bool draftColorOpen: false     // etkinlik renk popover'ı
    property bool confirmingDelete: false   // silme onay kapsülü açık mı

    readonly property var repeatChoices: ["none", "daily", "weekly", "monthly"]
    readonly property var repeatLabels: ["Yok", "Her gün", "Her hafta", "Her ay"]
    readonly property var alarmChoices: [-1, 0, 15, 60]
    readonly property var alarmLabels: ["Yok", "Zamanında", "15 dk", "1 saat"]
    readonly property var snoozeOptions: [0, 5, 9, 15]
    readonly property var snoozeLabels: ["Kapalı", "5 dk", "9 dk", "15 dk"]
    readonly property var eventColors: ["#f2f2f7", "#64b5f6", "#66e095", "#ffab40", "#ff6b6b"]

    anchors.fill: parent
    clip: true

    // ---- tarih / zaman yardımcıları ------------------------------
    function pad(n) { return n < 10 ? "0" + n : "" + n }

    function dateKey(d) {
        return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate())
    }
    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear()
            && a.getMonth() === b.getMonth()
            && a.getDate() === b.getDate()
    }
    function isToday(d) { return sameDay(d, new Date()) }
    function addDays(d, n) {
        var x = new Date(d.getFullYear(), d.getMonth(), d.getDate())
        x.setDate(x.getDate() + n)
        return x
    }
    function startOfWeek(d) {
        var x = new Date(d.getFullYear(), d.getMonth(), d.getDate())
        var off = (x.getDay() + 6) % 7
        x.setDate(x.getDate() - off)
        return x
    }
    function weekDayDate(i) { return addDays(startOfWeek(selectedDate), i) }

    function timeFloat(s) {
        var p = String(s || "12:00").split(":")
        return (parseInt(p[0]) || 0) + (parseInt(p[1]) || 0) / 60
    }
    function normalizeTime(s) {
        var m = /^(\d{1,2}):(\d{2})$/.exec(String(s).trim())
        if (!m) return "12:00"
        var h = Math.max(0, Math.min(23, parseInt(m[1])))
        var mi = Math.max(0, Math.min(59, parseInt(m[2])))
        return pad(h) + ":" + pad(mi)
    }
    function plusHour(tm) {
        var t = normalizeTime(tm)
        var h = parseInt(t.split(":")[0])
        return pad((h + 1) % 24) + ":" + t.split(":")[1]
    }
    function hourOf(s) { return parseInt(normalizeTime(s).split(":")[0]) }
    function minuteOf(s) { return parseInt(normalizeTime(s).split(":")[1]) }
    function eventEnd(ev) { return ev && ev.endTime ? ev.endTime : plusHour(ev ? ev.time : "12:00") }
    function isOvernight(ev) {
        if (!ev || ev.allDay) return false
        return timeFloat(eventEnd(ev)) <= timeFloat(ev.time)
    }
    function formatDayMonth(d) { return d.getDate() + " " + monthsLong[d.getMonth()] }
    function formatDayMonthLong(d) {
        return d.getDate() + " " + monthsLong[d.getMonth()] + ", " + weekdaysLong[(d.getDay() + 6) % 7]
    }
    function formatFullDate(d) {
        return d.getDate() + " " + monthsLong[d.getMonth()] + " " + d.getFullYear() + ", " + weekdaysLong[(d.getDay() + 6) % 7]
    }
    function normalizeColor(c) {
        var s = String(c || "").toUpperCase()
        for (var i = 0; i < eventColors.length; i++)
            if (String(eventColors[i]).toUpperCase() === s) return eventColors[i]
        // Eski palet değerlerini yeni palete eşle (mevcut kayıtlar bozulmasın)
        var legacy = ["#E6E6E6", "#63B3ED", "#68D391", "#F6AD55", "#F87171"]
        for (var j = 0; j < legacy.length; j++)
            if (legacy[j] === s) return eventColors[j]
        return eventColors[0]
    }
    function eventColor(ev) {
        return normalizeColor(ev ? ev.color : "")
    }
    function isAlarm(ev) {
        return !!ev && ev.kind === "alarm"
    }
    function hasReminder(ev) {
        return !!ev && !isAlarm(ev) && ev.alarm !== false
            && ev.remindBefore !== undefined && ev.remindBefore !== null
    }
    function reminderText(min) {
        var m = parseInt(min) || 0
        if (m < 0) return ""
        if (m === 0) return "zamanında"
        if (m === 60) return "1 saat önce"
        return m + " dk önce"
    }
    function repeatText(rep, days) {
        if (rep === "daily") return "her gün"
        if (rep === "monthly") return "her ay"
        if (rep === "weekly" || rep === "days") {
            var arr = Array.isArray(days) ? days : []
            if (arr.length === 0) return "her hafta"
            var bits = []
            for (var i = 0; i < arr.length; i++) {
                var idx = Number(arr[i])
                if (idx >= 0 && idx < 7) bits.push(weekdaysShort[idx])
            }
            return bits.length > 0 ? bits.join(", ") : "her hafta"
        }
        return ""
    }
    function metaText(ev) {
        if (!ev) return ""
        var bits = []
        if (hasReminder(ev)) bits.push(reminderText(ev.remindBefore))
        if (ev.repeat && ev.repeat !== "none") bits.push("↻ " + repeatText(ev.repeat, ev.days))
        return bits.join(" · ")
    }
    function minutesClock(mins) {
        var m = Math.max(0, Math.min(1439, Math.round(mins)))
        return pad(Math.floor(m / 60)) + ":" + pad(m % 60)
    }
    function entryStartLabel(entry) {
        if (!entry || !entry.ev) return ""
        if (entry.contPrev) return minutesClock(entry.startMin)
        return entry.ev.time
    }
    function entryRangeText(entry) {
        if (!entry) return ""
        var ev = entry.ev
        if (isAlarm(ev)) return "Alarm · " + (ev.time || "—")
        if (entry.allDay) return "Tüm gün"
        if (entry.contPrev) return minutesClock(entry.startMin) + "–" + eventEnd(ev) + " (devam)"
        return ev.time + "–" + eventEnd(ev) + (isOvernight(ev) ? " +1" : "")
    }

    // ---- veri ----------------------------------------------------
    // Bir güne ait tüm gün etkinlikleri (sadece o günün taban kayıtları)
    function allDayFor(d) {
        var list = CalendarService.eventsFor(d)
        var out = []
        for (var i = 0; i < list.length; i++)
            if (list[i].allDay) out.push(list[i])
        return out
    }

    // Bir günün zaman çizelgesi parçaları. Gece yarısını aşan etkinlik
    // (ör. 23:00–01:00) başlangıç günü 23:00–24:00, ertesi gün 00:00–01:00
    // olarak ikiye ayrılır; iki parça da aynı etkinliği düzenler.
    function timedEntriesFor(d) {
        var out = []
        var list = CalendarService.eventsFor(d)
        for (var i = 0; i < list.length; i++) {
            var ev = list[i]
            if (ev.allDay) continue
            var s = Math.round(timeFloat(ev.time) * 60)
            var alarmOnly = isAlarm(ev)
            var e = alarmOnly ? s : Math.round(timeFloat(eventEnd(ev)) * 60)
            var crosses = !alarmOnly && e <= s
            var endAbs = alarmOnly ? s : (crosses ? e + 1440 : e)
            out.push({
                ev: ev,
                startMin: Math.max(0, Math.min(1440, s)),
                endMin: Math.max(0, Math.min(1440, endAbs)),
                contPrev: false,
                contNext: !alarmOnly && endAbs > 1440
            })
        }
        // Dünden gelen gece yarısı devamı
        var prev = addDays(d, -1)
        var prevList = CalendarService.eventsFor(prev)
        for (var j = 0; j < prevList.length; j++) {
            var pev = prevList[j]
            if (pev.allDay || isAlarm(pev)) continue
            var ps = Math.round(timeFloat(pev.time) * 60)
            var pe = Math.round(timeFloat(eventEnd(pev)) * 60)
            if (pe <= ps) pe += 1440
            if (pe > 1440) {
                var tail = pe - 1440
                if (tail > 0) {
                    out.push({
                        ev: pev,
                        startMin: 0,
                        endMin: Math.min(1440, tail),
                        contPrev: true,
                        contNext: false
                    })
                }
            }
        }
        out.sort(function(a, b) {
            if (a.startMin !== b.startMin) return a.startMin - b.startMin
            return a.endMin - b.endMin
        })
        return out
    }

    // Çakışan/komşu kartlar için şerit (lane) hesabı. Görsel en az 1 saatlik
    // yuva ayrılır; böylece kısa etkinlikler alttaki kartın üstüne binmez.
    function layoutTimed(entries) {
        var items = []
        for (var i = 0; i < entries.length; i++) {
            var en = entries[i]
            items.push({
                ev: en.ev,
                startMin: en.startMin,
                endMin: en.endMin,
                contPrev: en.contPrev,
                contNext: en.contNext,
                effEnd: Math.max(en.endMin, Math.min(1440, en.startMin + 60)),
                lane: 0,
                lanes: 1
            })
        }
        items.sort(function(a, b) {
            if (a.startMin !== b.startMin) return a.startMin - b.startMin
            return a.endMin - b.endMin
        })
        var laneEnds = []
        for (var k = 0; k < items.length; k++) {
            var it = items[k]
            var lane = -1
            for (var l = 0; l < laneEnds.length; l++) {
                if (laneEnds[l] <= it.startMin) { lane = l; break }
            }
            if (lane < 0) {
                lane = laneEnds.length
                laneEnds.push(0)
            }
            laneEnds[lane] = it.effEnd
            it.lane = lane
        }
        for (var a = 0; a < items.length; a++) {
            var ia = items[a]
            var maxLane = ia.lane
            for (var b = 0; b < items.length; b++) {
                if (a === b) continue
                var ib = items[b]
                if (ia.startMin < ib.effEnd && ib.startMin < ia.effEnd)
                    maxLane = Math.max(maxLane, ib.lane)
            }
            ia.lanes = maxLane + 1
        }
        return items
    }

    // Ay görünümündeki seçili gün listesi: tüm gün + zamanlı + gece devamı
    function monthEntriesFor(d) {
        var out = []
        var list = CalendarService.eventsFor(d)
        for (var i = 0; i < list.length; i++) {
            if (list[i].allDay) {
                out.push({ ev: list[i], allDay: true, startMin: 0, endMin: 1440, contPrev: false, contNext: false })
            }
        }
        var timed = timedEntriesFor(d)
        for (var j = 0; j < timed.length; j++) {
            var t = timed[j]
            out.push({ ev: t.ev, allDay: false, startMin: t.startMin, endMin: t.endMin, contPrev: t.contPrev, contNext: t.contNext })
        }
        return out
    }

    function hasEvents(d) {
        var n = CalendarService.events.length
        return monthEntriesFor(d).length > 0
    }

    readonly property var selectedEntries: {
        var n = CalendarService.events.length
        return monthEntriesFor(selectedDate)
    }

    readonly property var weekStart: startOfWeek(selectedDate)
    readonly property int monthRows: Math.ceil(monthCells.length / 7)
    readonly property real monthDayW: 318 / 7
    readonly property real monthRowH: 212 / monthRows
    readonly property real monthCircle: monthRows >= 6 ? 24 : 27
    readonly property var monthCells: {
        var y = monthView.getFullYear()
        var m = monthView.getMonth()
        var first = new Date(y, m, 1)
        var start = (first.getDay() + 6) % 7
        var count = new Date(y, m + 1, 0).getDate()
        var cells = []
        for (var i = 0; i < start; i++) cells.push(0)
        for (var day = 1; day <= count; day++) cells.push(day)
        while (cells.length % 7 !== 0) cells.push(0)
        return cells
    }

    // ---- gün zaman çizelgesi ölçüleri (sonsuz dikey gün akışı) ---
    // 3 sayfa (dün / bugün / yarın) sabit yükseklikte tutulur; sınır aşılınca
    // selectedDate kaydırılıp contentY aynı sayfa kadar geri alınır, böylece
    // görüntü zıplamadan sonsuz akar ve bellekte hep 3 gün kalır.
    readonly property real gridLeft: 56
    readonly property real gridWidth: 568
    readonly property real gridTop: 6
    readonly property real dayHeaderH: 24
    readonly property real rowH: (232 - 12) / 9
    readonly property real timeContentHeight: gridTop + 24 * rowH + 6
    readonly property real dayPageHeight: dayHeaderH + timeContentHeight
    readonly property real dayScrollHeight: 3 * dayPageHeight
    readonly property real defaultScrollY: dayPageHeight + dayHeaderH + Math.max(0, gridTop + 9 * rowH - 10)
    readonly property real nowHour: now.getHours() + now.getMinutes() / 60
    property bool _shiftingDay: false

    function resetScroll() {
        if (!dailyFlick) return
        var maxY = Math.max(0, dailyFlick.contentHeight - dailyFlick.height)
        dailyFlick.contentY = Math.min(maxY, defaultScrollY)
    }
    function recenterInfiniteDay() {
        if (!dailyFlick || viewMode !== 1) return
        var p = dayPageHeight
        var h = dailyFlick.height
        var y = dailyFlick.contentY
        var dayDelta = 0
        var guard = 0
        while (guard++ < 8) {
            if (y >= 2 * p) {
                y -= p
                dayDelta += 1
            } else if (y <= p - h) {
                y += p
                dayDelta -= 1
            } else break
        }
        if (dayDelta !== 0) {
            _shiftingDay = true
            selectedDate = addDays(selectedDate, dayDelta)
            _shiftingDay = false
        }
        if (Math.abs(y - dailyFlick.contentY) > 0.01)
            dailyFlick.contentY = y
    }
    function handleDayWheel(deltaPixels) {
        if (!dailyFlick || viewMode !== 1) return
        var maxY = Math.max(0, dailyFlick.contentHeight - dailyFlick.height)
        var y = Math.max(0, Math.min(maxY, dailyFlick.contentY - deltaPixels))
        dailyFlick.contentY = y
        recenterInfiniteDay()
    }
    Component.onCompleted: {
        root.viewFrom = root.viewMode
        root.viewCurrent = root.viewMode
        root.viewProgress = 1
        root.viewAnimating = false
        viewAnim.stop()
        Qt.callLater(resetScroll)
        syncTumblers()
    }

    Timer {
        interval: 15000
        running: root.open
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    // ---- eylemler ------------------------------------------------
    function closeCalendar() { AppState.activePopup = "" }

    function closeFromGrabHandle() {
        root.cancelDeleteConfirm()
        if (root.addOpen)
            root.closePanel()
        root.closeRequested()
    }

    function defaultStart() {
        // Yeni etkinlik her zaman o anki saate başlar.
        var d = new Date()
        return pad(d.getHours()) + ":" + pad(d.getMinutes())
    }

    function dateFromKey(k) {
        var p = String(k || "").split("-")
        if (p.length !== 3) return new Date()
        return new Date(parseInt(p[0]), parseInt(p[1]) - 1, parseInt(p[2]))
    }

    function syncTumblers() {
        if (alarmTimePicker)
            alarmTimePicker.setTime(hourOf(draftTime), minuteOf(draftTime))
        if (startEventPicker)
            startEventPicker.setTime(hourOf(draftTime), minuteOf(draftTime))
        if (endEventPicker)
            endEventPicker.setTime(hourOf(draftEnd), minuteOf(draftEnd))
    }

    function _weekdayIdx(d) { return (d.getDay() + 6) % 7 }
    function _panelDate() { return root.editMode ? root.editingDate : root.selectedDate }

    function cancelDeleteConfirm() {
        root.confirmingDelete = false
        deleteConfirmTimer.stop()
    }
    function beginDeleteConfirm() {
        root.confirmingDelete = true
        deleteConfirmTimer.restart()
    }

    function _toggleDraftDay(idx) {
        root.cancelDeleteConfirm()
        var arr = (root.draftDays || []).slice()
        var at = arr.indexOf(idx)
        if (at >= 0) {
            // En az bir gün seçili kalır (prototip kuralı)
            if (arr.length > 1) arr.splice(at, 1)
        } else {
            arr.push(idx)
        }
        arr.sort(function(a, b) { return a - b })
        root.draftDays = arr
    }

    function _setRepeat(rep) {
        root.cancelDeleteConfirm()
        root.draftRepeat = rep
        if (rep === "weekly" && (root.draftDays || []).length === 0)
            root.draftDays = [root._weekdayIdx(root._panelDate())]
        root.draftColorOpen = false
    }

    // Alarm "status-pill": prototip getAlarmStatus() mantığı
    function alarmStatusText() {
        var now = root.now
        var targetMin = hourOf(root.draftTime) * 60 + minuteOf(root.draftTime)
        var nowMin = now.getHours() * 60 + now.getMinutes()
        if (root.draftRepeat === "weekly")
            return "Haftada " + Math.max(1, (root.draftDays || []).length) + " gün"
        if (root.draftRepeat === "monthly")
            return "Her ayın " + Math.max(1, Math.min(31, root.draftMonthDay)) + ". günü"
        if (root.draftRepeat === "daily") {
            var dd = targetMin - nowMin
            if (dd <= 0) dd += 1440
            var dh = Math.floor(dd / 60)
            var dm = dd % 60
            return dh > 0 ? dh + " sa " + dm + " dk sonra" : dm + " dk sonra"
        }
        var base = root._panelDate()
        var target = new Date(base.getFullYear(), base.getMonth(), base.getDate(),
            hourOf(root.draftTime), minuteOf(root.draftTime), 0, 0)
        var diff = Math.round((target.getTime() - now.getTime()) / 60000)
        if (diff <= 0) return "geçti"
        var h = Math.floor(diff / 60)
        var m = diff % 60
        return h > 0 ? h + " sa " + m + " dk sonra" : m + " dk sonra"
    }

    function alarmStatusIsPast() {
        if (root.draftRepeat !== "none") return false
        var base = root._panelDate()
        var target = new Date(base.getFullYear(), base.getMonth(), base.getDate(),
            hourOf(root.draftTime), minuteOf(root.draftTime), 0, 0)
        return Math.round((target.getTime() - root.now.getTime()) / 60000) <= 0
    }

    function _focusEditor() {
        Qt.callLater(function() {
            syncTumblers()
            if (titleInput) {
                titleInput.text = root.draftTitle
                titleInput.forceActiveFocus()
            }
        })
    }

    function openAdd() {
        root.cancelDeleteConfirm()
        editingId = -1
        editingDate = selectedDate
        draftAlarmOnly = false
        draftDays = [_weekdayIdx(selectedDate)]
        draftMonthDay = selectedDate.getDate()
        draftSnoozeMinutes = 9
        draftColorOpen = false
        draftTitle = ""
        draftTime = defaultStart()
        draftEnd = plusHour(draftTime)
        draftAllDay = false
        draftRepeat = "weekly"
        draftReminder = 15
        draftNotifyEnd = true
        draftColor = eventColors[1]
        syncTumblers()
        addOpen = true
        _focusEditor()
    }

    function openAddAlarm() {
        root.cancelDeleteConfirm()
        editingId = -1
        editingDate = selectedDate
        draftAlarmOnly = true
        draftDays = [_weekdayIdx(selectedDate)]
        draftMonthDay = selectedDate.getDate()
        draftSnoozeMinutes = 9
        draftColorOpen = false
        draftTitle = ""
        draftTime = defaultStart()
        draftEnd = plusHour(draftTime)
        draftAllDay = false
        draftRepeat = "weekly"
        draftReminder = -1
        draftNotifyEnd = false
        draftColor = eventColors[0]
        syncTumblers()
        addOpen = true
        _focusEditor()
    }

    function openEvent(ev) {
        if (!ev) return
        var d = dateFromKey(ev.date)
        root.cancelDeleteConfirm()
        editingId = ev.id
        editingDate = d
        draftColorOpen = false
        draftAlarmOnly = isAlarm(ev)
        var rep = ev.repeat || "none"
        if (rep === "days") rep = "weekly"
        draftRepeat = rep
        var dayArr = Array.isArray(ev.days) ? ev.days.slice() : []
        if (rep === "weekly" && dayArr.length === 0)
            dayArr = [_weekdayIdx(d)]
        draftDays = dayArr
        draftMonthDay = (ev.monthDay && ev.monthDay > 0) ? Number(ev.monthDay) : d.getDate()
        draftSnoozeMinutes = ev.snoozeMinutes === undefined ? 9 : Number(ev.snoozeMinutes)
        draftTitle = ev.title || ""
        draftTime = ev.time || "12:00"
        draftEnd = (draftAlarmOnly ? plusHour(draftTime) : (ev.endTime || plusHour(draftTime)))
        draftAllDay = draftAlarmOnly ? false : !!ev.allDay
        draftReminder = draftAlarmOnly ? -1
            : (ev.alarm === false ? -1 : (ev.remindBefore !== undefined ? ev.remindBefore : 15))
        draftNotifyEnd = draftAlarmOnly ? false : !!ev.notifyEnd
        draftColor = ev.color ? normalizeColor(ev.color)
            : (draftAlarmOnly ? eventColors[0] : eventColors[1])
        syncTumblers()
        addOpen = true
        _focusEditor()
    }

    readonly property bool draftEndNextDay: !draftAllDay && timeFloat(draftEnd) <= timeFloat(draftTime)
    readonly property string draftDurationText: {
        if (draftAllDay) return "Tüm gün"
        var mins = Math.round((timeFloat(draftEnd) - timeFloat(draftTime)) * 60)
        if (mins <= 0) mins += 1440
        var h = Math.floor(mins / 60)
        var m = mins % 60
        if (h > 0 && m > 0) return h + " sa " + m + " dk"
        if (h > 0) return h + " sa"
        return m + " dk"
    }

    function saveDraft() {
        var title = draftTitle.trim()
        if (title === "") {
            if (titleInput) titleInput.forceActiveFocus()
            return
        }
        var alarmOnly = draftAlarmOnly
        var allDay = alarmOnly ? false : draftAllDay
        var start = allDay ? "00:00" : normalizeTime(draftTime)
        var end = alarmOnly ? "" : (allDay ? "23:59" : normalizeTime(draftEnd))
        var rep = draftRepeat === "days" ? "weekly" : draftRepeat
        var dayList = (rep === "weekly") ? (draftDays || []).slice() : []
        if (rep === "weekly" && dayList.length === 0)
            dayList = [_weekdayIdx(_panelDate())]
        var monthDay = rep === "monthly" ? Math.max(1, Math.min(31, draftMonthDay)) : 0
        var snooze = alarmOnly ? Math.max(0, Math.min(180, draftSnoozeMinutes)) : 9
        var data = {
            kind: alarmOnly ? "alarm" : "event",
            title: title,
            time: start,
            endTime: end,
            allDay: allDay,
            repeat: rep,
            alarm: alarmOnly ? true : draftReminder >= 0,
            remindBefore: alarmOnly ? 0 : (draftReminder < 0 ? 0 : draftReminder),
            notifyEnd: alarmOnly ? false : draftNotifyEnd,
            color: normalizeColor(draftColor),
            reminded: false,
            lastReminded: "",
            endNotified: false,
            lastEndNotified: "",
            snoozeUntil: 0,
            snoozeKey: "",
            snoozeIsEnd: false,
            days: dayList,
            monthDay: monthDay,
            snoozeMinutes: snooze
        }
        if (editMode) {
            CalendarService.updateEvent(editingId, data)
        } else if (alarmOnly) {
            CalendarService.addAlarm(selectedDate, start, title, rep, data.color,
                dayList, monthDay, snooze)
        } else {
            CalendarService.addEvent(selectedDate, start, title,
                data.remindBefore, data.color, {
                    endTime: end,
                    allDay: allDay,
                    repeat: data.repeat,
                    alarm: data.alarm,
                    notifyEnd: data.notifyEnd,
                    days: dayList,
                    monthDay: monthDay,
                    snoozeMinutes: 9
                })
        }
        draftColorOpen = false
        root.cancelDeleteConfirm()
        addOpen = false
    }

    function removeEditing() {
        if (!editMode) return
        root.cancelDeleteConfirm()
        CalendarService.removeEvent(editingId)
        addOpen = false
    }

    function closePanel() {
        root.cancelDeleteConfirm()
        addOpen = false
    }

    function moveMonth(delta) {
        var nm = new Date(monthView.getFullYear(), monthView.getMonth() + delta, 1)
        monthView = nm
        var today = new Date()
        selectedDate = (today.getFullYear() === nm.getFullYear() && today.getMonth() === nm.getMonth())
            ? today : new Date(nm.getFullYear(), nm.getMonth(), 1)
    }
    function selectDate(d) {
        selectedDate = new Date(d.getFullYear(), d.getMonth(), d.getDate())
    }

    onSelectedDateChanged: {
        var mv = new Date(selectedDate.getFullYear(), selectedDate.getMonth(), 1)
        if (monthView.getFullYear() !== mv.getFullYear() || monthView.getMonth() !== mv.getMonth())
            monthView = mv
        if (viewMode === 1 && !_shiftingDay) Qt.callLater(resetScroll)
    }

    readonly property real tabW: (248 - 6) / 2

    // Takvim içeriği (düzenleyici açılınca yerini ona bırakır)
    Item {
        id: calendarContent
        y: 0; width: 640; height: 360
        x: root.addOpen ? -26 : 0
        enabled: !root.addOpen
        opacity: root.addOpen ? 0 : 1
        visible: opacity > 0
        scale: root.addOpen ? 0.98 : 1
        transformOrigin: Item.Center
        Behavior on x { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.05 } }
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }

    // ---- üst segment + ekle butonu -------------------------------
    // Ortak çentik hitbox'ının (y 0..16) altında 2 px boşluk için +4 px.
    Rectangle {
        x: 196; y: 18; width: 248; height: 32; radius: 16
        color: root.chipBg
    }
    Rectangle {
        id: segPill
        readonly property int tabIndex: root.viewMode === 1 ? 0 : 1
        x: 199 + tabIndex * root.tabW
        y: 21; width: root.tabW; height: 26; radius: 13
        color: root.accentFill
        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
    Repeater {
        model: ["Gün", "Ay"]
        Item {
            readonly property int mode: index === 0 ? 1 : 0
            x: 199 + index * root.tabW
            y: 21
            width: root.tabW
            height: 26
            Text {
                anchors.fill: parent
                text: modelData
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: root.viewMode === parent.mode ? root.onAccent : root.text2
                font.family: root.fontFamily
                font.pixelSize: 12
                font.weight: root.viewMode === parent.mode ? Font.DemiBold : Font.Medium
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.viewMode = parent.mode
            }
        }
    }

    // ---- Görünüm viewport'u: Gün ↔ Ay çift-kaymalı geçiş ----
    Item {
        id: viewClip
        x: 0; y: 0; width: 640; height: 360
        clip: true

    // ---- AY GÖRÜNÜMÜ --------------------------------------------
    Item {
        id: monthPane
        x: root.viewX(0); y: 56; width: 640; height: 290
        visible: root.viewVisible(0)
        opacity: root.viewOpacity(0)
        enabled: root.viewMode === 0

        Rectangle {
            x: 16; y: 0; width: 350; height: 290; radius: 14
            color: root.raised
        }
        Rectangle {
            x: 380; y: 0; width: 244; height: 290; radius: 14
            color: root.raised
        }

        Text {
            x: 32; y: 12; width: 56; height: 26
            text: root.monthsShort[root.monthView.getMonth()]
            color: root.monthAccent
            font.family: root.fontFamily
            font.pixelSize: 19
            font.weight: Font.Bold
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            x: 92; y: 12; width: 70; height: 26
            text: root.monthView.getFullYear()
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 17
            verticalAlignment: Text.AlignVCenter
        }

        Rectangle {
            x: 296; y: 12; width: 26; height: 26; radius: 13
            color: prevMonthMouse.containsMouse ? "#2C2C2F" : root.raised2
            Behavior on color { ColorAnimation { duration: 120 } }
            ColorizedIcon {
                anchors.centerIn: parent
                source: root.icons + "chevron-left-symbolic.svg"
                iconSize: 12
                iconColor: root.accent
            }
            MouseArea {
                id: prevMonthMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.moveMonth(-1)
            }
        }
        Rectangle {
            x: 328; y: 12; width: 26; height: 26; radius: 13
            color: nextMonthMouse.containsMouse ? "#2C2C2F" : root.raised2
            Behavior on color { ColorAnimation { duration: 120 } }
            ColorizedIcon {
                anchors.centerIn: parent
                source: root.icons + "chevron-left-symbolic.svg"
                iconSize: 12
                iconColor: root.accent
                rotation: 180
            }
            MouseArea {
                id: nextMonthMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.moveMonth(1)
            }
        }

        Repeater {
            model: 7
            Text {
                x: 32 + index * root.monthDayW
                y: 44
                width: root.monthDayW
                height: 14
                text: root.weekdaysShort[index]
                color: root.text2
                font.family: root.fontFamily
                font.pixelSize: 10
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }

        Item {
            x: 32; y: 66; width: 318; height: 212
            Repeater {
                model: root.monthCells
                Item {
                    x: (index % 7) * root.monthDayW
                    y: Math.floor(index / 7) * root.monthRowH
                    width: root.monthDayW
                    height: root.monthRowH
                    visible: modelData > 0
                    property date dayDate: new Date(root.monthView.getFullYear(), root.monthView.getMonth(), modelData)
                    property bool selected: root.sameDay(dayDate, root.selectedDate)
                    property bool today: root.isToday(dayDate)

                    Rectangle {
                        visible: parent.selected || parent.today
                        x: (parent.width - root.monthCircle) / 2
                        y: (parent.height - root.monthCircle) / 2
                        width: root.monthCircle; height: root.monthCircle
                        radius: width / 2
                        color: parent.selected ? root.accentFill
                            : (parent.today ? "#2C2C2F" : "transparent")
                    }
                    Text {
                        anchors.centerIn: parent
                        width: root.monthCircle; height: root.monthCircle
                        text: modelData
                        color: parent.selected ? root.onAccent : root.textMain
                        font.family: root.fontFamily
                        font.pixelSize: root.monthRows >= 6 ? 11 : 13
                        font.weight: Font.Medium
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        topPadding: 0; bottomPadding: 0
                    }
                    Rectangle {
                        visible: root.hasEvents(parent.dayDate)
                        x: (parent.width - 2.5) / 2
                        y: (parent.height + root.monthCircle) / 2 + 1
                        width: 2.5; height: 2.5; radius: 1.25
                        color: parent.selected ? root.onAccent : root.accent
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectDate(parent.dayDate)
                    }
                }
            }
        }

        Text {
            x: 396; y: 10; width: 212; height: 20
            text: root.isToday(root.selectedDate)
                ? "Bugün — " + root.formatDayMonth(root.selectedDate)
                : root.formatDayMonthLong(root.selectedDate)
            color: root.accentText
            font.family: root.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }

        Flickable {
            x: 396; y: 40; width: 212; height: 236
            contentWidth: 212
            contentHeight: monthEventColumn.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: monthEventColumn
                width: 212
                spacing: 8
                Repeater {
                    model: root.selectedEntries
                    MonthEventCard { entry: modelData }
                }
            }
        }
        Text {
            x: 396; y: 149; width: 212; height: 18
            visible: root.selectedEntries.length === 0
            text: "Etkinlik yok"
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 11
            horizontalAlignment: Text.AlignHCenter
        }
    }

    // ---- GÜN GÖRÜNÜMÜ (başlık şeridi + 24 saat çizelgesi) -------
    Item {
        id: dayPane
        x: root.viewX(1); y: 0; width: 640; height: 360
        visible: root.viewVisible(1)
        opacity: root.viewOpacity(1)
        enabled: root.viewMode === 1

    Item {
        x: 16; y: 56; width: 608; height: 56

        Rectangle {
            x: 0; y: 14; width: 28; height: 28; radius: 14
            color: prevDayMouse.containsMouse ? "#2C2C2F" : root.raised
            Behavior on color { ColorAnimation { duration: 120 } }
            ColorizedIcon {
                anchors.centerIn: parent
                source: root.icons + "chevron-left-symbolic.svg"
                iconSize: 11
                iconColor: root.accent
            }
            MouseArea {
                id: prevDayMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.selectDate(root.addDays(root.selectedDate, -1))
            }
        }
        Rectangle {
            x: 580; y: 14; width: 28; height: 28; radius: 14
            color: nextDayMouse.containsMouse ? "#2C2C2F" : root.raised
            Behavior on color { ColorAnimation { duration: 120 } }
            ColorizedIcon {
                anchors.centerIn: parent
                source: root.icons + "chevron-left-symbolic.svg"
                iconSize: 11
                iconColor: root.accent
                rotation: 180
            }
            MouseArea {
                id: nextDayMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.selectDate(root.addDays(root.selectedDate, 1))
            }
        }

        Repeater {
            model: 7
            Item {
                x: 34 + index * (540 / 7)
                width: 540 / 7
                height: 56
                property date dayDate: root.weekDayDate(index)
                property bool selected: root.sameDay(dayDate, root.selectedDate)
                property bool today: root.isToday(dayDate)

                Text {
                    x: 0; y: 0; width: parent.width; height: 12
                    text: root.weekdaysShort[index]
                    color: parent.selected ? root.accentText : root.text2
                    font.family: root.fontFamily
                    font.pixelSize: 10
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                Rectangle {
                    visible: parent.selected
                    x: (parent.width - 28) / 2
                    y: 16; width: 28; height: 28; radius: 14
                    color: root.accentFill
                }
                Text {
                    x: 0; y: 16; width: parent.width; height: 28
                    text: parent.dayDate.getDate()
                    color: parent.selected ? root.onAccent : root.textMain
                    font.family: root.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    topPadding: 0; bottomPadding: 0
                }
                Rectangle {
                    visible: parent.today
                    x: (parent.width - 3) / 2
                    y: 47; width: 3; height: 3; radius: 1.5
                    color: root.accent
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectDate(parent.dayDate)
                }
            }
        }
    }
    Rectangle {
        x: 16; y: 112; width: 608; height: 1
        color: root.borderSoft
    }

    // ---- GÜN ZAMAN ÇİZELGESİ (sonsuz dikey gün akışı) -----------
    Item {
        x: 0; y: 118; width: 640; height: 232
        clip: true

        Flickable {
            id: dailyFlick
            x: 0; y: 0
            width: 640; height: 232
            contentWidth: 640
            contentHeight: root.dayScrollHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            onMovementEnded: root.recenterInfiniteDay()

            Repeater {
                model: 3
                Item {
                    id: dayPage
                    property date pageDate: root.addDays(root.selectedDate, index - 1)
                    readonly property bool todayPage: root.isToday(pageDate)
                    readonly property bool activePage: root.sameDay(pageDate, root.selectedDate)
                    readonly property var allDayList: {
                        var n = CalendarService.events.length
                        return root.allDayFor(pageDate)
                    }
                    readonly property var timedList: {
                        var n = CalendarService.events.length
                        return root.layoutTimed(root.timedEntriesFor(pageDate))
                    }
                    y: index * root.dayPageHeight
                    width: 640; height: root.dayPageHeight

                    // gün başlığı + tüm gün etkinlikleri (22 px)
                    Row {
                        x: root.gridLeft; y: 0
                        width: root.gridWidth; height: root.dayHeaderH
                        spacing: 6
                        clip: true
                        Rectangle {
                            y: 2
                            width: pageLabel.implicitWidth + 20
                            height: 18; radius: 9
                            color: dayPage.todayPage ? root.accentFill
                                : (dayPage.activePage ? "#2C2C2F" : root.raised)
                            Text {
                                id: pageLabel
                                anchors.centerIn: parent
                                text: (dayPage.todayPage ? "Bugün · " : "") + root.formatDayMonthLong(dayPage.pageDate)
                                color: dayPage.todayPage ? root.onAccent
                                    : (dayPage.activePage ? root.textMain : root.text2)
                                font.family: root.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                            }
                        }
                        Repeater {
                            model: dayPage.allDayList
                            Rectangle {
                                readonly property color evTint: root.eventColor(modelData)
                                y: 3
                                width: Math.min(150, adText.implicitWidth + 24)
                                height: 16; radius: 8
                                color: allDayHover.hovered ? root.raised2 : root.raised
                                Behavior on color { ColorAnimation { duration: 100 } }
                                Rectangle {
                                    x: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 4; height: 4; radius: 2
                                    color: parent.evTint
                                }
                                Text {
                                    id: adText
                                    x: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, 126)
                                    text: modelData.title
                                    color: root.textMain
                                    font.family: root.fontFamily
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                HoverHandler { id: allDayHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    acceptedButtons: Qt.LeftButton
                                    onTapped: root.openEvent(modelData)
                                }
                            }
                        }
                    }

                    // 24 saatlik ızgara
                    Item {
                        y: root.dayHeaderH
                        width: 640; height: root.timeContentHeight

                        Repeater {
                            model: 24
                            Item {
                                Text {
                                    x: 8; y: root.gridTop + index * root.rowH - 6
                                    width: 42; height: 13
                                    text: root.pad(index) + ":00"
                                    color: root.timeText
                                    font.family: root.fontFamily
                                    font.pixelSize: 10
                                    horizontalAlignment: Text.AlignRight
                                    verticalAlignment: Text.AlignVCenter
                                }
                                Rectangle {
                                    x: root.gridLeft; y: root.gridTop + index * root.rowH
                                    width: root.gridWidth; height: 1
                                    color: index === 0 ? root.borderSoft : root.gridColor
                                }
                            }
                        }
                        Rectangle {
                            x: root.gridLeft; y: root.gridTop + 24 * root.rowH
                            width: root.gridWidth; height: 1
                            color: root.gridColor
                        }
                        Item {
                            visible: dayPage.todayPage
                            y: root.gridTop + root.nowHour * root.rowH
                            Rectangle {
                                x: root.gridLeft - 7; y: -3.5; width: 7; height: 7; radius: 3.5
                                color: root.accent
                            }
                            Rectangle {
                                x: root.gridLeft; y: -0.5; width: root.gridWidth; height: 1
                                color: root.accent
                            }
                        }
                        Repeater {
                            model: dayPage.timedList
                            DailyEventCard { entry: modelData }
                        }
                    }
                }
            }
        }

        WheelHandler {
            id: dayWheelHandler
            enabled: root.viewMode === 1 && !root.addOpen
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            blocking: true
            onWheel: (event) => {
                var delta = 0
                if (event.pixelDelta && event.pixelDelta.y !== 0)
                    delta = event.pixelDelta.y
                else
                    delta = event.angleDelta.y * 0.45
                if (delta !== 0) {
                    root.handleDayWheel(delta)
                    event.accepted = true
                }
            }
        }
    }
    } // dayPane
    } // viewClip
    } // calendarContent

    // ---- ETKİNLİK KARTLARI ---------------------------------------
    component DailyEventCard: Item {
        id: card
        property var entry: null
        readonly property var ev: entry ? entry.ev : null
        readonly property real startMin: entry ? entry.startMin : 0
        readonly property real endMin: entry ? entry.endMin : 0
        readonly property bool isAlarm: root.isAlarm(ev)
        readonly property bool hasReminder: root.hasReminder(ev)
        readonly property bool repeats: !!(ev && ev.repeat && ev.repeat !== "none")
        readonly property bool hasMeta: hasReminder || repeats
        readonly property real laneW: root.gridWidth / ((entry && entry.lanes > 0) ? entry.lanes : 1)
        readonly property real cardH: isAlarm ? 18 : Math.max(16, ((endMin - startMin) / 60) * root.rowH - 2)
        readonly property bool tall: cardH >= 28
        readonly property bool showMeta: tall && cardH >= 44 && hasMeta
        visible: !!ev
        x: root.gridLeft + (entry ? entry.lane : 0) * laneW
        y: root.gridTop + (startMin / 60) * root.rowH
        width: laneW - 4
        height: cardH

        Rectangle {
            anchors.fill: parent
            radius: 6
            color: dHover.hovered ? root.raised2 : root.raised
            Behavior on color { ColorAnimation { duration: 100 } }
        }
        Rectangle {
            x: 0; y: 3; width: 2; height: parent.height - 6; radius: 1
            color: root.eventColor(card.ev)
        }

        // Bağımsız alarm: tek satır, zil ikonu + ad (bitiş/süre yok)
        ColorizedIcon {
            visible: card.isAlarm
            x: 6
            anchors.verticalCenter: parent.verticalCenter
            source: root.icons + "alarm-clock-symbolic.svg"
            iconSize: 10
            iconColor: root.accent
        }
        Text {
            visible: card.isAlarm
            x: 20; width: parent.width - 24; height: parent.height
            text: card.ev ? card.ev.title : ""
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: 10
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        // kısa kart: tek satır (saat + başlık)
        Text {
            visible: !card.tall && !card.isAlarm && card.width >= 84
            x: 8; width: 34; height: parent.height
            text: root.entryStartLabel(card.entry)
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 8
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        Text {
            visible: !card.tall && !card.isAlarm
            x: card.width >= 84 ? 42 : 8
            width: parent.width - x - ((card.hasReminder && card.width >= 60) ? 18 : 4)
            height: parent.height
            text: card.ev ? card.ev.title : ""
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: 10
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        // uzun kart: üstte aralık, altta başlık (+ yer varsa meta)
        Text {
            visible: card.tall && !card.isAlarm
            x: 8; y: 3; height: 11
            width: parent.width - (card.hasReminder && card.width >= 72 ? 24 : 14)
            text: root.entryRangeText(card.entry)
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 9
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        Text {
            visible: card.tall && !card.isAlarm
            x: 8; y: 14
            width: parent.width - 14
            height: card.showMeta ? parent.height - 28 : parent.height - 16
            text: card.ev ? card.ev.title : ""
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: 11
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignTop
            elide: Text.ElideRight
        }
        Text {
            visible: card.showMeta && !card.isAlarm
            x: 8; y: parent.height - 13
            width: parent.width - 14; height: 10
            text: root.metaText(card.ev)
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 8
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        ColorizedIcon {
            visible: card.hasReminder && (card.tall ? card.width >= 72 : card.width >= 60)
            anchors.right: parent.right
            anchors.rightMargin: 5
            y: card.tall ? 4 : (parent.height - iconSize) / 2
            source: root.icons + "bell-symbolic.svg"
            iconSize: card.tall ? 9 : 10
            iconColor: root.accent
        }

        HoverHandler { id: dHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: root.openEvent(card.ev)
        }
    }

    component MonthEventCard: Item {
        id: mcard
        property var entry: null
        readonly property var ev: entry ? entry.ev : null
        readonly property bool isAlarm: root.isAlarm(ev)
        readonly property bool hasReminder: root.hasReminder(ev)
        readonly property bool repeats: !!(ev && ev.repeat && ev.repeat !== "none")
        readonly property bool hasMeta: hasReminder || repeats
        width: 212
        height: (hasMeta || isAlarm) ? 66 : 54

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: mHover.hovered ? root.raised2 : root.raised
            Behavior on color { ColorAnimation { duration: 100 } }
        }
        Rectangle {
            x: 0; y: 8; width: 2; height: parent.height - 16; radius: 1
            color: root.eventColor(mcard.ev)
        }
        Text {
            x: 12; y: 8; width: parent.width - 24; height: 13
            text: root.entryRangeText(mcard.entry)
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 10
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        Text {
            x: 12; y: 23; width: parent.width - 24; height: 17
            text: mcard.ev ? mcard.ev.title : ""
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        ColorizedIcon {
            visible: mcard.hasMeta || mcard.isAlarm
            x: 12; y: 46
            source: root.icons + (mcard.isAlarm ? "alarm-clock-symbolic.svg"
                : (mcard.hasReminder ? "bell-symbolic.svg" : "repeat-symbolic.svg"))
            iconSize: 9
            iconColor: root.accent
        }
        Text {
            visible: mcard.hasMeta || mcard.isAlarm
            x: 25; y: 45; width: parent.width - 37; height: 13
            text: mcard.isAlarm
                ? (mcard.repeats ? "↻ " + root.repeatText(mcard.ev.repeat, mcard.ev.days) : "Alarm")
                : root.metaText(mcard.ev)
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 10
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }

        HoverHandler { id: mHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: root.openEvent(mcard.ev)
        }
    }

    // ---- Dynamic Island düzenleyici kartı (640×360) ----
    Item {
        id: addPanel
        anchors.fill: parent
        x: root.addOpen ? 0 : 28
        visible: opacity > 0
        enabled: root.addOpen
        opacity: root.addOpen ? 1 : 0
        scale: root.addOpen ? 1 : 0.97
        transformOrigin: Item.Center
        Behavior on x { NumberAnimation { duration: 360; easing.type: Easing.OutBack; easing.overshoot: 1.15 } }
        Behavior on opacity { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

        // Renk popover'ı dışına tıklayınca kapan
        MouseArea {
            anchors.fill: parent
            enabled: root.draftColorOpen
            onClicked: root.draftColorOpen = false
        }

        // header
        Text {
            x: 20; y: 19
            text: root.draftAlarmOnly
                ? (root.editMode ? "Alarmı Düzenle" : "Yeni Alarm")
                : (root.editMode ? "Etkinliği Düzenle" : "Yeni Etkinlik")
            color: "#ffffff"
            font.family: root.fontFamily
            font.pixelSize: 15
            font.weight: Font.DemiBold
            font.letterSpacing: -0.2
        }
        Text {
            x: 20; y: 42
            text: root.formatFullDate(root.editMode ? root.editingDate : root.selectedDate)
            color: "#8e8e93"
            font.family: root.fontFamily
            font.pixelSize: 11
        }
        // ===== SOL SÜTUN: 356 × 226 (x:20 y:73) =================
        Item {
            id: leftCol
            x: 20; y: 73; width: 356; height: 226

            // başlık kapsülü (renk popover'ı açıkken zaman kartının üstünde)
            Rectangle {
                x: 0; y: 0; width: 356; height: 42; radius: 21
                z: root.draftColorOpen ? 40 : 0
                color: titleInput.activeFocus ? "#1C1C22" : "#16161A"
                border.width: 0
                Behavior on color { ColorAnimation { duration: 150 } }

                // Etkinlik renk noktası + popover (yalnızca etkinlik modu)
                Rectangle {
                    visible: !root.draftAlarmOnly
                    x: 10; y: 10; width: 22; height: 22; radius: 11
                    color: root.draftColor
                    border.width: 0
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.cancelDeleteConfirm()
                            root.draftColorOpen = !root.draftColorOpen
                        }
                    }
                }

                TextInput {
                    id: titleInput
                    anchors.fill: parent
                    anchors.leftMargin: root.draftAlarmOnly ? 16 : 42
                    anchors.rightMargin: 14
                    color: "#ffffff"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    maximumLength: 80
                    clip: true
                    onTextChanged: root.draftTitle = text
                    onAccepted: root.saveDraft()
                    onActiveFocusChanged: if (activeFocus) root.cancelDeleteConfirm()
                    Keys.onEscapePressed: (event) => {
                        if (root.confirmingDelete) root.cancelDeleteConfirm()
                        else root.closePanel()
                        event.accepted = true
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 0
                        text: root.draftAlarmOnly ? "Alarm adı..." : "Etkinlik başlığı..."
                        color: "#636366"
                        font: parent.font
                        visible: titleInput.text === ""
                    }
                }

                // renk seçici popover (başlık kapsülünün altında)
                Rectangle {
                    visible: !root.draftAlarmOnly && root.draftColorOpen
                    x: 0; y: 50; width: 152; height: 34; radius: 17
                    color: "#1B1B20"
                    border.width: 0
                    z: 50
                    Row {
                        x: 10; y: 7; spacing: 8
                        Repeater {
                            model: root.eventColors
                            Item {
                                width: 20; height: 20
                                readonly property bool picked: root.draftColor === modelData
                                Rectangle {
                                    visible: parent.picked
                                    x: -3; y: -3; width: 26; height: 26; radius: 13
                                    color: "transparent"
                                    border.width: 1.5
                                    border.color: "#ffffff"
                                }
                                Rectangle {
                                    width: 20; height: 20; radius: 10
                                    color: modelData
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -3
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.draftColor = modelData
                                        root.draftColorOpen = false
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- ALARM saat kartı ----
            Rectangle {
                visible: root.draftAlarmOnly
                x: 0; y: 52; width: 356; height: 174; radius: 16
                color: "#111114"
                border.width: 0

                Text {
                    x: 16; y: 10; height: 20
                    text: "Alarm saati"
                    color: "#8e8e93"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    verticalAlignment: Text.AlignVCenter
                }
                Rectangle {
                    x: parent.width - 16 - width
                    y: 10; height: 20; radius: 10
                    width: alarmStatusLabel.implicitWidth + 20
                    color: "#1C1C22"
                    border.width: 0
                    Text {
                        id: alarmStatusLabel
                        anchors.centerIn: parent
                        text: root.alarmStatusText()
                        color: "#B4B4BC"
                        font.family: root.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }

                // Tek parça çerçevesiz kapsül + silindirik saat/dakika seçici (":" yok)
                WheelTimePicker {
                    id: alarmTimePicker
                    x: 90; y: 30; width: 176; height: 128
                    fontFamily: root.fontFamily
                    timeCardColor: "#111114"
                    pillColor: "#24242B"
                    activeFontSize: 23
                    visibleSlots: 5
                    stepRad: 0.525
                    drumHeight: 126
                    colWidth: 68
                    colGap: 24
                    pillWidth: 176
                    pillHeight: 36
                    onInteracted: root.cancelDeleteConfirm()
                    onTimeEdited: (h, m) => {
                        root.cancelDeleteConfirm()
                        root.draftTime = root.pad(h) + ":" + root.pad(m)
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 3
                    height: 11
                    text: "Tekerlek veya tıklama ile değiştirin"
                    color: "#52525B"
                    font.family: root.fontFamily
                    font.pixelSize: 9
                    verticalAlignment: Text.AlignVCenter
                }
            }

            // ---- ETKİNLİK saat kartı ----
            Rectangle {
                visible: !root.draftAlarmOnly
                x: 0; y: 52; width: 356; height: 174; radius: 16
                color: "#111114"
                border.width: 0

                Text {
                    x: eventWheelsRow.x + startEventPicker.x + startEventPicker.width / 2 - width / 2
                    y: 10; width: 70; height: 16
                    text: "Başlangıç"; color: "#8e8e93"
                    font.family: root.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                Text {
                    x: eventWheelsRow.x + endEventPicker.x + endEventPicker.width / 2 - width / 2
                    y: 10; width: 70; height: 16
                    text: "Bitiş"; color: "#8e8e93"
                    font.family: root.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                Item {
                    id: eventWheelsRow
                    x: 32; y: 26; width: 292; height: 110
                    opacity: root.draftAllDay ? 0.30 : 1
                    enabled: !root.draftAllDay
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    WheelTimePicker {
                        id: startEventPicker
                        x: 0; y: 0; width: 124; height: 110
                        fontFamily: root.fontFamily
                        timeCardColor: "#111114"
                        pillColor: "#24242B"
                        activeFontSize: 18
                        visibleSlots: 5
                        stepRad: 0.46
                        drumHeight: 120
                        colWidth: 46
                        colGap: 14
                        pillWidth: 124
                        pillHeight: 32
                        interactive: !root.draftAllDay
                        onInteracted: root.cancelDeleteConfirm()
                        onTimeEdited: (h, m) => {
                            root.cancelDeleteConfirm()
                            root.draftTime = root.pad(h) + ":" + root.pad(m)
                        }
                    }
                    Text {
                        x: 138; y: 0; width: 16; height: 110
                        text: "→"
                        color: "#71717A"
                        font.family: root.fontFamily; font.pixelSize: 14
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                    WheelTimePicker {
                        id: endEventPicker
                        x: 168; y: 0; width: 124; height: 110
                        fontFamily: root.fontFamily
                        timeCardColor: "#111114"
                        pillColor: "#24242B"
                        activeFontSize: 18
                        visibleSlots: 5
                        stepRad: 0.46
                        drumHeight: 120
                        colWidth: 46
                        colGap: 14
                        pillWidth: 124
                        pillHeight: 32
                        interactive: !root.draftAllDay
                        onInteracted: root.cancelDeleteConfirm()
                        onTimeEdited: (h, m) => {
                            root.cancelDeleteConfirm()
                            root.draftEnd = root.pad(h) + ":" + root.pad(m)
                        }
                    }
                }

                Text {
                    x: 14; y: 138; height: 28
                    text: "Tüm gün"
                    color: "#d1d1d6"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    verticalAlignment: Text.AlignVCenter
                }
                Rectangle {
                    visible: !root.draftAllDay
                    x: parent.width - 14 - 36 - 10 - width
                    y: 142; height: 20; radius: height / 2
                    width: eventDurLabel.implicitWidth + 20
                    color: "#1C1C22"
                    border.width: 0
                    Text {
                        id: eventDurLabel
                        anchors.centerIn: parent
                        text: root.draftDurationText
                        color: "#A1A1AA"
                        font.family: root.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }
                Rectangle {
                    x: parent.width - 14 - 36; y: 142; width: 36; height: 20; radius: 10
                    color: root.draftAllDay ? "#F5F5F7" : "#2c2c2e"
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Rectangle {
                        x: root.draftAllDay ? 19 : 3
                        y: 3; width: 14; height: 14; radius: 7
                        color: root.draftAllDay ? "#09090B" : "#71717A"
                        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 160 } }
                    }
                }
                MouseArea {
                    x: 0; y: 138; width: parent.width; height: 28
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.cancelDeleteConfirm()
                        root.draftAllDay = !root.draftAllDay
                    }
                }
            }
        }

        // ===== SAĞ SÜTUN: 228 × 226 (x:392 y:73) =================
        Item {
            id: rightCol
            x: 392; y: 73; width: 228; height: 226

            Text {
                x: 0; y: 0; height: 14
                text: "Tekrar"
                color: "#8e8e93"
                font.family: root.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                verticalAlignment: Text.AlignVCenter
            }
            Repeater {
                model: root.repeatChoices
                Rectangle {
                    readonly property bool picked: root.draftRepeat === modelData
                    x: (index % 2) * 117
                    y: 19 + Math.floor(index / 2) * 36
                    width: 111; height: 30; radius: 15
                    color: picked ? "#2A2A32"
                        : (repeatPillMouse.containsMouse ? "#1D1D22" : "#151518")
                    border.width: 0
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text {
                        anchors.centerIn: parent
                        text: root.repeatLabels[index]
                        color: parent.picked ? "#F5F5F7" : (repeatPillMouse.containsMouse ? "#D4D4D8" : "#9A9AA2")
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    MouseArea {
                        id: repeatPillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root._setRepeat(modelData)
                    }
                }
            }

            // Alarm: Erteleme seçenekleri
            Text {
                visible: root.draftAlarmOnly
                x: 0; y: 110; height: 14
                text: "Erteleme"
                color: "#8e8e93"
                font.family: root.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                verticalAlignment: Text.AlignVCenter
            }
            Repeater {
                model: root.snoozeOptions
                Rectangle {
                    visible: root.draftAlarmOnly
                    readonly property bool picked: root.draftSnoozeMinutes === modelData
                    x: (index % 2) * 117
                    y: 129 + Math.floor(index / 2) * 36
                    width: 111; height: 30; radius: 15
                    color: picked ? "#2A2A32"
                        : (snoozePillMouse.containsMouse ? "#1D1D22" : "#151518")
                    border.width: 0
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text {
                        anchors.centerIn: parent
                        text: root.snoozeLabels[index]
                        color: parent.picked ? "#F5F5F7" : (snoozePillMouse.containsMouse ? "#D4D4D8" : "#9A9AA2")
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    MouseArea {
                        id: snoozePillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.cancelDeleteConfirm()
                            root.draftSnoozeMinutes = modelData
                        }
                    }
                }
            }

            // Etkinlik: Hatırlatıcı + Bitişte bildir
            Text {
                visible: !root.draftAlarmOnly
                x: 0; y: 107; height: 14
                text: "Hatırlatıcı"
                color: "#8e8e93"
                font.family: root.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                verticalAlignment: Text.AlignVCenter
            }
            Repeater {
                model: root.alarmChoices
                Rectangle {
                    visible: !root.draftAlarmOnly
                    readonly property bool picked: root.draftReminder === modelData
                    x: (index % 2) * 117
                    y: 126 + Math.floor(index / 2) * 36
                    width: 111; height: 30; radius: 15
                    color: picked ? "#2A2A32"
                        : (reminderPillMouse.containsMouse ? "#1D1D22" : "#151518")
                    border.width: 0
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text {
                        anchors.centerIn: parent
                        text: root.alarmLabels[index]
                        color: parent.picked ? "#F5F5F7" : (reminderPillMouse.containsMouse ? "#D4D4D8" : "#9A9AA2")
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    MouseArea {
                        id: reminderPillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.cancelDeleteConfirm()
                            root.draftReminder = modelData
                        }
                    }
                }
            }
            Text {
                visible: !root.draftAlarmOnly
                x: 0; y: 200; width: 170; height: 24
                text: "Bitişte bildir"
                color: "#f2f2f7"
                font.family: root.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                verticalAlignment: Text.AlignVCenter
            }
            Rectangle {
                visible: !root.draftAlarmOnly
                x: 192; y: 202; width: 36; height: 20; radius: 10
                color: root.draftNotifyEnd ? "#f2f2f7" : "#2c2c2e"
                Behavior on color { ColorAnimation { duration: 160 } }
                Rectangle {
                    x: root.draftNotifyEnd ? 19 : 3
                    y: 3; width: 14; height: 14; radius: 7
                    color: root.draftNotifyEnd ? "#000000" : "#71717A"
                    Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                }
            }
            MouseArea {
                visible: !root.draftAlarmOnly
                x: 0; y: 200; width: parent.width; height: 24
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.cancelDeleteConfirm()
                    root.draftNotifyEnd = !root.draftNotifyEnd
                }
            }
        }

        // ===== ALT SOL: 356 × 36 (x:20 y:311) — tekrar altlığı ====
        Item {
            x: 20; y: 311; width: 356; height: 36

            // Haftalık: 7 gün çemberi (298px, tam ortalı)
            Row {
                visible: root.draftRepeat === "weekly"
                x: 29; y: 1; spacing: 10
                Repeater {
                    model: 7
                    Rectangle {
                        readonly property bool picked: (root.draftDays || []).indexOf(index) >= 0
                        width: 34; height: 34; radius: 17
                        color: picked ? "#F5F5F7"
                            : (dayCircleMouse.containsMouse ? "#202026" : "#16161A")
                        border.width: 0
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Text {
                            anchors.centerIn: parent
                            text: root.weekdaysShort[index]
                            color: parent.picked ? "#09090B"
                                : (dayCircleMouse.containsMouse ? "#D4D4D8" : "#8E8E93")
                            font.family: root.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            id: dayCircleMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._toggleDraftDay(index)
                        }
                    }
                }
            }

            // Aylık: gün seçici adımlayıcı
            Rectangle {
                visible: root.draftRepeat === "monthly"
                x: 78; y: 1; width: 200; height: 34; radius: 17
                color: "#16161A"
                border.width: 0
                Rectangle {
                    x: 6; y: 4; width: 26; height: 26; radius: 13
                    color: minusMouse.containsMouse ? "#202026" : "transparent"
                    border.width: 0
                    Text {
                        anchors.centerIn: parent; text: "−"
                        color: minusMouse.containsMouse ? "#D4D4D8" : "#8E8E93"
                        font.family: root.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                    }
                    MouseArea {
                        id: minusMouse; anchors.fill: parent; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.cancelDeleteConfirm()
                            root.draftMonthDay = Math.max(1, root.draftMonthDay - 1)
                        }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 0; height: 34; width: 116
                    text: "Her ayın " + root.draftMonthDay + ". günü"
                    color: "#8E8E93"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                Rectangle {
                    x: parent.width - 6 - 26; y: 4; width: 26; height: 26; radius: 13
                    color: plusMouse.containsMouse ? "#202026" : "transparent"
                    border.width: 0
                    Text {
                        anchors.centerIn: parent; text: "+"
                        color: plusMouse.containsMouse ? "#D4D4D8" : "#8E8E93"
                        font.family: root.fontFamily; font.pixelSize: 11; font.weight: Font.Medium
                    }
                    MouseArea {
                        id: plusMouse; anchors.fill: parent; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.cancelDeleteConfirm()
                            root.draftMonthDay = Math.min(31, root.draftMonthDay + 1)
                        }
                    }
                }
            }

            // Günlük / tek seferlik açıklama kapsülleri
            Rectangle {
                visible: root.draftRepeat === "daily" || root.draftRepeat === "none"
                anchors.centerIn: parent
                height: 34; radius: 17
                width: repeatCaptionRow.implicitWidth + 28
                color: "#16161A"
                border.width: 0
                Row {
                    id: repeatCaptionRow
                    anchors.centerIn: parent
                    spacing: 7
                    Rectangle {
                        visible: root.draftRepeat === "daily"
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6; height: 6; radius: 3
                        color: "#8E8E93"
                    }
                    Text {
                        text: root.draftRepeat === "daily"
                            ? "Her gün aynı saatte tekrarlanır"
                            : "Tek seferlik · tekrar yok"
                        color: "#8e8e93"
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }
            }
        }

        // ===== ALT SAĞ: 228 × 36 (x:392 y:311) — butonlar =======
        Item {
            x: 392; y: 311; width: 228; height: 36
            Rectangle {
                x: 0; y: 0; width: 110; height: 36; radius: 18
                color: cancelMouse.containsMouse ? "#1D1D22" : "#151518"
                border.width: 0
                Behavior on color { ColorAnimation { duration: 130 } }
                Text {
                    anchors.centerIn: parent
                    text: "İptal"
                    color: cancelMouse.containsMouse ? "#D4D4D8" : "#9A9AA2"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: cancelMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.closePanel()
                }
            }
            Rectangle {
                x: 118; y: 0; width: 110; height: 36; radius: 18
                readonly property bool canSave: root.draftTitle.trim() !== ""
                color: canSave ? "#F5F5F7" : "#18181C"
                border.width: 0
                Behavior on color { ColorAnimation { duration: 150 } }
                Text {
                    anchors.centerIn: parent
                    text: "Kaydet"
                    color: parent.canSave ? "#09090B" : "#52525B"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: parent.canSave ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (parent.canSave) root.saveDraft()
                }
            }
        }
    }

    // ---- sağ üst morph kontroller: alarm + / kapat × ------------
    Item {
        id: topRightControls
        x: 0; y: 0; width: 640; height: 64
        z: 100

        Rectangle {
            id: alarmTopBtn
            readonly property bool alarmModeOpen: root.addOpen && root.draftAlarmOnly
            readonly property bool extraEditIcon: root.addOpen && root.editMode && !root.draftAlarmOnly
            x: alarmModeOpen ? 592 : (extraEditIcon ? 520 : 556)
            y: 21
            width: 28; height: 28; radius: 14
            opacity: extraEditIcon && root.confirmingDelete ? 0 : 1
            visible: opacity > 0.01
            enabled: opacity > 0.01
            color: alarmBtnMouse.containsMouse ? "#24242A" : "#1A1A1E"
            border.width: 0
            Behavior on x {
                NumberAnimation { duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.08 }
            }
            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

            ColorizedIcon {
                anchors.centerIn: parent
                opacity: alarmTopBtn.alarmModeOpen ? 0 : 1
                visible: opacity > 0.01
                source: root.icons + "alarm-clock-symbolic.svg"
                iconSize: 15
                iconColor: root.accent
                Behavior on opacity { NumberAnimation { duration: 130 } }
            }
            ColorizedIcon {
                anchors.centerIn: parent
                opacity: alarmTopBtn.alarmModeOpen ? 1 : 0
                visible: opacity > 0.01
                source: root.icons + "plus-symbolic.svg"
                iconSize: 16
                iconColor: "#E4E4E7"
                rotation: 45
                Behavior on opacity { NumberAnimation { duration: 130 } }
            }
            MouseArea {
                id: alarmBtnMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.addOpen && root.draftAlarmOnly)
                        root.closePanel()
                    else
                        root.openAddAlarm()
                }
            }
        }

        Rectangle {
            id: plusTopBtn
            readonly property bool eventModeOpen: root.addOpen && !root.draftAlarmOnly
            x: 592; y: 21
            width: 28; height: 28; radius: 14
            opacity: root.addOpen && root.draftAlarmOnly ? 0 : 1
            visible: opacity > 0.01
            enabled: opacity > 0.01
            scale: root.addOpen && root.draftAlarmOnly ? 0.82 : 1
            rotation: eventModeOpen ? 45 : 0
            color: addMouse.containsMouse ? "#24242A" : "#1A1A1E"
            border.width: 0
            Behavior on rotation {
                NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.12 }
            }
            Behavior on color { ColorAnimation { duration: 140 } }
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on scale {
                NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
            }
            ColorizedIcon {
                anchors.centerIn: parent
                source: root.icons + "plus-symbolic.svg"
                iconSize: 16
                iconColor: plusTopBtn.eventModeOpen ? "#E4E4E7" : root.accent
            }
            MouseArea {
                id: addMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.addOpen && !root.draftAlarmOnly)
                        root.closePanel()
                    else if (!root.addOpen)
                        root.openAdd()
                }
            }
        }

        // Düzenleme modu: X'in 8 px solunda çöp kutusu butonu
        Rectangle {
            id: deleteTopBtn
            visible: root.addOpen && root.editMode && !root.confirmingDelete
            x: 556; y: 21
            width: 28; height: 28; radius: 14
            color: deleteHover.containsMouse ? "#291616" : "#1A1A1E"
            border.width: 0
            Behavior on color { ColorAnimation { duration: 120 } }
            ColorizedIcon {
                anchors.centerIn: parent
                source: root.icons + "trash-symbolic.svg"
                iconSize: 14
                iconColor: deleteHover.containsMouse ? "#F87171" : "#8E8E93"
                Behavior on iconColor { ColorAnimation { duration: 120 } }
            }
            MouseArea {
                id: deleteHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.beginDeleteConfirm()
                ToolTip {
                    visible: deleteHover.containsMouse && !root.confirmingDelete
                    delay: 450
                    text: "Sil"
                }
            }
        }

        // Onay kapsülü: sağ kenarı X'in 8 px soluna sabit, sola doğru açılır
        Rectangle {
            id: deleteConfirmCapsule
            readonly property bool active: root.addOpen && root.editMode && root.confirmingDelete
            visible: opacity > 0.01
            enabled: active
            x: 584 - width
            y: 21
            width: active ? confirmRow.implicitWidth + 13 : 0
            height: 28; radius: 14
            color: "#18181C"
            border.width: 0
            clip: true
            opacity: active ? 1 : 0
            Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onWheel: (wheel) => wheel.accepted = true
                onClicked: (mouse) => mouse.accepted = true
            }
            Row {
                id: confirmRow
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Silinsin mi?"
                    color: "#D4D4D8"
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                Rectangle {
                    readonly property bool hovered: cancelDeleteMouse.containsMouse
                    width: cancelDeleteLabel.implicitWidth + 24
                    height: 22; radius: 11
                    color: hovered ? "#2F2F36" : "#26262D"
                    border.width: 0
                    Behavior on color { ColorAnimation { duration: 110 } }
                    Text {
                        id: cancelDeleteLabel
                        anchors.centerIn: parent
                        text: "Vazgeç"
                        color: "#E4E4E7"
                        font.family: root.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                    MouseArea {
                        id: cancelDeleteMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        Accessible.role: Accessible.Button
                        Accessible.name: "Silmekten vazgeç"
                        onClicked: root.cancelDeleteConfirm()
                    }
                }
                Rectangle {
                    readonly property bool hovered: confirmDeleteMouse.containsMouse
                    width: confirmDeleteLabel.implicitWidth + 26
                    height: 22; radius: 11
                    color: hovered ? "#452020" : "#3B1A1A"
                    border.width: 0
                    Behavior on color { ColorAnimation { duration: 110 } }
                    Text {
                        id: confirmDeleteLabel
                        anchors.centerIn: parent
                        text: "Sil"
                        color: "#FCA5A5"
                        font.family: root.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: confirmDeleteMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        Accessible.role: Accessible.Button
                        Accessible.name: "Silmeyi onayla"
                        onClicked: root.removeEditing()
                    }
                }
            }
        }

        Timer {
            id: deleteConfirmTimer
            interval: 5000
            repeat: false
            onTriggered: root.cancelDeleteConfirm()
        }
    }

    // Ortak kapatma çentiği: Gün/Ay ve tüm düzenleme modlarında doğrudan kökte.
    PopupGrabHandle {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        onClicked: root.closeFromGrabHandle()
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.addOpen
        onActivated: {
            if (root.confirmingDelete) root.cancelDeleteConfirm()
            else root.closePanel()
        }
    }

    onAddOpenChanged: {
        root.cancelDeleteConfirm()
        if (addOpen) {
            Qt.callLater(function() {
                syncTumblers()
                if (titleInput) {
                    titleInput.text = root.draftTitle
                    titleInput.forceActiveFocus()
                }
            })
        } else {
            editingId = -1
            draftColorOpen = false
        }
    }
}
