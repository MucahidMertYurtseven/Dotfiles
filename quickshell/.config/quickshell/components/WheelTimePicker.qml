// ============================================================
// ÇİFTLİ SAAT SEÇİCİ — saat + dakika silindirleri, tek tam kapsül
// : yoktur; iki sütun arasında temiz yatay boşluk vardır.
// Üst/alt zaman kartı renginden transparana dikey kenar solması.
// ============================================================
import QtQuick

Item {
    id: picker

    property int hours: 0
    property int minutes: 0
    property string fontFamily: "Inter"
    property color timeCardColor: "#111114"
    property color pillColor: "#24242B"
    property int activeFontSize: 28
    property int visibleSlots: 7
    property real stepRad: 0.42
    property real drumHeight: 148
    property real colWidth: 68
    property real colGap: 24
    property real pillWidth: 176
    property real pillHeight: 40
    property bool interactive: true
    property real fadeRatio: 0.07

    signal timeEdited(int hours, int minutes)
    signal interacted()

    property bool _applying: false

    clip: true

    function setTime(h, m) {
        var hv = ((Math.round(h) % 24) + 24) % 24
        var mv = ((Math.round(m) % 60) + 60) % 60
        _applying = true
        hours = hv
        minutes = mv
        hourColumn.setValue(hv, true)
        minuteColumn.setValue(mv, true)
        _applying = false
    }

    onHoursChanged: {
        if (!_applying && hourColumn)
            hourColumn.setValue(hours, true)
    }
    onMinutesChanged: {
        if (!_applying && minuteColumn)
            minuteColumn.setValue(minutes, true)
    }

    // Tek parça, çerçevesiz tam kapsül vurgu (iki sütunu birlikte sarar)
    Rectangle {
        x: (picker.width - picker.pillWidth) / 2
        y: (picker.height - picker.pillHeight) / 2
        width: picker.pillWidth
        height: picker.pillHeight
        radius: height / 2
        color: picker.pillColor
        border.width: 0
        z: 0
    }

    Item {
        id: drumArea
        anchors.fill: parent
        z: 1

        WheelColumn {
            id: hourColumn
            x: (picker.width - (picker.colWidth * 2 + picker.colGap)) / 2
            y: 0
            width: picker.colWidth
            height: picker.height
            maximum: 23
            visibleSlots: picker.visibleSlots
            stepRad: picker.stepRad
            drumHeight: picker.drumHeight
            fontSize: picker.activeFontSize
            fontFamily: picker.fontFamily
            interactive: picker.interactive

            onChanged: (v) => {
                if (picker._applying)
                    return
                picker._applying = true
                picker.hours = v
                picker._applying = false
                picker.timeEdited(picker.hours, picker.minutes)
            }
            onInteracted: picker.interacted()
        }

        WheelColumn {
            id: minuteColumn
            x: hourColumn.x + picker.colWidth + picker.colGap
            y: 0
            width: picker.colWidth
            height: picker.height
            maximum: 59
            visibleSlots: picker.visibleSlots
            stepRad: picker.stepRad
            drumHeight: picker.drumHeight
            fontSize: picker.activeFontSize
            fontFamily: picker.fontFamily
            interactive: picker.interactive

            onChanged: (v) => {
                if (picker._applying)
                    return
                picker._applying = true
                picker.minutes = v
                picker._applying = false
                picker.timeEdited(picker.hours, picker.minutes)
            }
            onInteracted: picker.interacted()
        }
    }

    // Üst/alt kenar solma perdesi — fare olaylarını geçirir (MouseArea yok)
    Rectangle {
        x: 0
        y: 0
        width: parent.width
        height: Math.round(parent.height * picker.fadeRatio)
        z: 2
        gradient: Gradient {
            GradientStop { position: 0.0; color: picker.timeCardColor }
            GradientStop { position: 1.0; color: Qt.rgba(picker.timeCardColor.r, picker.timeCardColor.g, picker.timeCardColor.b, 0.0) }
        }
    }
    Rectangle {
        x: 0
        y: parent.height - height
        width: parent.width
        height: Math.round(parent.height * picker.fadeRatio)
        z: 2
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(picker.timeCardColor.r, picker.timeCardColor.g, picker.timeCardColor.b, 0.0) }
            GradientStop { position: 1.0; color: picker.timeCardColor }
        }
    }

    Component.onCompleted: setTime(hours, minutes)
}
