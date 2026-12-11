// ============================================================
// GÜÇ POPUP'I — pil durumu ve güç modu seçici
// UPower üzerinden pil bilgisi, powerprofilesctl ile mod
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"
    property bool open: false
    property string mode: "Balanced"
    property int batteryPct: 80
    property bool charging: false
    signal modeSelected(string mode)

    anchors.fill: parent

    // Popup arkaplanı
    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgPopupBlur : "#b2102935"
        radius: theme ? theme.popupRadius : 12
        border.color: theme ? theme.border : "#66376075"; border.width: 1
    }

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: theme?.popupPad ?? 12 }
        spacing: 10

        // Pil durumu
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ColorizedIcon {
                source: root._icon + root._batteryIcon()
                iconSize: 26
                iconColor: theme ? theme.text : "#c2c5c6"
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    text: batteryPct + "%"
                    color: batteryPct < 20
                        ? (theme ? theme.warn : "#d09caa")
                        : (theme ? theme.text : "#c2c5c6")
                    font.pixelSize: 22
                    font.bold: true
                    font.family: theme ? theme.fontFamily : "Inter"
                }

                Text {
                    text: root._timeText()
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "Inter"
                    visible: text !== ""
                }

                Text {
                    visible: PowerService.health > 0
                    text: "Pil sağlığı: %" + Math.round(PowerService.health)
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "Inter"
                }
            }

            // Şarj durumu
            Text {
                text: root._statusText()
                color: root._statusColor()
                font.pixelSize: 10
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }

        // Ayraç
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: theme ? theme.border : "#66376075"
            opacity: 0.6
        }

        // Şarj sınırı / konservasyon (aç/kapat)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            ColorizedIcon {
                source: root._icon + (PowerService.chargeLimitReached
                    ? "battery-limit-symbolic.svg" : "eco-symbolic.svg")
                iconSize: 14
                iconColor: PowerService.chargeLimitReached
                    ? (theme ? theme.green : "#78c293")
                    : (PowerService.chargeLimitEnabled
                        ? (theme ? theme.active : "#a6cadd")
                        : (theme ? theme.textMuted : "#7fa8bc"))
            }
            Text {
                Layout.fillWidth: true
                text: PowerService.chargeLimitEnabled
                    ? "Şarj sınırı (%" + PowerService.chargeThreshold + ")"
                    : "Şarj sınırı kapalı"
                color: theme ? theme.text : "#c2c5c6"
                font.pixelSize: 10
                font.family: theme ? theme.fontFamily : "Inter"
            }
            Text {
                text: !PowerService.chargeLimitEnabled
                    ? "kapalı"
                    : (PowerService.chargeLimitReached ? "kesildi" : "açık")
                color: PowerService.chargeLimitReached
                    ? (theme ? theme.green : "#78c293")
                    : (theme ? theme.textMuted : "#7fa8bc")
                font.pixelSize: 9
                font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
            }

            // Aç/kapa anahtarı
            Rectangle {
                width: 38; height: 22; radius: 11
                color: PowerService.chargeLimitEnabled
                    ? (theme ? theme.active : "#a6cadd")
                    : (theme ? theme.empty : "#336279")
                Behavior on color { ColorAnimation { duration: 120 } }
                Rectangle {
                    x: PowerService.chargeLimitEnabled ? parent.width - width - 2 : 2
                    y: 2
                    width: 18; height: 18; radius: 9
                    color: "#ffffff"
                    Behavior on x { NumberAnimation { duration: 120 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: PowerService.toggleChargeLimit()
                }
            }
        }

        // Açıklama / hata (yüksek SoC yaşlanmayı hızlandırır)
        Text {
            Layout.fillWidth: true
            text: PowerService.chargeLimitError.length > 0
                ? PowerService.chargeLimitError
                : ("Pil ömrü için şarj %" + PowerService.chargeThreshold
                    + "'te kesiliyor (yüksek doluluk yaşlanmayı hızlandırır).")
            color: PowerService.chargeLimitError.length > 0
                ? (theme ? theme.warn : "#d09caa")
                : (theme ? theme.textMuted : "#7fa8bc")
            font.pixelSize: 8
            font.family: theme ? theme.fontFamily : "Inter"
            wrapMode: Text.WordWrap
            visible: PowerService.chargeLimitError.length > 0
                || (PowerService.chargeLimitEnabled && PowerService.chargeThreshold < 100)
        }

        // Otomatik pil tasarrufu
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            ColorizedIcon {
                source: root._icon + "eco-symbolic.svg"
                iconSize: 14
                iconColor: PowerService.onBatteryPower
                    ? (theme ? theme.green : "#78c293")
                    : (theme ? theme.textMuted : "#7fa8bc")
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    text: "Otomatik Pil Tasarrufu"
                    color: theme ? theme.text : "#c2c5c6"
                    font.pixelSize: 10
                    font.family: theme ? theme.fontFamily : "Inter"
                }
                Text {
                    text: PowerService.onBatteryPower ? "pilde · güç tasarrufu" : "prizde · dengeli"
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 8
                    font.family: theme ? theme.fontFamily : "Inter"
                }
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                width: 38; height: 22; radius: 11
                color: PowerService.autoBatterySaver
                    ? (theme ? theme.active : "#a6cadd")
                    : (theme ? theme.empty : "#336279")
                Rectangle {
                    x: PowerService.autoBatterySaver ? parent.width - width - 2 : 2
                    y: 2; width: 18; height: 18; radius: 9
                    color: "#ffffff"
                    Behavior on x { NumberAnimation { duration: 120 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: PowerService.setAutoBatterySaver(!PowerService.autoBatterySaver)
                }
            }
        }

        // Güç modu seçici başlık
        Text {
            text: "Güç Modu"
            color: theme ? theme.textMuted : "#7fa8bc"
            font.pixelSize: 10
            font.family: theme ? theme.fontFamily : "Inter"
        }

        // Mod ikonları
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { key: "Performance", icon: "bolt-symbolic.svg" },
                    { key: "Balanced", icon: "balance-symbolic.svg" },
                    { key: "Power Saver", icon: "eco-symbolic.svg" }
                ]

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: 6
                    color: modelData.key === root.mode
                        ? (theme ? theme.active : "#a6cadd")
                        : (ma.containsMouse ? (theme ? theme.hover : "#5394b6") : (theme ? theme.empty : "#336279"))
                    Behavior on color { ColorAnimation { duration: 100 } }

                    ColorizedIcon {
                        anchors.centerIn: parent
                        source: root._icon + modelData.icon
                        iconSize: 18
                        iconColor: modelData.key === root.mode ? "#000000" : (theme ? theme.text : "#c2c5c6")
                    }

                    property bool containsMouse: false
                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: parent.containsMouse = true
                        onExited: parent.containsMouse = false
                        onClicked: {
                            if (root.mode !== modelData.key) root.modeSelected(modelData.key)
                        }
                    }
                }
            }
        }

        // Mod etiketleri
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { key: "Performance", label: "Performans" },
                    { key: "Balanced", label: "Dengeli" },
                    { key: "Power Saver", label: "Tasarruf" }
                ]

                Item {
                    Layout.fillWidth: true
                    implicitHeight: txt.implicitHeight

                    Text {
                        id: txt
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.label
                        color: modelData.key === root.mode
                            ? (theme ? theme.text : "#c2c5c6")
                            : (theme ? theme.textMuted : "#7fa8bc")
                        font.pixelSize: 9
                        font.family: theme ? theme.fontFamily : "Inter"
                        font.bold: modelData.key === root.mode
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; height: 1
            color: theme ? theme.border : "#66376075"
            opacity: 0.6
        }

        // Uyku zamanlayıcısı
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "Uyku Zamanlayıcısı"
                color: theme ? theme.textMuted : "#7fa8bc"
                font.pixelSize: 10
                font.family: theme ? theme.fontFamily : "Inter"
            }
            Text {
                text: PowerService.sleepMinutes > 0 ? PowerService.sleepMinutes + " dk" : "Kapalı"
                color: theme ? theme.textMuted : "#7fa8bc"
                font.pixelSize: 9
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 3
            Repeater {
                model: PowerService.sleepOptions
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: 5
                    color: PowerService.sleepMinutes === modelData
                        ? (theme ? theme.active : "#a6cadd")
                        : (theme ? theme.empty : "#336279")
                    Text {
                        anchors.centerIn: parent
                        text: modelData === 0 ? "Kapalı" : modelData + " dk"
                        color: PowerService.sleepMinutes === modelData
                            ? (theme ? theme.activeText : "#272727")
                            : (theme ? theme.text : "#c2c5c6")
                        font.pixelSize: 8
                        font.family: theme ? theme.fontFamily : "Inter"
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: PowerService.setSleepMinutes(modelData)
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: 6
            color: theme ? theme.empty : "#336279"
            Text {
                anchors.centerIn: parent
                text: "Şimdi Uyku"
                color: theme ? theme.text : "#c2c5c6"
                font.pixelSize: 10
                font.family: theme ? theme.fontFamily : "Inter"
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: PowerService.suspend()
            }
        }
    }

    // Pil seviyesine göre ikon seç
    function _batteryIcon() {
        if (PowerService.chargeLimitReached) return "battery-limit-symbolic.svg"
        if (charging) return "battery-android-frame-charging.svg"
        if (batteryPct >= 100) return "battery-android-frame-full.svg"
        if (batteryPct < 10) return "battery-android-frame-alert.svg"
        var idx = Math.min(Math.floor(batteryPct / 16.7), 5)
        return "battery-android-frame-" + (idx + 1) + ".svg"
    }

    // Şarj durumu metni
    function _statusText() {
        if (PowerService.chargeLimitReached)
            return "Sınırda (%" + PowerService.chargeThreshold + ")"
        var dev = UPower.displayDevice
        if (!dev || !dev.ready) return ""
        if (dev.state === 1) return "Şarj Oluyor"
        if (dev.state === 4) return "Dolu"
        return ""
    }

    // Şarj durumu rengi
    function _statusColor() {
        if (PowerService.chargeLimitReached) return theme ? theme.green : "#78c293"
        if (charging) return theme ? theme.green : "#78c293"
        return theme ? theme.textMuted : "#7fa8bc"
    }

    // Kalan süre metni
    function _timeText() {
        var dev = UPower.displayDevice
        if (!dev || !dev.ready) return ""
        var secs = -1
        if (dev.state === 2 && dev.timeToEmpty > 0) {
            secs = dev.timeToEmpty
        } else if ((dev.state === 1 || dev.state === 5) && dev.timeToFull > 0) {
            secs = dev.timeToFull
        }
        if (secs <= 0) return ""
        var h = Math.floor(secs / 3600)
        var m = Math.floor((secs % 3600) / 60)
        if (h > 0) return h + "s " + m + "dk kaldı"
        return m + "dk kaldı"
    }
}
