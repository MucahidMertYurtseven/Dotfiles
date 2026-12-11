// ============================================================
// PARLAKLIK POPUP'I — laptop + harici monitör
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"
    property bool syncBoth: true

    anchors.fill: parent

    onVisibleChanged: if (visible) BrightnessService.detectExternal()

    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgPopupBlur : "#b2102935"
        radius: theme ? theme.popupRadius : 12
        border.color: theme ? theme.border : "#66376075"; border.width: 1
    }

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: theme?.popupPad ?? 12 }
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Parlaklık"
                color: theme ? theme.textBright : "#f7f7f7"
                font.pixelSize: 13
                font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
                Layout.fillWidth: true
            }
            Rectangle {
                width: 34; height: 20; radius: 10
                color: root.syncBoth
                    ? (theme ? theme.active : "#a6cadd")
                    : (theme ? theme.empty : "#336279")
                Rectangle {
                    x: root.syncBoth ? parent.width - width - 2 : 2; y: 2
                    width: 16; height: 16; radius: 8
                    color: root.syncBoth ? "#ffffff" : (theme ? theme.text : "#c2c5c6")
                    Behavior on x { NumberAnimation { duration: 150 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.syncBoth = !root.syncBoth
                }
            }
            Text {
                text: "Birlikte"
                color: theme ? theme.textMuted : "#7fa8bc"
                font.pixelSize: 8
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: theme ? theme.border : "#66376075"; opacity: 0.55 }

        // Laptop
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            ColorizedIcon {
                source: {
                    var pct = Math.round(BrightnessService.value * 100)
                    return root._icon + (pct > 60 ? "brightness-high-symbolic.svg"
                        : pct > 20 ? "brightness-medium-symbolic.svg"
                        : pct > 0 ? "brightness-low-symbolic.svg"
                        : "brightness-empty-symbolic.svg")
                }
                iconSize: 18
                iconColor: theme ? theme.active : "#a6ddd3"
            }
            Text {
                Layout.fillWidth: true
                text: BrightnessService.deviceName
                color: theme ? theme.text : "#c2c5c6"
                font.pixelSize: 10
                font.family: theme ? theme.fontFamily : "Inter"
                elide: Text.ElideRight
            }
            Text {
                text: Math.round(BrightnessService.value * 100) + "%"
                color: theme ? theme.text : "#c2c5c6"
                font.pixelSize: 11
                font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }

        LevelSlider {
            Layout.fillWidth: true
            theme: root.theme
            value: BrightnessService.value
            onMoved: function(v) {
                if (root.syncBoth && BrightnessService.externalAvailable)
                    BrightnessService.setBoth(v)
                else
                    BrightnessService.setValue(v)
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: theme ? theme.border : "#66376075"; opacity: 0.55 }

        // Harici monitör
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            ColorizedIcon {
                source: root._icon + "computer-symbolic.svg"
                iconSize: 18
                iconColor: BrightnessService.externalAvailable
                    ? (theme ? theme.active : "#a6ddd3")
                    : (theme ? theme.textMuted : "#7fa8bc")
            }
            Text {
                Layout.fillWidth: true
                text: BrightnessService.externalName
                color: BrightnessService.externalAvailable
                    ? (theme ? theme.text : "#c2c5c6")
                    : (theme ? theme.textMuted : "#7fa8bc")
                font.pixelSize: 10
                font.family: theme ? theme.fontFamily : "Inter"
                elide: Text.ElideRight
            }
            Text {
                text: BrightnessService.externalAvailable
                    ? Math.round(BrightnessService.externalValue * 100) + "%"
                    : "yok"
                color: BrightnessService.externalAvailable
                    ? (theme ? theme.text : "#c2c5c6")
                    : (theme ? theme.textMuted : "#7fa8bc")
                font.pixelSize: 11
                font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
            }
        }

        LevelSlider {
            Layout.fillWidth: true
            theme: root.theme
            enabled: BrightnessService.externalAvailable
            opacity: BrightnessService.externalAvailable ? 1 : 0.45
            value: BrightnessService.externalValue
            onMoved: function(v) {
                if (root.syncBoth)
                    BrightnessService.setBoth(v)
                else
                    BrightnessService.setExternal(v)
            }
        }

        Text {
            Layout.fillWidth: true
            visible: !BrightnessService.externalAvailable
            text: BrightnessService.externalToolAvailable
                ? "Harici monitör algılanamadı"
                : "Harici monitör için ddcutil gerekli"
            color: theme ? theme.warn : "#d09caa"
            font.pixelSize: 9
            font.family: theme ? theme.fontFamily : "Inter"
            wrapMode: Text.Wrap
        }
    }
}
