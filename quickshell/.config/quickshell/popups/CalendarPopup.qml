// ============================================================
// TAKVİM POPUP'I — yatay takvim + etkinlik/hatırlatıcı paneli
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false

    readonly property var _months: ["Ocak","Şubat","Mart","Nisan","Mayıs","Haziran","Temmuz","Ağustos","Eylül","Ekim","Kasım","Aralık"]
    readonly property var _days: ["Pzt","Sal","Çar","Per","Cum","Cmt","Paz"]

    property var _now: new Date()
    property date selectedDate: new Date()
    property int _monthOffset: 0
    property string _newTime: "12:00"
    property string _newTitle: ""

    // Yeni etkinlik paneli
    property bool addOpen: false
    property string draftTitle: ""
    property int draftHour: 12
    property int draftMinute: 0
    property int draftReminder: 15
    property string draftColor: "#a6cadd"
    readonly property var colorChoices: ["#a6cadd", "#7fe3e8", "#78c293", "#f0b46a", "#c79bf0"]
    readonly property var reminderChoices: [15, 30, 60, 0]

    readonly property date viewDate: new Date(_now.getFullYear(), _now.getMonth() + _monthOffset, 1)
    readonly property var selectedEvents: CalendarService.eventsFor(selectedDate)

    anchors.fill: parent

    function _key(d) {
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0")
    }

    function _isToday(d) {
        var n = new Date()
        return d.getDate() === n.getDate() && d.getMonth() === n.getMonth() && d.getFullYear() === n.getFullYear()
    }

    function _monthMove(delta) {
        _monthOffset += delta
        selectedDate = new Date(_now.getFullYear(), _now.getMonth() + _monthOffset, 1)
    }

    function _openAdd() {
        draftTitle = ""
        var n = new Date()
        draftHour = n.getHours()
        draftMinute = n.getMinutes()
        draftReminder = 15
        draftColor = colorChoices[0]
        addOpen = true
        Qt.callLater(function() { if (draftTitleInput) draftTitleInput.forceActiveFocus() })
    }

    function _closeAdd() {
        addOpen = false
    }

    function _addDraft() {
        if (draftTitle.trim() === "") return
        var hh = String(draftHour).padStart(2, "0")
        var mm = String(draftMinute).padStart(2, "0")
        CalendarService.addEvent(selectedDate, hh + ":" + mm, draftTitle, draftReminder, draftColor)
        addOpen = false
    }

    Timer {
        interval: 1000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: root._now = new Date()
    }

    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgPopupBlur : "#b2102935"
        radius: theme ? theme.popupRadius : 12
        border.color: theme ? theme.border : "#66376075"; border.width: 1
    }

    // Üst orta tutamak: tıklayınca kapanır
    Rectangle {
        width: 44; height: 5; radius: 2.5
        anchors.top: parent.top
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        color: "#555555"
        z: 10
        MouseArea {
            anchors.fill: parent
            anchors.margins: -8
            cursorShape: Qt.PointingHandCursor
            onClicked: AppState.activePopup = ""
        }
    }

    MouseArea {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 24
        z: 40
        cursorShape: Qt.PointingHandCursor
        onClicked: AppState.activePopup = ""
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: theme?.popupPad ?? 12
        spacing: 14

        // Sol: takvim
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 370
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    width: 24; height: 24; radius: 6
                    color: theme ? theme.empty : "#1a1a1a"
                    Text {
                        anchors.centerIn: parent
                        text: "‹"
                        color: theme ? theme.textBright : "#ffffff"
                        font.pixelSize: 15
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: AppState.activePopup = ""
                    }
                }

                Text {
                    text: {
                        var d = root.selectedDate
                        var wd = ["Pazar","Pazartesi","Salı","Çarşamba","Perşembe","Cuma","Cumartesi"]
                        return d.getDate() + " " + root._months[d.getMonth()] + " " + d.getFullYear() + ", " + wd[d.getDay()]
                    }
                    color: theme ? theme.textBright : "#ffffff"
                    font.pixelSize: 13
                    font.bold: true
                    font.family: theme ? theme.fontFamily : "monospace"
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Text {
                    text: {
                        var d = root._now
                        return String(d.getHours()).padStart(2, "0") + ":"
                            + String(d.getMinutes()).padStart(2, "0") + ":"
                            + String(d.getSeconds()).padStart(2, "0")
                    }
                    color: theme ? theme.textMuted : "#9a9a9a"
                    font.pixelSize: 11
                    font.family: theme ? theme.fontFamily : "monospace"
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    width: 22; height: 22; radius: 5
                    color: theme ? theme.empty : "#336279"
                    Text { anchors.centerIn: parent; text: "‹"; color: theme ? theme.text : "#c2c5c6"; font.pixelSize: 14 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root._monthMove(-1) }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root._months[root.viewDate.getMonth()] + " " + root.viewDate.getFullYear()
                    color: theme ? theme.text : "#c2c5c6"
                    font.pixelSize: 12
                    font.bold: true
                    font.family: theme ? theme.fontFamily : "monospace"
                }

                Rectangle {
                    width: 22; height: 22; radius: 5
                    color: theme ? theme.empty : "#336279"
                    Text { anchors.centerIn: parent; text: "›"; color: theme ? theme.text : "#c2c5c6"; font.pixelSize: 14 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root._monthMove(1) }
                }
            }

            Row {
                Layout.fillWidth: true
                spacing: 0
                Repeater {
                    model: root._days
                    Text {
                        width: dayGrid.width / 7
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        color: theme ? theme.textMuted : "#7fa8bc"
                        font.pixelSize: 9
                        font.family: theme ? theme.fontFamily : "monospace"
                    }
                }
            }

            Grid {
                id: dayGrid
                Layout.fillWidth: true
                Layout.preferredHeight: 174
                columns: 7
                rowSpacing: 1
                columnSpacing: 0

                Repeater {
                    model: {
                        var d = root.viewDate
                        var first = new Date(d.getFullYear(), d.getMonth(), 1)
                        var start = first.getDay() === 0 ? 6 : first.getDay() - 1
                        var count = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate()
                        var cells = []
                        for (var i = 0; i < start; i++) cells.push(0)
                        for (var day = 1; day <= count; day++) cells.push(day)
                        while (cells.length % 7 !== 0) cells.push(0)
                        return cells
                    }

                    Item {
                        width: dayGrid.width / 7
                        height: 28

                        readonly property var cellDate: modelData > 0
                            ? new Date(root.viewDate.getFullYear(), root.viewDate.getMonth(), modelData)
                            : null
                        readonly property bool selected: cellDate !== null && root._key(cellDate) === root._key(root.selectedDate)
                        readonly property bool today: cellDate !== null && root._isToday(cellDate)

                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.min(26, parent.width - 2)
                            height: Math.min(26, parent.height - 2)
                            radius: width / 2
                            color: selected
                                ? (root.theme ? root.theme.active : "#a6cadd")
                                : "transparent"
                            border.color: today && !selected ? (root.theme ? root.theme.active : "#a6cadd") : "transparent"
                            border.width: 1
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData > 0 ? modelData : ""
                            color: selected
                                ? (root.theme ? root.theme.activeText : "#272727")
                                : (root.theme ? root.theme.text : "#c2c5c6")
                            font.pixelSize: 11
                            font.family: root.theme ? root.theme.fontFamily : "monospace"
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: modelData > 0
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectedDate = cellDate
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillHeight: true
            width: 1
            color: theme ? theme.border : "#66376075"
            opacity: 0.55
        }

        // Sağ: seçili günün etkinlikleri
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 210
            spacing: 7

            Text {
                Layout.fillWidth: true
                text: root._key(root.selectedDate)
                color: theme ? theme.textBright : "#f7f7f7"
                font.pixelSize: 12
                font.bold: true
                font.family: theme ? theme.fontFamily : "monospace"
            }

            Text {
                Layout.fillWidth: true
                text: "Etkinlikler"
                color: theme ? theme.textMuted : "#7fa8bc"
                font.pixelSize: 9
                font.family: theme ? theme.fontFamily : "monospace"
            }

            ScrollView {
                id: eventScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth
                ScrollBar.vertical.policy: ScrollBar.AsNeeded

                Column {
                    width: eventScroll.availableWidth
                    spacing: 4

                    Repeater {
                        model: root.selectedEvents
                        Rectangle {
                            width: parent.width
                            height: 30
                            radius: 5
                            color: theme ? theme.empty : "#336279"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 6

                                Rectangle {
                                    width: 4
                                    height: 18
                                    radius: 2
                                    color: modelData.color || (theme ? theme.active : "#a6cadd")
                                }

                                Text {
                                    text: modelData.time
                                    color: theme ? theme.textMuted : "#7fa8bc"
                                    font.pixelSize: 9
                                    font.family: theme ? theme.fontFamily : "monospace"
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title
                                    color: theme ? theme.text : "#c2c5c6"
                                    font.pixelSize: 10
                                    font.family: theme ? theme.fontFamily : "monospace"
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: "×"
                                    color: theme ? theme.warn : "#d09caa"
                                    font.pixelSize: 13
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: CalendarService.removeEvent(modelData.id)
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        visible: root.selectedEvents.length === 0
                        text: "Bu gün etkinlik yok"
                        color: theme ? theme.textMuted : "#7fa8bc"
                        font.pixelSize: 10
                        font.family: theme ? theme.fontFamily : "monospace"
                        horizontalAlignment: Text.AlignHCenter
                        topPadding: 8
                    }
                }
            }

            // Yeni etkinlik butonu
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                radius: 6
                color: theme ? theme.empty : "#336279"
                Text {
                    anchors.centerIn: parent
                    text: "＋  Yeni Etkinlik Ekle"
                    color: theme ? theme.text : "#c2c5c6"
                    font.pixelSize: 10
                    font.family: theme ? theme.fontFamily : "monospace"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root._openAdd()
                }
            }
        }
    }

    // Yeni etkinlik paneli (modal)
    Rectangle {
        anchors.fill: parent
        visible: root.addOpen
        color: "#99000000"
        radius: theme ? theme.popupRadius : 12
        z: 50

        Rectangle {
            width: 310
            height: 324
            anchors.centerIn: parent
            radius: 10
            color: theme ? theme.bgPopup : "#143545"
            border.color: theme ? theme.border : "#66376075"
            border.width: 1

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: "Yeni Etkinlik"
                        color: theme ? theme.textBright : "#f7f7f7"
                        font.pixelSize: 13
                        font.bold: true
                        font.family: theme ? theme.fontFamily : "monospace"
                    }
                    Text {
                        text: "×"
                        color: theme ? theme.textMuted : "#7fa8bc"
                        font.pixelSize: 16
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._closeAdd()
                        }
                    }
                }

                TextInput {
                    id: draftTitleInput
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    text: root.draftTitle
                    color: theme ? theme.text : "#c2c5c6"
                    font.pixelSize: 11
                    font.family: theme ? theme.fontFamily : "monospace"
                    verticalAlignment: TextInput.AlignVCenter
                    onTextChanged: root.draftTitle = text
                    onAccepted: root._addDraft()
                    Rectangle { anchors.fill: parent; z: -1; radius: 5; color: theme ? theme.empty : "#336279" }
                }

                Text {
                    Layout.fillWidth: true
                    text: root._key(root.selectedDate)
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                }

                // Saat seçici
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 92
                    radius: 7
                    color: theme ? theme.empty : "#336279"

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 8

                        Tumbler {
                            id: hourTumbler
                            Layout.preferredWidth: 54
                            Layout.preferredHeight: 84
                            model: 24
                            currentIndex: root.draftHour
                            visibleItemCount: 3
                            wrap: true
                            onCurrentIndexChanged: root.draftHour = currentIndex
                            delegate: Text {
                                required property int index
                                required property int modelData
                                text: String(modelData).padStart(2, "0")
                                color: root.theme ? root.theme.textBright : "#f7f7f7"
                                opacity: 1.0 - Math.min(1, Math.abs(Tumbler.displacement))
                                font.pixelSize: 19
                                font.bold: true
                                font.family: root.theme ? root.theme.fontFamily : "monospace"
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        Text {
                            text: ":"
                            color: root.theme ? root.theme.textMuted : "#7fa8bc"
                            font.pixelSize: 18
                            font.bold: true
                            font.family: root.theme ? root.theme.fontFamily : "monospace"
                        }

                        Tumbler {
                            id: minuteTumbler
                            Layout.preferredWidth: 54
                            Layout.preferredHeight: 84
                            model: 60
                            currentIndex: root.draftMinute
                            visibleItemCount: 3
                            wrap: true
                            onCurrentIndexChanged: root.draftMinute = currentIndex
                            delegate: Text {
                                required property int index
                                required property int modelData
                                text: String(modelData).padStart(2, "0")
                                color: root.theme ? root.theme.textBright : "#f7f7f7"
                                opacity: 1.0 - Math.min(1, Math.abs(Tumbler.displacement))
                                font.pixelSize: 19
                                font.bold: true
                                font.family: root.theme ? root.theme.fontFamily : "monospace"
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }

                // Hatırlatıcı
                Text {
                    Layout.fillWidth: true
                    text: "Hatırlatıcı"
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "monospace"
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: root.reminderChoices
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            radius: 5
                            color: root.draftReminder === modelData
                                ? (theme ? theme.active : "#a6cadd")
                                : (theme ? theme.empty : "#336279")
                            Text {
                                anchors.centerIn: parent
                                text: modelData === 0 ? "Zamanında" : (modelData === 60 ? "1 saat" : modelData + " dk")
                                color: root.draftReminder === modelData
                                    ? (theme ? theme.activeText : "#272727")
                                    : (theme ? theme.text : "#c2c5c6")
                                font.pixelSize: 8
                                font.family: theme ? theme.fontFamily : "monospace"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.draftReminder = modelData
                            }
                        }
                    }
                }

                // Renk
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 7
                    Repeater {
                        model: root.colorChoices
                        Rectangle {
                            width: 18; height: 18; radius: 9
                            color: modelData
                            border.color: root.draftColor === modelData
                                ? (theme ? theme.textBright : "#f7f7f7")
                                : "transparent"
                            border.width: 2
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.draftColor = modelData
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        implicitWidth: 58; implicitHeight: 24; radius: 5
                        color: theme ? theme.empty : "#336279"
                        Text {
                            anchors.centerIn: parent
                            text: "İptal"
                            color: theme ? theme.text : "#c2c5c6"
                            font.pixelSize: 10
                            font.family: theme ? theme.fontFamily : "monospace"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._closeAdd()
                        }
                    }
                    Rectangle {
                        implicitWidth: 58; implicitHeight: 24; radius: 5
                        color: root.draftTitle.trim() !== ""
                            ? (theme ? theme.active : "#a6cadd")
                            : (theme ? theme.hover : "#5394b6")
                        Text {
                            anchors.centerIn: parent
                            text: "Ekle"
                            color: root.draftTitle.trim() !== ""
                                ? (theme ? theme.activeText : "#272727")
                                : (theme ? theme.text : "#c2c5c6")
                            font.pixelSize: 10
                            font.bold: true
                            font.family: theme ? theme.fontFamily : "monospace"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root._addDraft()
                        }
                    }
                }
            }
        }
    }
}
