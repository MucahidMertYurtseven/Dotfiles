import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import qs.services
import Quickshell
import Quickshell.Wayland
import "./weather"

Item {
    id: root
    property Item theme: null
    property bool open: false
    property bool islandMode: false
    property bool islandVisible: true
    property alias islandPage: weatherIslandContent.page

    implicitWidth: popupItem.width
    implicitHeight: popupItem.implicitHeight

    Rectangle {
        id: popupItem
        width: root.islandMode ? 640 : 620
        implicitHeight: root.islandMode
            ? 360
            : Math.min(650, (mainLoader.item ? mainLoader.item.implicitHeight : 0))
        color: root.islandMode ? "transparent" : (theme ? theme.bgPopupBlur : "#000000")
        radius: root.islandMode ? 0 : (theme ? theme.popupRadius : 24)
        border.color: theme ? theme.border : "#262628"
        border.width: root.islandMode ? 0 : 1
        clip: true

        Loader {
            id: mainLoader
            anchors.fill: parent
            active: !root.islandMode
            sourceComponent: RowLayout {
                anchors.fill: parent
                anchors.margins: 0
                spacing: 0

            // ==========================================
            // SOL SÜTUN: Genel Durum ve Döngüler (%40)
            // ==========================================
            Item {
                Layout.fillHeight: true
                Layout.preferredWidth: parent.width * 0.44

                Rectangle {
                    anchors.fill: parent
                    color: "#0cffffff"
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 8

                    WeatherHeader {
                        theme: root.theme
                        cityChangeEnabled: !root.islandMode
                        showCityHint: !root.islandMode
                    }

                    Item { Layout.fillHeight: true }

                    WeatherMoonCycle {
                        theme: root.theme
                        Layout.fillWidth: true
                    }
                }
            }

            // ==========================================
            // SAĞ SÜTUN: Detaylar ve Tahmin (%60)
            // ==========================================
            ScrollView {
                id: rightScrollView
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical.policy: ScrollBar.AlwaysOff

                ColumnLayout {
                    id: rightContent
                    width: rightScrollView.availableWidth
                    spacing: 8

                    Item { Layout.preferredHeight: 12 } // top margin equiv

                    WeatherForecast {
                        theme: root.theme
                        Layout.fillWidth: true
                        Layout.rightMargin: 20
                        Layout.leftMargin: 20
                    }

                    WeatherDetailsGrid {
                        theme: root.theme
                        Layout.fillWidth: true
                        Layout.rightMargin: 20
                        Layout.leftMargin: 20
                    }
                    
                    Item { Layout.preferredHeight: 12 } // bottom margin equiv
                }
            }
            }
        }

        WeatherIslandContent {
            id: weatherIslandContent
            anchors.fill: parent
            visible: root.islandMode
            islandVisible: root.islandVisible
            theme: root.theme
        }
    }
}
