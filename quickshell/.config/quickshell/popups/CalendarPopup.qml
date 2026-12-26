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
    property bool deleteArmed: false
    property string draftTitle: ""
    property string draftTime: "12:00"
    property string draftEnd: "13:00"
    property bool draftAllDay: false
    property string draftRepeat: "none"
    property int draftReminder: 15          // -1 = hatırlatıcı yok
    property bool draftNotifyEnd: true      // etkinlik bitince bildirim
    property string draftColor: "#E6E6E6"

    readonly property var repeatChoices: ["none", "daily", "weekly", "monthly"]
    readonly property var repeatLabels: ["Yok", "Her gün", "Her hafta", "Her ay"]
    readonly property var alarmChoices: [-1, 0, 15, 60]
    readonly property var alarmLabels: ["Yok", "Zamanında", "15 dk", "1 saat"]
    readonly property var eventColors: ["#E6E6E6", "#63B3ED", "#68D391", "#F6AD55", "#F87171"]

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
        return eventColors[0]
    }
    function eventColor(ev) {
        return normalizeColor(ev ? ev.color : "")
    }
    function hasReminder(ev) {
        return !!ev && ev.alarm !== false && ev.remindBefore !== undefined && ev.remindBefore !== null
    }
    function reminderText(min) {
        var m = parseInt(min) || 0
        if (m < 0) return ""
        if (m === 0) return "zamanında"
        if (m === 60) return "1 saat önce"
        return m + " dk önce"
    }
    function repeatText(rep) {
        if (rep === "daily") return "her gün"
        if (rep === "weekly") return "her hafta"
        if (rep === "monthly") return "her ay"
        return ""
    }
    function metaText(ev) {
        if (!ev) return ""
        var bits = []
        if (hasReminder(ev)) bits.push(reminderText(ev.remindBefore))
        if (ev.repeat && ev.repeat !== "none") bits.push("↻ " + repeatText(ev.repeat))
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
        if (entry.allDay) return "Tüm gün"
        var ev = entry.ev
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
            var e = Math.round(timeFloat(eventEnd(ev)) * 60)
            var crosses = e <= s
            var endAbs = crosses ? e + 1440 : e
            out.push({
                ev: ev,
                startMin: Math.max(0, Math.min(1440, s)),
                endMin: Math.max(0, Math.min(1440, endAbs)),
                contPrev: false,
                contNext: endAbs > 1440
            })
        }
        // Dünden gelen gece yarısı devamı
        var prev = addDays(d, -1)
        var prevList = CalendarService.eventsFor(prev)
        for (var j = 0; j < prevList.length; j++) {
            var pev = prevList[j]
            if (pev.allDay) continue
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
        startHourTumbler.value = hourOf(draftTime)
        startMinuteTumbler.value = minuteOf(draftTime)
        endHourTumbler.value = hourOf(draftEnd)
        endMinuteTumbler.value = minuteOf(draftEnd)
    }

    function openAdd() {
        editingId = -1
        editingDate = selectedDate
        deleteArmed = false
        draftTitle = ""
        draftTime = defaultStart()
        draftEnd = plusHour(draftTime)
        draftAllDay = false
        draftRepeat = "none"
        draftReminder = 15
        draftNotifyEnd = true
        draftColor = eventColors[0]
        addOpen = true
        Qt.callLater(function() {
            syncTumblers()
            if (titleInput) {
                titleInput.text = root.draftTitle
                titleInput.forceActiveFocus()
            }
        })
    }

    function openEvent(ev) {
        if (!ev) return
        editingId = ev.id
        editingDate = dateFromKey(ev.date)
        deleteArmed = false
        draftTitle = ev.title || ""
        draftTime = ev.time || "12:00"
        draftEnd = ev.endTime || plusHour(draftTime)
        draftAllDay = !!ev.allDay
        draftRepeat = ev.repeat || "none"
        draftReminder = ev.alarm === false ? -1 : (ev.remindBefore !== undefined ? ev.remindBefore : 15)
        draftNotifyEnd = !!ev.notifyEnd
        draftColor = normalizeColor(ev.color)
        addOpen = true
        Qt.callLater(function() {
            syncTumblers()
            if (titleInput) {
                titleInput.text = root.draftTitle
                titleInput.forceActiveFocus()
            }
        })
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
        var allDay = draftAllDay
        var start = allDay ? "00:00" : normalizeTime(draftTime)
        var end = allDay ? "23:59" : normalizeTime(draftEnd)
        var data = {
            title: title,
            time: start,
            endTime: end,
            allDay: allDay,
            repeat: draftRepeat,
            alarm: draftReminder >= 0,
            remindBefore: draftReminder < 0 ? 0 : draftReminder,
            notifyEnd: draftNotifyEnd,
            color: normalizeColor(draftColor),
            reminded: false,
            lastReminded: "",
            endNotified: false,
            lastEndNotified: ""
        }
        if (editMode) {
            CalendarService.updateEvent(editingId, data)
        } else {
            CalendarService.addEvent(selectedDate, start, title,
                data.remindBefore, data.color, {
                    endTime: end,
                    allDay: allDay,
                    repeat: data.repeat,
                    alarm: data.alarm,
                    notifyEnd: data.notifyEnd
                })
        }
        addOpen = false
    }

    function removeEditing() {
        if (!editMode) return
        CalendarService.removeEvent(editingId)
        addOpen = false
    }

    function closePanel() {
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
    Rectangle {
        x: 196; y: 14; width: 248; height: 32; radius: 16
        color: root.chipBg
    }
    Rectangle {
        id: segPill
        readonly property int tabIndex: root.viewMode === 1 ? 0 : 1
        x: 199 + tabIndex * root.tabW
        y: 17; width: root.tabW; height: 26; radius: 13
        color: root.accentFill
        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
    Repeater {
        model: ["Gün", "Ay"]
        Item {
            readonly property int mode: index === 0 ? 1 : 0
            x: 199 + index * root.tabW
            y: 17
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

    Rectangle {
        x: 596; y: 16; width: 28; height: 28; radius: 14
        color: root.addOpen ? root.accentFill
            : (addMouse.containsMouse ? root.raised2 : root.chipBg)
        Behavior on color { ColorAnimation { duration: 120 } }
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + "plus-symbolic.svg"
            iconSize: 14
            iconColor: root.addOpen ? root.onAccent : root.accent
        }
        MouseArea {
            id: addMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openAdd()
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
        readonly property bool hasReminder: root.hasReminder(ev)
        readonly property bool repeats: !!(ev && ev.repeat && ev.repeat !== "none")
        readonly property bool hasMeta: hasReminder || repeats
        readonly property real laneW: root.gridWidth / ((entry && entry.lanes > 0) ? entry.lanes : 1)
        readonly property real cardH: Math.max(16, ((endMin - startMin) / 60) * root.rowH - 2)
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

        // kısa kart: tek satır (saat + başlık)
        Text {
            visible: !card.tall && card.width >= 84
            x: 8; width: 34; height: parent.height
            text: root.entryStartLabel(card.entry)
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 8
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        Text {
            visible: !card.tall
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
            visible: card.tall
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
            visible: card.tall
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
            visible: card.showMeta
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
        readonly property bool hasReminder: root.hasReminder(ev)
        readonly property bool repeats: !!(ev && ev.repeat && ev.repeat !== "none")
        readonly property bool hasMeta: hasReminder || repeats
        width: 212
        height: hasMeta ? 66 : 54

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
            visible: mcard.hasMeta
            x: 12; y: 46
            source: root.icons + (mcard.hasReminder ? "bell-symbolic.svg" : "repeat-symbolic.svg")
            iconSize: 9
            iconColor: root.accent
        }
        Text {
            visible: mcard.hasMeta
            x: 25; y: 45; width: parent.width - 37; height: 13
            text: root.metaText(mcard.ev)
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

    // ---- anında tepki veren saat/dakika tekerleği ----------------
    component TimeWheel: Item {
        id: wheel
        property int value: 0
        property int maximum: 59
        property bool wrap: true
        signal changed(int value)
        property real _glide: 0
        property real _wheelAccum: 0
        property double _lastWheelStep: 0
        implicitWidth: 40
        implicitHeight: 60

        function modv(v) {
            var n = maximum + 1
            return ((v % n) + n) % n
        }
        function labelFor(v) {
            var x = wrap ? modv(v) : Math.max(0, Math.min(maximum, v))
            return String(x).padStart(2, "0")
        }
        function step(delta) {
            var nv = wrap ? modv(value + delta) : Math.max(0, Math.min(maximum, value + delta))
            if (nv !== value) {
                // Sakin OutCubic oturma: değer yönünde birkaç piksel kayıp yumuşakça oturur
                glideAnim.stop()
                wheel._glide = delta > 0 ? -2 : 2
                glideAnim.from = wheel._glide
                glideAnim.to = 0
                glideAnim.start()
                value = nv
                changed(nv)
            }
        }

        NumberAnimation {
            id: glideAnim
            target: wheel
            property: "_glide"
            duration: 190
            easing.type: Easing.OutCubic
        }

        Text {
            width: parent.width; height: 20; y: 0 + wheel._glide
            text: wheel.labelFor(wheel.value - 1)
            color: root.text2
            opacity: 0.4
            font.family: root.fontFamily
            font.pixelSize: 13
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            width: parent.width; height: 20; y: 20 + wheel._glide
            text: wheel.labelFor(wheel.value)
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: 16
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            width: parent.width; height: 20; y: 40 + wheel._glide
            text: wheel.labelFor(wheel.value + 1)
            color: root.text2
            opacity: 0.4
            font.family: root.fontFamily
            font.pixelSize: 13
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            property real lastY: 0
            property bool dragged: false
            onPressed: (mouse) => { lastY = mouse.y; dragged = false }
            onPositionChanged: (mouse) => {
                if (!pressed) return
                var dy = mouse.y - lastY
                if (Math.abs(dy) >= 16) {
                    wheel.step(dy > 0 ? -1 : 1)
                    lastY += (dy > 0 ? 16 : -16)
                    dragged = true
                }
            }
            onClicked: (mouse) => {
                if (dragged) return
                if (mouse.y < 20) wheel.step(-1)
                else if (mouse.y > 40) wheel.step(1)
            }
            onWheel: (event) => {
                var ay = event.angleDelta ? event.angleDelta.y : 0
                var py = event.pixelDelta ? event.pixelDelta.y : 0
                if (Math.abs(ay) >= 60) {
                    var t = Date.now()
                    if (t - wheel._lastWheelStep >= 80) {
                        wheel._lastWheelStep = t
                        wheel._wheelAccum = 0
                        wheel.step(ay > 0 ? -1 : 1)
                    }
                } else {
                    var d = ay !== 0 ? ay : py
                    if (d !== 0) {
                        wheel._wheelAccum += d
                        if (Math.abs(wheel._wheelAccum) >= 60) {
                            var t2 = Date.now()
                            if (t2 - wheel._lastWheelStep >= 70) {
                                wheel._lastWheelStep = t2
                                wheel.step(wheel._wheelAccum > 0 ? -1 : 1)
                                wheel._wheelAccum = 0
                            }
                        }
                    }
                }
                event.accepted = true
            }
        }
    }

    // ---- yerinde etkinlik düzenleyici (640×360 native düzen) ----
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

        // başlık
        Text {
            anchors.left: parent.left; anchors.leftMargin: 24
            anchors.top: parent.top; anchors.topMargin: 14
            anchors.right: closeBtn.left; anchors.rightMargin: 12
            height: 24
            text: root.editMode ? "Etkinlik Detayı" : "Yeni Etkinlik"
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: 18
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        Text {
            anchors.left: parent.left; anchors.leftMargin: 24
            anchors.top: parent.top; anchors.topMargin: 40
            anchors.right: parent.right; anchors.rightMargin: 24
            height: 16
            text: root.formatFullDate(root.editMode ? root.editingDate : root.selectedDate)
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 12
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        Rectangle {
            id: closeBtn
            anchors.right: parent.right; anchors.rightMargin: 24
            anchors.top: parent.top; anchors.topMargin: 14
            width: 30; height: 30; radius: 15
            color: closeMouse.containsMouse ? root.raised2 : root.raised
            Behavior on color { ColorAnimation { duration: 120 } }
            Text {
                anchors.centerIn: parent
                text: "×"
                color: closeMouse.containsMouse ? root.textMain : root.text2
                font.family: root.fontFamily
                font.pixelSize: 20
            }
            MouseArea {
                id: closeMouse
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closePanel()
            }
        }
        Rectangle {
            anchors.left: parent.left; anchors.leftMargin: 24
            anchors.right: parent.right; anchors.rightMargin: 24
            anchors.top: parent.top; anchors.topMargin: 64
            height: 1
            color: root.borderSoft
        }

        // ---- sol sütun: başlık, saatler, tüm gün, renk ----
        Item {
            id: leftCol
            x: 24; y: 78
            width: 352; height: 264

            Rectangle {
                x: 0; y: 0; width: parent.width; height: 44; radius: 22
                color: titleInput.activeFocus ? root.raised2 : root.raised
                Behavior on color { ColorAnimation { duration: 140 } }
                TextInput {
                    id: titleInput
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    color: root.textMain
                    font.family: root.fontFamily
                    font.pixelSize: 15
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    maximumLength: 80
                    onTextChanged: root.draftTitle = text
                    onAccepted: root.saveDraft()
                    Keys.onEscapePressed: (event) => { root.addOpen = false; event.accepted = true }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Etkinlik başlığı..."
                        color: root.text3
                        font.family: root.fontFamily
                        font.pixelSize: 15
                        visible: titleInput.text === ""
                    }
                }
            }

            Rectangle {
                x: 0; y: 56; width: parent.width; height: 140; radius: 20
                color: root.raised

                Text {
                    x: 64; y: 10; width: 120; height: 14
                    text: "Başlangıç"
                    color: root.text2
                    font.family: root.fontFamily
                    font.pixelSize: 11
                }
                Text {
                    x: 194; y: 10; width: 80; height: 14
                    text: "Bitiş"
                    color: root.text2
                    font.family: root.fontFamily
                    font.pixelSize: 11
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 8
                    width: Math.max(48, durBadgeText.implicitWidth + 20)
                    height: 22; radius: 11
                    color: root.raised2
                    Text {
                        id: durBadgeText
                        anchors.centerIn: parent
                        text: (root.draftEndNextDay && !root.draftAllDay ? "+1 gün · " : "") + root.draftDurationText
                        color: root.text2
                        font.family: root.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }

                Rectangle {
                    x: 58; y: 45; width: 106; height: 22; radius: 11
                    color: root.raised2
                    opacity: root.draftAllDay ? 0.35 : 1
                }
                TimeWheel {
                    id: startHourTumbler
                    x: 64; y: 26; width: 40; height: 60
                    maximum: 23
                    enabled: !root.draftAllDay
                    opacity: root.draftAllDay ? 0.35 : 1
                    onChanged: (v) => {
                        root.draftTime = root.pad(v) + ":" + root.pad(startMinuteTumbler.value)
                    }
                }
                Text {
                    x: 104; y: 26; width: 14; height: 60
                    text: ":"
                    color: root.text3
                    font.family: root.fontFamily
                    font.pixelSize: 15
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    opacity: root.draftAllDay ? 0.35 : 1
                }
                TimeWheel {
                    id: startMinuteTumbler
                    x: 118; y: 26; width: 40; height: 60
                    maximum: 59
                    enabled: !root.draftAllDay
                    opacity: root.draftAllDay ? 0.35 : 1
                    onChanged: (v) => {
                        root.draftTime = root.pad(startHourTumbler.value) + ":" + root.pad(v)
                    }
                }

                Text {
                    x: 164; y: 45; width: 24; height: 22
                    text: "→"
                    color: root.text3
                    font.family: root.fontFamily
                    font.pixelSize: 15
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                Rectangle {
                    x: 188; y: 45; width: 106; height: 22; radius: 11
                    color: root.raised2
                    opacity: root.draftAllDay ? 0.35 : 1
                }
                TimeWheel {
                    id: endHourTumbler
                    x: 194; y: 26; width: 40; height: 60
                    maximum: 23
                    enabled: !root.draftAllDay
                    opacity: root.draftAllDay ? 0.35 : 1
                    onChanged: (v) => {
                        root.draftEnd = root.pad(v) + ":" + root.pad(endMinuteTumbler.value)
                    }
                }
                Text {
                    x: 234; y: 26; width: 14; height: 60
                    text: ":"
                    color: root.text3
                    font.family: root.fontFamily
                    font.pixelSize: 15
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    opacity: root.draftAllDay ? 0.35 : 1
                }
                TimeWheel {
                    id: endMinuteTumbler
                    x: 248; y: 26; width: 40; height: 60
                    maximum: 59
                    enabled: !root.draftAllDay
                    opacity: root.draftAllDay ? 0.35 : 1
                    onChanged: (v) => {
                        root.draftEnd = root.pad(endHourTumbler.value) + ":" + root.pad(v)
                    }
                }

                Rectangle {
                    x: 18; y: 96; width: parent.width - 36; height: 1
                    color: root.borderSoft
                }
                Text {
                    x: 18; y: 97; width: 160; height: 30
                    text: "Tüm gün"
                    color: root.draftAllDay ? root.textMain : root.text2
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.weight: root.draftAllDay ? Font.DemiBold : Font.Normal
                    verticalAlignment: Text.AlignVCenter
                }
                Rectangle {
                    x: 296; y: 103; width: 38; height: 20; radius: 10
                    color: root.draftAllDay ? root.accentFill : "#262628"
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Rectangle {
                        x: root.draftAllDay ? 18 : 2
                        y: 2; width: 16; height: 16; radius: 8
                        color: root.draftAllDay ? root.onAccent : root.text2
                        Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    }
                }
                MouseArea {
                    x: 0; y: 96; width: parent.width; height: 36
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.draftAllDay = !root.draftAllDay
                }
            }

            // renk seçici
            Text {
                x: 0; y: 234; width: 44; height: 28
                text: "Renk"
                color: root.text2
                font.family: root.fontFamily
                font.pixelSize: 11
                verticalAlignment: Text.AlignVCenter
            }
            Row {
                x: 48; y: 234; spacing: 8
                Repeater {
                    model: root.eventColors
                    Item {
                        width: 28; height: 28
                        readonly property bool picked: root.draftColor === modelData
                        Rectangle {
                            anchors.centerIn: parent
                            width: 26; height: 26; radius: 13
                            color: "transparent"
                            border.color: parent.picked ? root.textMain : "transparent"
                            border.width: 2
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 18; height: 18; radius: 9
                            color: modelData
                        }
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -2
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.draftColor = modelData
                        }
                    }
                }
            }

            // Sil (yalnızca düzenlemede, iki adımlı onay)
            Rectangle {
                x: 274; y: 234; width: 78; height: 28; radius: 14
                visible: root.editMode
                color: root.deleteArmed ? "#2C2C2F" : (delMouse.containsMouse ? root.raised2 : root.raised)
                Behavior on color { ColorAnimation { duration: 120 } }
                Text {
                    anchors.fill: parent
                    text: root.deleteArmed ? "Emin misin?" : "Sil"
                    color: root.deleteArmed ? root.textMain : root.text2
                    font.family: root.fontFamily
                    font.pixelSize: 10
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                MouseArea {
                    id: delMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.deleteArmed) root.removeEditing()
                        else {
                            root.deleteArmed = true
                            deleteArmTimer.restart()
                        }
                    }
                }
            }
            Timer {
                id: deleteArmTimer
                interval: 3000
                repeat: false
                onTriggered: root.deleteArmed = false
            }
        }

        // ---- sağ sütun: tekrar, hatırlatıcı, bitiş bildirimi, butonlar ----
        Item {
            id: rightCol
            anchors.right: parent.right
            anchors.rightMargin: 24
            anchors.top: parent.top
            anchors.topMargin: 78
            width: 216; height: 264

            Text {
                x: 0; y: 0; width: parent.width; height: 14
                text: "Tekrar"
                color: root.text2
                font.family: root.fontFamily
                font.pixelSize: 11
            }
            Repeater {
                model: root.repeatChoices
                Rectangle {
                    readonly property bool picked: root.draftRepeat === modelData
                    x: (index % 2) * 112
                    y: 18 + Math.floor(index / 2) * 34
                    width: 104; height: 30; radius: 15
                    color: picked ? "#2C2C2F" : (chipMouse.containsMouse ? root.raised2 : root.raised)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text {
                        anchors.fill: parent
                        text: root.repeatLabels[index]
                        color: parent.picked ? root.textMain : root.text2
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.weight: parent.picked ? Font.DemiBold : Font.Normal
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.draftRepeat = modelData
                    }
                }
            }

            Text {
                x: 0; y: 92; width: parent.width; height: 14
                text: "Hatırlatıcı"
                color: root.text2
                font.family: root.fontFamily
                font.pixelSize: 11
            }
            Repeater {
                model: root.alarmChoices
                Rectangle {
                    readonly property bool picked: root.draftReminder === modelData
                    x: (index % 2) * 112
                    y: 110 + Math.floor(index / 2) * 34
                    width: 104; height: 30; radius: 15
                    color: picked ? "#2C2C2F" : (alarmMouse.containsMouse ? root.raised2 : root.raised)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Text {
                        anchors.fill: parent
                        text: root.alarmLabels[index]
                        color: parent.picked ? root.textMain : root.text2
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.weight: parent.picked ? Font.DemiBold : Font.Normal
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    MouseArea {
                        id: alarmMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.draftReminder = modelData
                    }
                }
            }

            Text {
                x: 0; y: 188; width: 160; height: 26
                text: "Bitişte bildir"
                color: root.draftNotifyEnd ? root.textMain : root.text2
                font.family: root.fontFamily
                font.pixelSize: 11
                font.weight: root.draftNotifyEnd ? Font.DemiBold : Font.Normal
                verticalAlignment: Text.AlignVCenter
            }
            Rectangle {
                x: 176; y: 190; width: 40; height: 22; radius: 11
                color: root.draftNotifyEnd ? root.accentFill : "#262628"
                Behavior on color { ColorAnimation { duration: 140 } }
                Rectangle {
                    x: root.draftNotifyEnd ? 20 : 2
                    y: 2; width: 18; height: 18; radius: 9
                    color: root.draftNotifyEnd ? root.onAccent : root.text2
                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                }
            }
            MouseArea {
                x: 0; y: 188; width: parent.width; height: 26
                cursorShape: Qt.PointingHandCursor
                onClicked: root.draftNotifyEnd = !root.draftNotifyEnd
            }

            Rectangle {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                width: 100; height: 32; radius: 16
                color: cancelMouse.containsMouse ? root.raised2 : root.raised
                Behavior on color { ColorAnimation { duration: 120 } }
                Text {
                    anchors.fill: parent
                    text: "İptal"
                    color: root.text2
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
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
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: 108; height: 32; radius: 16
                readonly property bool canSave: root.draftTitle.trim() !== ""
                color: canSave ? "#FFFFFF" : root.raised
                opacity: canSave ? 1.0 : 0.5
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Text {
                    anchors.fill: parent
                    text: root.editMode ? "Güncelle" : "Kaydet"
                    color: parent.canSave ? root.onAccent : root.text3
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.saveDraft()
                }
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.addOpen
        onActivated: root.closePanel()
    }

    onAddOpenChanged: {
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
            deleteArmed = false
        }
    }
}
