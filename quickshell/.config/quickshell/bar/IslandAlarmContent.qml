// ============================================================
// DİNAMİK ADA — ALARM ÇALIYOR (kompakt 640×196, çerçevesiz)
// Düz siyah zemin; monokrom koyu yüzeyler; sarı/glow yok.
// Sallanan alarm ikonu, büyük saat, alarm adı; sağda
// "Ertele (N dk)" ve "Kapat" butonları.
// ============================================================
import QtQuick
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null

    readonly property var alarm: AlarmService.current
    readonly property string fontFamily: theme ? theme.fontFamily : "Inter"
    readonly property int snoozeMin: root.alarm ? Number(root.alarm.snoozeMinutes) : 9

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    // Alttaki popup'a tıklama/tekerlek sızmasın
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onClicked: (mouse) => mouse.accepted = true
        onPressed: (mouse) => mouse.accepted = true
        onWheel: (wheel) => wheel.accepted = true
    }

    // Ortak çentik yalnızca görsel: alarm çalarken yanlışlıkla kapatma/susturma
    // olmaması için etkileşimi kapalı (güvenli davranış korunur).
    PopupGrabHandle {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        enabled: false
    }

    // ---- sol: ikon + metinler ----
    Item {
        id: iconBadge
        x: 28; y: 69
        width: 58; height: 58

        Rectangle {
            anchors.fill: parent
            radius: 29
            color: "#16161A"
            border.width: 0
        }

        // sallanan alarm ikonu (monokrom)
        Item {
            id: bellSwing
            anchors.centerIn: parent
            width: 26; height: 26
            transformOrigin: Item.Top
            ColorizedIcon {
                anchors.centerIn: parent
                source: Quickshell.shellDir + "/bar/icons/alarm-clock-symbolic.svg"
                iconSize: 26
                iconColor: "#F5F5F7"
            }
            SequentialAnimation {
                running: true; loops: Animation.Infinite
                NumberAnimation { target: bellSwing; property: "rotation"; from: 0; to: -13; duration: 140; easing.type: Easing.InOutSine }
                NumberAnimation { target: bellSwing; property: "rotation"; from: -13; to: 12; duration: 140; easing.type: Easing.InOutSine }
                NumberAnimation { target: bellSwing; property: "rotation"; from: 12; to: -9; duration: 140; easing.type: Easing.InOutSine }
                NumberAnimation { target: bellSwing; property: "rotation"; from: -9; to: 8; duration: 140; easing.type: Easing.InOutSine }
                NumberAnimation { target: bellSwing; property: "rotation"; from: 8; to: 0; duration: 168; easing.type: Easing.InOutSine }
                PauseAnimation { duration: 672 }
            }
        }
    }

    Text {
        x: 102; y: 61; height: 15
        text: "Alarm çalıyor"
        color: "#8E8E93"
        font.family: root.fontFamily
        font.pixelSize: 12
        font.weight: Font.Medium
        verticalAlignment: Text.AlignVCenter
    }
    Text {
        x: 102; y: 76; height: 42
        text: root.alarm && root.alarm.time !== "" ? root.alarm.time : "--:--"
        color: "#F5F5F7"
        font.family: root.fontFamily
        font.pixelSize: 36
        font.weight: Font.Bold
        font.letterSpacing: -1.4
        verticalAlignment: Text.AlignVCenter
    }
    Text {
        x: 102; y: 119; width: 280; height: 18
        text: root.alarm && root.alarm.title !== "" ? root.alarm.title : "Alarm"
        color: "#E4E4E7"
        font.family: root.fontFamily
        font.pixelSize: 14
        font.weight: Font.Medium
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    // ---- sağ: Ertele + Kapat ----
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 28
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        Rectangle {
            id: snoozeBtn
            readonly property bool enabledSnooze: root.snoozeMin > 0
            width: snoozeLabel.implicitWidth + 40
            height: 42; radius: 21
            opacity: enabledSnooze ? 1 : 0.35
            color: enabledSnooze && snoozeMouse.containsMouse ? "#2E2E36" : "#26262D"
            border.width: 0
            scale: enabledSnooze && snoozeMouse.pressed ? 0.97 : 1
            Behavior on color { ColorAnimation { duration: 140 } }
            Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            Text {
                id: snoozeLabel
                anchors.centerIn: parent
                text: snoozeBtn.enabledSnooze ? "Ertele (" + root.snoozeMin + " dk)" : "Erteleme kapalı"
                color: "#F5F5F7"
                font.family: root.fontFamily
                font.pixelSize: 14
                font.weight: Font.Medium
            }
            MouseArea {
                id: snoozeMouse
                anchors.fill: parent
                enabled: snoozeBtn.enabledSnooze
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                Accessible.role: Accessible.Button
                Accessible.name: "Alarmı ertele"
                onClicked: AlarmService.snooze(root.snoozeMin)
            }
        }

        Rectangle {
            id: stopBtn
            width: stopLabel.implicitWidth + 48
            height: 42; radius: 21
            color: "#F5F5F7"
            border.width: 0
            scale: stopMouse.pressed ? 0.97 : 1
            Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            Text {
                id: stopLabel
                anchors.centerIn: parent
                text: "Kapat"
                color: "#09090B"
                font.family: root.fontFamily
                font.pixelSize: 14
                font.weight: Font.Medium
            }
            MouseArea {
                id: stopMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                Accessible.role: Accessible.Button
                Accessible.name: "Alarmı kapat"
                onClicked: AlarmService.dismiss()
            }
        }
    }
}
