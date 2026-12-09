// ============================================================
// TAKVİM — 520×300 Dynamic Island görünümü (başlıksız)
// Daily / Week / Month · sağa açılan etkinlik formu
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

    readonly property color surface: "#0B0B0B"
    readonly property color raised: "#111111"
    readonly property color raised2: "#161616"
    readonly property color border: "#272727"
    readonly property color borderSoft: "#1A1A1A"
    readonly property color gridColor: "#171717"
    readonly property color textMain: "#FFFFFF"
    readonly property color text2: "#8E8E8E"
    readonly property color text3: "#5F5F5F"

    readonly property var monthsShort: ["OCA", "ŞUB", "MAR", "NİS", "MAY", "HAZ", "TEM", "AĞU", "EYL", "EKİ", "KAS", "ARA"]
    readonly property var monthsLong: ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]
    readonly property var weekdaysShort: ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]
    readonly property var weekdaysLong: ["Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi", "Pazar"]

    property int viewMode: 0
    property date selectedDate: new Date()
    property date monthView: new Date(selectedDate.getFullYear(), selectedDate.getMonth(), 1)
    property var now: new Date()

    // yeni etkinlik paneli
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
    property int draftReminder: 15          // -1 = alarm yok

    readonly property var repeatChoices: ["none", "daily", "weekly", "monthly"]
    readonly property var repeatLabels: ["Yok", "Her gün", "Her hafta", "Her ay"]
    readonly property var alarmChoices: [-1, 0, 15, 60]
    readonly property var alarmLabels: ["Yok", "Zamanında", "15 dk", "1 saat"]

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
    function eventDur(ev) {
        var s = timeFloat(ev ? ev.time : "12:00")
        var e = timeFloat(eventEnd(ev))
        return Math.max(0.5, e - s)
    }
    function overlapInfo(list, idx) {
        var ev = list && list[idx]
        if (!ev || ev.allDay) return { pos: 0, count: 1 }
        var s = timeFloat(ev.time)
        var e = s + eventDur(ev)
        var pos = 0
        var count = 1
        for (var i = 0; i < list.length; i++) {
            if (i === idx) continue
            var o = list[i]
            if (!o || o.allDay) continue
            var os = timeFloat(o.time)
            var oe = os + eventDur(o)
            if (s < oe && e > os) {
                count++
                if (i < idx) pos++
            }
        }
        return { pos: pos, count: count }
    }
    function formatDayMonth(d) { return d.getDate() + " " + monthsLong[d.getMonth()] }
    function formatDayMonthLong(d) {
        return d.getDate() + " " + monthsLong[d.getMonth()] + ", " + weekdaysLong[(d.getDay() + 6) % 7]
    }
    function formatFullDate(d) {
        return d.getDate() + " " + monthsLong[d.getMonth()] + " " + d.getFullYear() + ", " + weekdaysLong[(d.getDay() + 6) % 7]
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

    // ---- veri ----------------------------------------------------
    readonly property var selectedEvents: {
        var n = CalendarService.events.length
        return CalendarService.eventsFor(selectedDate)
    }
    function hasAllDay(list) {
        var l = list || []
        for (var i = 0; i < l.length; i++) if (l[i].allDay) return true
        return false
    }
    readonly property bool dayHasAllDay: hasAllDay(selectedEvents)
    readonly property bool weekHasAllDay: {
        for (var i = 0; i < 7; i++) {
            var d = weekDayDate(i)
            if (hasAllDay(CalendarService.eventsFor(d))) return true
        }
        return false
    }

    function hasEvents(d) {
        var n = CalendarService.events.length
        return CalendarService.eventsFor(d).length > 0
    }

    readonly property var weekStart: startOfWeek(selectedDate)
    readonly property int monthRows: Math.ceil(monthCells.length / 7)
    readonly property real monthDayW: 282 / 7
    readonly property real monthRowH: 170 / monthRows
    readonly property real monthCircle: monthRows >= 6 ? 20 : 24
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

    // ---- zaman çizelgesi ölçüleri --------------------------------
    readonly property real allDayPad: viewMode === 0 ? (dayHasAllDay ? 20 : 0)
        : (viewMode === 1 ? (weekHasAllDay ? 20 : 0) : 0)
    readonly property real rowH: (188 - allDayPad - 12) / 9
    readonly property real gridTop: 6
    readonly property real timeContentHeight: gridTop + 24 * rowH + 6
    readonly property real defaultScrollY: 9 * rowH
    readonly property real nowHour: now.getHours() + now.getMinutes() / 60

    function resetScroll() {
        if (dailyFlick) dailyFlick.contentY = defaultScrollY
        if (weekFlick) weekFlick.contentY = defaultScrollY
    }
    Component.onCompleted: Qt.callLater(resetScroll)
    onViewModeChanged: Qt.callLater(resetScroll)

    Timer {
        interval: 15000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    // ---- eylemler ------------------------------------------------
    function closeCalendar() { AppState.activePopup = "" }

    function defaultStart() {
        var h = now.getHours()
        var m = now.getMinutes()
        if (h >= 9 && h < 18) {
            var nh = m >= 30 ? h + 1 : h
            return pad(nh) + ":30"
        }
        return "12:00"
    }

    function dateFromKey(k) {
        var p = String(k || "").split("-")
        if (p.length !== 3) return new Date()
        return new Date(parseInt(p[0]), parseInt(p[1]) - 1, parseInt(p[2]))
    }

    function syncTumblers() {
        startHourTumbler.currentIndex = hourOf(draftTime)
        startMinuteTumbler.currentIndex = minuteOf(draftTime)
        endHourTumbler.currentIndex = hourOf(draftEnd)
        endMinuteTumbler.currentIndex = minuteOf(draftEnd)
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
        addOpen = true
        Qt.callLater(function() {
            syncTumblers()
            if (titleInput) {
                titleInput.text = root.draftTitle
                titleInput.forceActiveFocus()
            }
        })
    }

    function saveDraft() {
        var title = draftTitle.trim()
        if (title === "") {
            if (titleInput) titleInput.forceActiveFocus()
            return
        }
        var start = draftAllDay ? "00:00" : normalizeTime(draftTime)
        var end = draftAllDay ? "23:59" : normalizeTime(draftEnd)
        if (!draftAllDay && timeFloat(end) <= timeFloat(start)) end = plusHour(start)
        var data = {
            title: title,
            time: start,
            endTime: end,
            allDay: draftAllDay,
            repeat: draftRepeat,
            alarm: draftReminder >= 0,
            remindBefore: draftReminder < 0 ? 0 : draftReminder,
            color: "#D9D9D9",
            reminded: false,
            lastReminded: ""
        }
        if (editMode) {
            CalendarService.updateEvent(editingId, data)
        } else {
            CalendarService.addEvent(selectedDate, start, title,
                data.remindBefore, data.color, {
                    endTime: end,
                    allDay: data.allDay,
                    repeat: data.repeat,
                    alarm: data.alarm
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
    }

    // ---- üst segment + ekle butonu -------------------------------
    readonly property real tabW: (440 - 6) / 3

    Rectangle {
        x: 16; y: 12; width: 440; height: 32; radius: 16
        color: root.surface
        border.color: root.border; border.width: 1
    }
    Rectangle {
        id: segPill
        x: 19 + root.viewMode * root.tabW
        y: 15; width: root.tabW; height: 26; radius: 13
        color: "#FFFFFF"
        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
    Repeater {
        model: ["Daily", "Week", "Month"]
        Item {
            x: 19 + index * root.tabW
            y: 15
            width: root.tabW
            height: 26
            Text {
                anchors.fill: parent
                text: modelData
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: root.viewMode === index ? "#000000" : root.text2
                font.family: root.fontFamily
                font.pixelSize: 12
                font.weight: root.viewMode === index ? Font.DemiBold : Font.Medium
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.viewMode = index
            }
        }
    }

    Rectangle {
        x: 476; y: 14; width: 28; height: 28; radius: 14
        color: addMouse.containsMouse ? root.raised2 : root.surface
        border.color: root.border; border.width: 1
        ColorizedIcon {
            anchors.centerIn: parent
            source: root.icons + "plus-symbolic.svg"
            iconSize: 14
            iconColor: "#FFFFFF"
        }
        MouseArea {
            id: addMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.addOpen && !root.editMode) root.closePanel()
                else root.openAdd()
            }
        }
    }

    // ---- gün şeridi (Daily / Week) -------------------------------
    Item {
        x: 16; y: 52; width: 488; height: 50
        visible: root.viewMode < 2
        Repeater {
            model: 7
            Item {
                x: index * (488 / 7)
                width: 488 / 7
                height: 50
                property date dayDate: root.weekDayDate(index)
                property bool selected: root.sameDay(dayDate, root.selectedDate)

                Text {
                    x: 0; y: 0; width: parent.width; height: 12
                    text: root.weekdaysShort[index]
                    color: root.text2
                    font.family: root.fontFamily
                    font.pixelSize: 10
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                Rectangle {
                    visible: parent.selected
                    x: (parent.width - 26) / 2
                    y: 9; width: 26; height: 26; radius: 13
                    color: "#FFFFFF"
                }
                Text {
                    x: 0; y: 10; width: parent.width; height: 22
                    text: parent.dayDate.getDate()
                    color: parent.selected ? "#000000" : root.textMain
                    font.family: root.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                Rectangle {
                    visible: parent.selected
                    x: (parent.width - 3) / 2
                    y: 41; width: 3; height: 3; radius: 1.5
                    color: "#FFFFFF"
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
        x: 16; y: 102; width: 488; height: 1
        color: root.borderSoft
        visible: root.viewMode < 2
    }

    // ---- günlük ızgara (24 saat, 09–18 arası açılır) ------------
    Item {
        x: 0; y: 108; width: 520; height: 188
        visible: root.viewMode === 0
        clip: true

        // tüm gün etkinlikleri (sabit şerit)
        Row {
            x: 54; y: 0; spacing: 4
            visible: root.dayHasAllDay
            Repeater {
                model: root.selectedEvents
                Rectangle {
                    visible: modelData.allDay
                    width: Math.min(220, adText.implicitWidth + 16)
                    height: 15; radius: 4
                    color: allDayHover.hovered ? "#181818" : root.raised
                    border.color: root.border; border.width: 1
                    Text {
                        id: adText
                        anchors.centerIn: parent
                        text: "Tüm gün · " + modelData.title
                        color: root.textMain
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                    }
                    HoverHandler { id: allDayHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        acceptedButtons: Qt.LeftButton
                        onTapped: root.openEvent(modelData)
                    }
                }
            }
        }

        Flickable {
            id: dailyFlick
            x: 0; y: root.dayHasAllDay ? 20 : 0
            width: 520; height: 188 - y
            contentWidth: 520
            contentHeight: root.timeContentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Item {
                width: 520; height: root.timeContentHeight

                Repeater {
                    model: 24
                    Item {
                        Text {
                            x: 16; y: root.gridTop + index * root.rowH - 6
                            width: 30; height: 12
                            text: root.pad(index) + ":00"
                            color: root.text3
                            font.family: root.fontFamily
                            font.pixelSize: 9
                            horizontalAlignment: Text.AlignRight
                            verticalAlignment: Text.AlignVCenter
                        }
                        Rectangle {
                            x: 50; y: root.gridTop + index * root.rowH
                            width: 454; height: 1
                            color: index === 0 ? root.borderSoft : root.gridColor
                        }
                    }
                }
                Rectangle {
                    x: 50; y: root.gridTop + 24 * root.rowH
                    width: 454; height: 1
                    color: root.gridColor
                }

                Item {
                    visible: root.isToday(root.selectedDate)
                    y: root.gridTop + root.nowHour * root.rowH
                    Rectangle {
                        x: 43; y: -3.5; width: 7; height: 7; radius: 3.5
                        color: "#FFFFFF"
                    }
                    Rectangle {
                        x: 50; y: -0.5; width: 454; height: 1
                        color: "#FFFFFF"
                    }
                }

                Repeater {
                    model: root.selectedEvents
                    DailyEventCard { ev: modelData; idx: index }
                }
            }
        }

        // ince kaydırma çubuğu
        Rectangle {
            x: 511; y: dailyFlick.y; width: 3; height: dailyFlick.height
            radius: 1.5
            color: "#151515"
            visible: dailyFlick.contentHeight > dailyFlick.height
            Rectangle {
                x: 0; width: 3; radius: 1.5
                y: dailyFlick.visibleArea.yPosition * dailyFlick.height
                height: Math.max(24, dailyFlick.visibleArea.heightRatio * dailyFlick.height)
                color: "#5A5A5A"
            }
        }
    }

    // ---- haftalık ızgara (24 saat) -------------------------------
    Item {
        x: 0; y: 108; width: 520; height: 188
        visible: root.viewMode === 1
        clip: true

        // tüm gün şeridi (sabit)
        Item {
            x: 0; y: 0; width: 520; height: 20
            visible: root.weekHasAllDay
            Repeater {
                model: 7
                Item {
                    x: 50 + index * (454 / 7)
                    width: 454 / 7
                    height: 20
                    property date dayDate: root.weekDayDate(index)
                    property var allDays: {
                        var n = CalendarService.events.length
                        var list = CalendarService.eventsFor(dayDate)
                        var out = []
                        for (var i = 0; i < list.length; i++) if (list[i].allDay) out.push(list[i])
                        return out
                    }
                    Rectangle {
                        visible: parent.allDays.length > 0
                        x: 4; y: 0
                        width: 454 / 7 - 8; height: 15; radius: 4
                        color: weekAllDayHover.hovered ? "#181818" : root.raised
                        border.color: root.border; border.width: 1
                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 4
                            text: parent.parent.allDays.length > 0
                                ? parent.parent.allDays[0].title + (parent.parent.allDays.length > 1 ? " +" + (parent.parent.allDays.length - 1) : "")
                                : ""
                            color: root.textMain
                            font.family: root.fontFamily
                            font.pixelSize: 8
                            font.weight: Font.DemiBold
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }
                        HoverHandler { id: weekAllDayHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            acceptedButtons: Qt.LeftButton
                            onTapped: {
                                root.selectDate(parent.parent.dayDate)
                                if (parent.parent.allDays.length > 1) root.viewMode = 0
                                else if (parent.parent.allDays.length > 0) root.openEvent(parent.parent.allDays[0])
                            }
                        }
                    }
                }
            }
        }

        Flickable {
            id: weekFlick
            x: 0; y: root.weekHasAllDay ? 20 : 0
            width: 520; height: 188 - y
            contentWidth: 520
            contentHeight: root.timeContentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Item {
                width: 520; height: root.timeContentHeight

                Repeater {
                    model: 24
                    Item {
                        Text {
                            x: 16; y: root.gridTop + index * root.rowH - 6
                            width: 30; height: 12
                            text: root.pad(index) + ":00"
                            color: root.text3
                            font.family: root.fontFamily
                            font.pixelSize: 9
                            horizontalAlignment: Text.AlignRight
                            verticalAlignment: Text.AlignVCenter
                        }
                        Rectangle {
                            x: 50; y: root.gridTop + index * root.rowH
                            width: 454; height: 1
                            color: index === 0 ? root.borderSoft : root.gridColor
                        }
                    }
                }
                Rectangle {
                    x: 50; y: root.gridTop + 24 * root.rowH
                    width: 454; height: 1
                    color: root.gridColor
                }

                Repeater {
                    model: 8
                    Rectangle {
                        x: 50 + index * (454 / 7)
                        y: 0
                        width: 1
                        height: root.timeContentHeight
                        color: root.gridColor
                    }
                }

                Item {
                    visible: {
                        var t = new Date()
                        var ws = root.weekStart
                        var t0 = new Date(t.getFullYear(), t.getMonth(), t.getDate())
                        var w0 = new Date(ws.getFullYear(), ws.getMonth(), ws.getDate())
                        var diff = (t0 - w0) / 86400000
                        return diff >= 0 && diff < 7
                    }
                    y: root.gridTop + root.nowHour * root.rowH
                    Rectangle {
                        x: 43; y: -3.5; width: 7; height: 7; radius: 3.5
                        color: "#FFFFFF"
                    }
                    Rectangle {
                        x: 50; y: -0.5; width: 454; height: 1
                        color: "#FFFFFF"
                    }
                }

                Repeater {
                    model: 7
                    Item {
                        x: 50 + index * (454 / 7)
                        width: 454 / 7
                        height: root.timeContentHeight
                        property date dayDate: root.weekDayDate(index)
                        property var dayEvents: {
                            var n = CalendarService.events.length
                            return CalendarService.eventsFor(dayDate)
                        }
                        Repeater {
                            model: parent.dayEvents
                            WeekEventCard { ev: modelData; idx: index; colWidth: 454 / 7; list: parent.dayEvents; dayDate: parent.dayDate }
                        }
                    }
                }
            }
        }

        // ince kaydırma çubuğu
        Rectangle {
            x: 511; y: weekFlick.y; width: 3; height: weekFlick.height
            radius: 1.5
            color: "#151515"
            visible: weekFlick.contentHeight > weekFlick.height
            Rectangle {
                x: 0; width: 3; radius: 1.5
                y: weekFlick.visibleArea.yPosition * weekFlick.height
                height: Math.max(24, weekFlick.visibleArea.heightRatio * weekFlick.height)
                color: "#5A5A5A"
            }
        }
    }

    // ---- aylık görünüm -------------------------------------------
    Item {
        x: 0; y: 56; width: 520; height: 240
        visible: root.viewMode === 2

        Rectangle {
            x: 16; y: 0; width: 310; height: 240; radius: 14
            color: root.surface
            border.color: root.border; border.width: 1
        }
        Rectangle {
            x: 336; y: 0; width: 168; height: 240; radius: 14
            color: root.surface
            border.color: root.border; border.width: 1
        }

        Text {
            x: 30; y: 10; width: 50; height: 24
            text: root.monthsShort[root.monthView.getMonth()]
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: 18
            font.weight: Font.Bold
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            x: 74; y: 10; width: 60; height: 24
            text: root.monthView.getFullYear()
            color: "#6F6F6F"
            font.family: root.fontFamily
            font.pixelSize: 18
            verticalAlignment: Text.AlignVCenter
        }

        Rectangle {
            x: 252; y: 12; width: 26; height: 26; radius: 13
            color: root.raised2
            border.color: root.border; border.width: 1
            ColorizedIcon {
                anchors.centerIn: parent
                source: root.icons + "chevron-left-symbolic.svg"
                iconSize: 12
                iconColor: "#FFFFFF"
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.moveMonth(-1)
            }
        }
        Rectangle {
            x: 286; y: 12; width: 26; height: 26; radius: 13
            color: root.raised2
            border.color: root.border; border.width: 1
            ColorizedIcon {
                anchors.centerIn: parent
                source: root.icons + "chevron-left-symbolic.svg"
                iconSize: 12
                iconColor: "#FFFFFF"
                rotation: 180
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.moveMonth(1)
            }
        }

        Repeater {
            model: 7
            Text {
                x: 30 + index * root.monthDayW
                y: 42
                width: root.monthDayW
                height: 12
                text: root.weekdaysShort[index]
                color: root.text2
                font.family: root.fontFamily
                font.pixelSize: 9
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }

        Item {
            x: 30; y: 58; width: 282; height: 170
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
                        color: parent.selected ? "#FFFFFF" : "transparent"
                        border.color: parent.today && !parent.selected ? "#3A3A3A" : "transparent"
                        border.width: 1
                    }
                    Text {
                        anchors.fill: parent
                        text: modelData
                        color: parent.selected ? "#000000" : root.textMain
                        font.family: root.fontFamily
                        font.pixelSize: root.monthRows >= 6 ? 10 : 12
                        font.weight: Font.Medium
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    Rectangle {
                        visible: root.hasEvents(parent.dayDate)
                        x: (parent.width - 2.5) / 2
                        y: (parent.height + root.monthCircle) / 2 + 2
                        width: 2.5; height: 2.5; radius: 1.25
                        color: parent.selected ? "#000000" : "#8A8A8A"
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
            x: 350; y: 10; width: 140; height: 18
            text: root.isToday(root.selectedDate)
                ? "Bugün — " + root.formatDayMonth(root.selectedDate)
                : root.formatDayMonthLong(root.selectedDate)
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }

        Flickable {
            x: 350; y: 34; width: 140; height: 194
            contentWidth: 140
            contentHeight: monthEventColumn.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: monthEventColumn
                width: 140
                spacing: 6
                Repeater {
                    model: root.selectedEvents
                    MonthEventCard { ev: modelData }
                }
            }
        }
        Text {
            x: 350; y: 42; width: 140; height: 16
            visible: root.selectedEvents.length === 0
            text: "Etkinlik yok"
            color: root.text3
            font.family: root.fontFamily
            font.pixelSize: 10
            horizontalAlignment: Text.AlignHCenter
        }
    }

    // ---- etkinlik kartları ---------------------------------------
    component DailyEventCard: Item {
        property var ev: null
        property int idx: 0
        readonly property var oi: root.overlapInfo(root.selectedEvents, idx)
        readonly property int opos: oi.pos
        readonly property int ocount: Math.max(1, oi.count)
        readonly property real startH: root.timeFloat(ev ? ev.time : "12:00")
        readonly property real dur: root.eventDur(ev)
        readonly property bool hasReminder: ev && ev.alarm !== false && ev.remindBefore !== undefined
        readonly property bool repeats: ev && ev.repeat && ev.repeat !== "none"
        visible: ev && !ev.allDay && startH >= 0 && startH < 24
        x: 54 + opos * (450 / ocount)
        y: root.gridTop + startH * root.rowH
        width: 450 / ocount - 4
        height: Math.max(hasReminder ? 44 : 22, dur * root.rowH)

        Rectangle {
            anchors.fill: parent
            radius: parent.hasReminder ? 8 : 6
            color: dHover.hovered ? "#181818" : root.raised
            border.color: dHover.hovered ? "#3A3A3A" : root.border
            border.width: 1
            Behavior on color { ColorAnimation { duration: 80 } }
        }
        Rectangle {
            visible: parent.hasReminder
            x: 8; y: 7; width: 2; height: parent.height - 14; radius: 1
            color: "#B9B9B9"
        }
        ColorizedIcon {
            visible: parent.hasReminder
            x: 16; y: 8
            source: root.icons + "bell-symbolic.svg"
            iconSize: 11
            iconColor: "#B9B9B9"
        }
        Text {
            x: parent.hasReminder ? 30 : 8
            y: parent.hasReminder ? 5 : 0
            width: 80; height: parent.hasReminder ? 12 : parent.height
            text: parent.ev ? (parent.ev.time + "–" + root.eventEnd(parent.ev)) : ""
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 9
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        Text {
            x: parent.hasReminder ? 30 : 96
            y: parent.hasReminder ? 18 : 0
            width: parent.hasReminder ? parent.width - 100 : parent.width - 104
            height: parent.hasReminder ? 14 : parent.height
            text: parent.ev ? parent.ev.title : ""
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: parent.hasReminder ? 11 : 10
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            visible: parent.hasReminder
            x: 30; y: 32; width: parent.width - 100; height: 10
            text: "• " + root.reminderText(parent.ev ? parent.ev.remindBefore : 0)
                + (parent.repeats ? " · " + root.repeatText(parent.ev.repeat) : "")
                + " hatırlat"
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 8
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            visible: parent.repeats && !parent.hasReminder
            anchors.right: parent.right
            anchors.rightMargin: 26
            anchors.verticalCenter: parent.verticalCenter
            text: "↻"
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 10
        }

        HoverHandler { id: dHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: root.openEvent(parent.ev)
        }
    }

    component WeekEventCard: Item {
        property var ev: null
        property var list: []
        property int idx: 0
        property date dayDate: new Date()
        property real colWidth: 64
        readonly property var oi: root.overlapInfo(list, idx)
        readonly property int opos: oi.pos
        readonly property int ocount: Math.max(1, oi.count)
        readonly property bool grouped: oi.count > 1
        readonly property real startH: root.timeFloat(ev ? ev.time : "12:00")
        readonly property real dur: root.eventDur(ev)
        readonly property bool hasReminder: ev && ev.alarm !== false && ev.remindBefore !== undefined
        readonly property bool repeats: ev && ev.repeat && ev.repeat !== "none"
        visible: ev && !ev.allDay && startH >= 0 && startH < 24 && (!grouped || opos === 0)
        x: grouped ? 4 : 4 + opos * ((colWidth - 8) / ocount)
        y: root.gridTop + startH * root.rowH
        width: grouped ? colWidth - 8 : (colWidth - 8) / ocount - 4
        height: Math.max(hasReminder ? 50 : 24, dur * root.rowH)

        Rectangle {
            anchors.fill: parent
            radius: parent.hasReminder ? 8 : 6
            color: wHover.hovered ? "#181818" : root.raised
            border.color: wHover.hovered ? "#3A3A3A" : root.border
            border.width: 1
            Behavior on color { ColorAnimation { duration: 80 } }
        }
        ColorizedIcon {
            visible: parent.hasReminder
            x: 6; y: 6
            source: root.icons + "bell-symbolic.svg"
            iconSize: 9
            iconColor: "#B9B9B9"
        }
        Text {
            x: parent.hasReminder ? 18 : 5
            y: parent.hasReminder ? 3 : 2
            width: parent.width - (parent.hasReminder ? 22 : 10)
            height: 11
            text: parent.ev ? parent.ev.time : ""
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 8
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            x: 5
            y: parent.hasReminder ? 17 : 12
            width: parent.width - 10
            height: parent.height - (parent.hasReminder ? 20 : 14)
            text: parent.ev ? (parent.grouped ? parent.ocount + " etkinlik" : parent.ev.title) : ""
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: parent.hasReminder ? 8 : (parent.grouped ? 8.5 : 9)
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            verticalAlignment: Text.AlignTop
        }
        Text {
            visible: parent.hasReminder && parent.height >= 46
            x: 5; y: parent.height - 13; width: parent.width - 10; height: 10
            text: "• " + root.reminderText(parent.ev ? parent.ev.remindBefore : 0)
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 7
            elide: Text.ElideRight
        }
        Text {
            visible: parent.repeats
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            text: "↻"
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 8
        }

        HoverHandler { id: wHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: {
                root.selectDate(parent.dayDate)
                if (parent.grouped) root.viewMode = 0
                else root.openEvent(parent.ev)
            }
        }
    }

    component MonthEventCard: Item {
        property var ev: null
        readonly property bool hasReminder: ev && ev.alarm !== false && ev.remindBefore !== undefined
        readonly property bool repeats: ev && ev.repeat && ev.repeat !== "none"
        width: 140
        height: 58

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: mHover.hovered ? "#181818" : root.raised
            border.color: mHover.hovered ? "#3A3A3A" : root.border
            border.width: 1
            Behavior on color { ColorAnimation { duration: 80 } }
        }
        Rectangle {
            x: 8; y: 8; width: 2; height: parent.height - 16; radius: 1
            color: "#B9B9B9"
        }
        ColorizedIcon {
            x: 16; y: 9
            source: root.icons + "bell-symbolic.svg"
            iconSize: 10
            iconColor: "#B9B9B9"
        }
        Text {
            x: 29; y: 6; width: parent.width - 36; height: 11
            text: parent.ev ? (parent.ev.allDay ? "Tüm gün" : parent.ev.time) : ""
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 8
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            x: 12; y: 20; width: parent.width - 22; height: 14
            text: parent.ev ? parent.ev.title : ""
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: 10
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            x: 12; y: 40; width: parent.width - 22; height: 10
            text: {
                if (!parent.ev) return ""
                var bits = []
                if (parent.hasReminder) bits.push(root.reminderText(parent.ev.remindBefore))
                if (parent.repeats) bits.push(root.repeatText(parent.ev.repeat))
                return bits.length > 0 ? "• " + bits.join(" · ") : ""
            }
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 8
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }

        HoverHandler { id: mHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: root.openEvent(parent.ev)
        }
    }

    // ---- sağa açılan yeni etkinlik paneli ------------------------
    Item {
        id: addPanel
        x: 520; y: 0; width: 300; height: 300
        visible: root.addOpen
        opacity: root.addOpen ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        Rectangle {
            x: 0; y: 0; width: 1; height: 300
            color: root.border
        }

        Text {
            x: 16; y: 14; width: 220; height: 18
            text: root.editMode ? "Etkinlik Detayı" : "Yeni Etkinlik"
            color: root.textMain
            font.family: root.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        Text {
            x: 16; y: 34; width: 250; height: 14
            text: root.formatFullDate(root.editMode ? root.editingDate : root.selectedDate)
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 9
            verticalAlignment: Text.AlignVCenter
        }
        Text {
            x: 268; y: 12; width: 16; height: 18
            text: "×"
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 16
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closePanel()
            }
        }

        Text {
            x: 16; y: 56; width: 120; height: 12
            text: "Başlık"
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 9
        }
        Rectangle {
            x: 16; y: 70; width: 268; height: 28; radius: 6
            color: "#0F0F0F"
            border.color: titleInput.activeFocus ? "#4A4A4A" : root.border
            border.width: 1
            TextInput {
                id: titleInput
                anchors.fill: parent
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                color: root.textMain
                font.family: root.fontFamily
                font.pixelSize: 11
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
                    font.pixelSize: 11
                    visible: titleInput.text === ""
                }
            }
        }

        Text {
            x: 16; y: 100; width: 100; height: 12
            text: "Başlangıç"
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 9
        }
        Text {
            x: 124; y: 100; width: 100; height: 12
            text: "Bitiş"
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 9
        }

        Rectangle {
            x: 16; y: 112; width: 104; height: 52; radius: 6
            color: "#0F0F0F"
            border.color: root.border
            border.width: 1
            opacity: root.draftAllDay ? 0.35 : 1
            clip: true

            Tumbler {
                id: startHourTumbler
                x: 4; y: 0; width: 38; height: 52
                model: 24
                visibleItemCount: 3
                wrap: true
                enabled: !root.draftAllDay
                delegate: Text {
                    required property int index
                    required property int modelData
                    text: String(modelData).padStart(2, "0")
                    color: root.textMain
                    opacity: 1.0 - Math.min(0.72, Math.abs(Tumbler.displacement) * 0.55)
                    font.family: root.fontFamily
                    font.pixelSize: 13
                    font.weight: Math.abs(Tumbler.displacement) < 0.5 ? Font.DemiBold : Font.Regular
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                onCurrentIndexChanged: root.draftTime = root.pad(currentIndex) + ":" + root.pad(startMinuteTumbler.currentIndex)
                WheelHandler {
                    onWheel: (event) => {
                        var step = event.angleDelta.y > 0 ? -1 : 1
                        startHourTumbler.currentIndex = (startHourTumbler.currentIndex + step + 24) % 24
                        event.accepted = true
                    }
                }
            }
            Text {
                x: 42; y: 0; width: 6; height: 52
                text: ":"
                color: root.text3
                font.family: root.fontFamily
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            Tumbler {
                id: startMinuteTumbler
                x: 48; y: 0; width: 38; height: 52
                model: 60
                visibleItemCount: 3
                wrap: true
                enabled: !root.draftAllDay
                delegate: Text {
                    required property int index
                    required property int modelData
                    text: String(modelData).padStart(2, "0")
                    color: root.textMain
                    opacity: 1.0 - Math.min(0.72, Math.abs(Tumbler.displacement) * 0.55)
                    font.family: root.fontFamily
                    font.pixelSize: 13
                    font.weight: Math.abs(Tumbler.displacement) < 0.5 ? Font.DemiBold : Font.Regular
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                onCurrentIndexChanged: root.draftTime = root.pad(startHourTumbler.currentIndex) + ":" + root.pad(currentIndex)
                WheelHandler {
                    onWheel: (event) => {
                        var step = event.angleDelta.y > 0 ? -1 : 1
                        startMinuteTumbler.currentIndex = (startMinuteTumbler.currentIndex + step + 60) % 60
                        event.accepted = true
                    }
                }
            }
        }

        Rectangle {
            x: 124; y: 112; width: 104; height: 52; radius: 6
            color: "#0F0F0F"
            border.color: root.border
            border.width: 1
            opacity: root.draftAllDay ? 0.35 : 1
            clip: true

            Tumbler {
                id: endHourTumbler
                x: 4; y: 0; width: 38; height: 52
                model: 24
                visibleItemCount: 3
                wrap: true
                enabled: !root.draftAllDay
                delegate: Text {
                    required property int index
                    required property int modelData
                    text: String(modelData).padStart(2, "0")
                    color: root.textMain
                    opacity: 1.0 - Math.min(0.72, Math.abs(Tumbler.displacement) * 0.55)
                    font.family: root.fontFamily
                    font.pixelSize: 13
                    font.weight: Math.abs(Tumbler.displacement) < 0.5 ? Font.DemiBold : Font.Regular
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                onCurrentIndexChanged: root.draftEnd = root.pad(currentIndex) + ":" + root.pad(endMinuteTumbler.currentIndex)
                WheelHandler {
                    onWheel: (event) => {
                        var step = event.angleDelta.y > 0 ? -1 : 1
                        endHourTumbler.currentIndex = (endHourTumbler.currentIndex + step + 24) % 24
                        event.accepted = true
                    }
                }
            }
            Text {
                x: 42; y: 0; width: 6; height: 52
                text: ":"
                color: root.text3
                font.family: root.fontFamily
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            Tumbler {
                id: endMinuteTumbler
                x: 48; y: 0; width: 38; height: 52
                model: 60
                visibleItemCount: 3
                wrap: true
                enabled: !root.draftAllDay
                delegate: Text {
                    required property int index
                    required property int modelData
                    text: String(modelData).padStart(2, "0")
                    color: root.textMain
                    opacity: 1.0 - Math.min(0.72, Math.abs(Tumbler.displacement) * 0.55)
                    font.family: root.fontFamily
                    font.pixelSize: 13
                    font.weight: Math.abs(Tumbler.displacement) < 0.5 ? Font.DemiBold : Font.Regular
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                onCurrentIndexChanged: root.draftEnd = root.pad(endHourTumbler.currentIndex) + ":" + root.pad(currentIndex)
                WheelHandler {
                    onWheel: (event) => {
                        var step = event.angleDelta.y > 0 ? -1 : 1
                        endMinuteTumbler.currentIndex = (endMinuteTumbler.currentIndex + step + 60) % 60
                        event.accepted = true
                    }
                }
            }
        }

        // tüm gün
        Rectangle {
            x: 232; y: 112; width: 52; height: 24; radius: 6
            color: root.draftAllDay ? "#FFFFFF" : "#0F0F0F"
            border.color: root.draftAllDay ? "#FFFFFF" : root.border
            border.width: 1
            Text {
                anchors.fill: parent
                text: "Tüm gün"
                color: root.draftAllDay ? "#000000" : root.text2
                font.family: root.fontFamily
                font.pixelSize: 8
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.draftAllDay = !root.draftAllDay
            }
        }

        Text {
            x: 16; y: 170; width: 120; height: 12
            text: "Tekrar"
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 9
        }
        Row {
            x: 16; y: 184; spacing: 4
            Repeater {
                model: root.repeatChoices
                Rectangle {
                    width: 62; height: 24; radius: 6
                    color: root.draftRepeat === modelData ? "#FFFFFF" : "#0F0F0F"
                    border.color: root.draftRepeat === modelData ? "#FFFFFF" : root.border
                    border.width: 1
                    Text {
                        anchors.fill: parent
                        text: root.repeatLabels[index]
                        color: root.draftRepeat === modelData ? "#000000" : root.text2
                        font.family: root.fontFamily
                        font.pixelSize: 8
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.draftRepeat = modelData
                    }
                }
            }
        }

        Text {
            x: 16; y: 214; width: 120; height: 12
            text: "Alarm"
            color: root.text2
            font.family: root.fontFamily
            font.pixelSize: 9
        }
        Row {
            x: 16; y: 228; spacing: 4
            Repeater {
                model: root.alarmChoices
                Rectangle {
                    width: 62; height: 24; radius: 6
                    color: root.draftReminder === modelData ? "#FFFFFF" : "#0F0F0F"
                    border.color: root.draftReminder === modelData ? "#FFFFFF" : root.border
                    border.width: 1
                    Text {
                        anchors.fill: parent
                        text: root.alarmLabels[index]
                        color: root.draftReminder === modelData ? "#000000" : root.text2
                        font.family: root.fontFamily
                        font.pixelSize: 8
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.draftReminder = modelData
                    }
                }
            }
        }

        // Sil (yalnızca düzenleme modunda, iki adımlı onay)
        Rectangle {
            x: 100; y: 260; width: 50; height: 24; radius: 6
            visible: root.editMode
            color: root.deleteArmed ? "#2A1414" : root.raised
            border.color: root.deleteArmed ? "#8A3A3A" : root.border
            border.width: 1
            Text {
                anchors.fill: parent
                text: root.deleteArmed ? "Emin misin?" : "Sil"
                color: root.deleteArmed ? "#E08A8A" : "#C98A8A"
                font.family: root.fontFamily
                font.pixelSize: 8
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            MouseArea {
                anchors.fill: parent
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

        Rectangle {
            x: 158; y: 260; width: 58; height: 24; radius: 6
            color: root.raised
            border.color: root.border; border.width: 1
            Text {
                anchors.fill: parent
                text: "İptal"
                color: root.text2
                font.family: root.fontFamily
                font.pixelSize: 9
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closePanel()
            }
        }
        Rectangle {
            x: 222; y: 260; width: 62; height: 24; radius: 6
            color: root.draftTitle.trim() !== "" ? "#FFFFFF" : root.raised2
            border.color: root.draftTitle.trim() !== "" ? "#FFFFFF" : root.border
            border.width: 1
            Text {
                anchors.fill: parent
                text: root.editMode ? "Güncelle" : "Kaydet"
                color: root.draftTitle.trim() !== "" ? "#000000" : root.text3
                font.family: root.fontFamily
                font.pixelSize: 9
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
