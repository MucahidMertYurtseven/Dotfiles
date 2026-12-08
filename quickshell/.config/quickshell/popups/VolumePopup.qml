// ============================================================
// SES POPUP'I — çıkış/giriş cihazları, seviyeler ve uygulama miksırı
// Pipewire / WirePlumber üzerinden native kontrol.
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"

    anchors.fill: parent

    // Popup arkaplanı
    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgPopupBlur : "#b2102935"
        radius: theme ? theme.popupRadius : 12
        border.color: theme ? theme.border : "#66376075"; border.width: 1
    }

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; margins: theme?.popupPad ?? 12 }
        spacing: 7

        // Başlık
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "Ses"
                color: theme ? theme.textBright : "#f7f7f7"
                font.pixelSize: 13
                font.bold: true
                font.family: theme ? theme.fontFamily : "monospace"
                Layout.fillWidth: true
            }
            Text {
                text: AudioService.ready ? "PipeWire" : "Bağlanıyor…"
                color: theme ? theme.textMuted : "#7fa8bc"
                font.pixelSize: 9
                font.family: theme ? theme.fontFamily : "monospace"
            }
        }

        // Çıkış
        Text {
            text: "ÇIKIŞ"
            color: theme ? theme.textMuted : "#7fa8bc"
            font.pixelSize: 9
            font.family: theme ? theme.fontFamily : "monospace"
        }

        Flow {
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: AudioService.outputDevices
                DeviceChip {
                    theme: root.theme
                    label: AudioService._label(modelData)
                    selected: AudioService.defaultOutput === modelData
                    onClicked: AudioService.setDefaultOutput(modelData)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ColorizedIcon {
                source: {
                    if (AudioService.muted) return root._icon + "audio-volume-muted-symbolic.svg"
                    if (AudioService.volume === 0) return root._icon + "audio-volume-off-symbolic.svg"
                    if (AudioService.volume >= 0.50) return root._icon + "audio-volume-high-symbolic.svg"
                    return root._icon + "audio-volume-medium-symbolic.svg"
                }
                iconSize: 20
                iconColor: AudioService.muted
                    ? (theme ? theme.warn : "#d09caa")
                    : (theme ? theme.text : "#c2c5c6")
            }

            Text {
                text: AudioService.muted ? "Sessiz" : Math.round(AudioService.volume * 100) + "%"
                color: theme ? theme.text : "#c2c5c6"
                font.pixelSize: 14
                font.bold: true
                font.family: theme ? theme.fontFamily : "monospace"
                Layout.fillWidth: true
            }

            Rectangle {
                width: 38; height: 26; radius: 6
                color: AudioService.muted
                    ? (theme ? theme.hover : "#5394b6")
                    : (theme ? theme.empty : "#336279")
                border.color: theme ? theme.border : "#66376075"
                border.width: 1
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: AudioService.muted
                        ? root._icon + "audio-volume-muted-symbolic.svg"
                        : root._icon + "audio-volume-high-symbolic.svg"
                    iconSize: 14
                    iconColor: AudioService.muted
                        ? (theme ? theme.warn : "#d09caa")
                        : (theme ? theme.text : "#c2c5c6")
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: AudioService.toggleMute()
                }
            }
        }

        LevelSlider {
            Layout.fillWidth: true
            theme: root.theme
            value: AudioService.volume
            muted: AudioService.muted
            onMoved: function(v) { AudioService.setVolume(v) }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: theme ? theme.border : "#66376075"; opacity: 0.55 }

        // Giriş / mikrofon
        Text {
            text: "GİRİŞ"
            color: theme ? theme.textMuted : "#7fa8bc"
            font.pixelSize: 9
            font.family: theme ? theme.fontFamily : "monospace"
        }

        Flow {
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: AudioService.inputDevices
                DeviceChip {
                    theme: root.theme
                    label: AudioService._label(modelData)
                    selected: AudioService.defaultInput === modelData
                    onClicked: AudioService.setDefaultInput(modelData)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ColorizedIcon {
                source: AudioService.micMuted
                    ? root._icon + "microphone-sensitivity-muted-symbolic.svg"
                    : root._icon + "microphone-sensitivity-high-symbolic.svg"
                iconSize: 18
                iconColor: AudioService.micMuted
                    ? (theme ? theme.warn : "#d09caa")
                    : (theme ? theme.text : "#c2c5c6")
            }

            Text {
                text: AudioService.micMuted ? "Mikrofon sessiz" : Math.round(AudioService.micVolume * 100) + "%"
                color: theme ? theme.text : "#c2c5c6"
                font.pixelSize: 13
                font.family: theme ? theme.fontFamily : "monospace"
                Layout.fillWidth: true
            }

            Rectangle {
                width: 38; height: 26; radius: 6
                color: AudioService.micMuted
                    ? (theme ? theme.hover : "#5394b6")
                    : (theme ? theme.empty : "#336279")
                border.color: theme ? theme.border : "#66376075"
                border.width: 1
                ColorizedIcon {
                    anchors.centerIn: parent
                    source: AudioService.micMuted
                        ? root._icon + "microphone-sensitivity-muted-symbolic.svg"
                        : root._icon + "microphone-sensitivity-high-symbolic.svg"
                    iconSize: 14
                    iconColor: AudioService.micMuted
                        ? (theme ? theme.warn : "#d09caa")
                        : (theme ? theme.text : "#c2c5c6")
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: AudioService.toggleMicMute()
                }
            }
        }

        LevelSlider {
            Layout.fillWidth: true
            theme: root.theme
            value: AudioService.micVolume
            muted: AudioService.micMuted
            onMoved: function(v) { AudioService.setMicVolume(v) }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: theme ? theme.border : "#66376075"; opacity: 0.55 }

        // Uygulama miksırı
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "UYGULAMALAR"
                color: theme ? theme.textMuted : "#7fa8bc"
                font.pixelSize: 9
                font.family: theme ? theme.fontFamily : "monospace"
                Layout.fillWidth: true
            }
            Text {
                text: AudioService.appStreams.length > 0 ? AudioService.appStreams.length + " aktif" : ""
                color: theme ? theme.textMuted : "#7fa8bc"
                font.pixelSize: 9
                font.family: theme ? theme.fontFamily : "monospace"
            }
        }

        ScrollView {
            id: appScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            ScrollBar.vertical.policy: ScrollBar.AsNeeded
            ScrollBar.vertical.interactive: true

            Column {
                width: appScroll.availableWidth
                spacing: 5

                Repeater {
                    model: AudioService.appStreams
                    Column {
                        id: appRow
                        width: parent.width
                        spacing: 2
                        property var node: modelData

                        RowLayout {
                            width: parent.width - 10
                            spacing: 6
                            Text {
                                text: appRow.node ? String(appRow.node.name) : ""
                                color: root.theme ? root.theme.text : "#c2c5c6"
                                font.pixelSize: 11
                                font.family: root.theme ? root.theme.fontFamily : "monospace"
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            Text {
                                text: appRow.node && appRow.node.audio
                                    ? (appRow.node.audio.muted ? "Sessiz" : Math.round(appRow.node.audio.volume * 100) + "%")
                                    : ""
                                color: root.theme ? root.theme.textMuted : "#7fa8bc"
                                font.pixelSize: 9
                                font.family: root.theme ? root.theme.fontFamily : "monospace"
                            }
                            Rectangle {
                                width: 26; height: 22; radius: 5
                                color: appRow.node && appRow.node.audio && appRow.node.audio.muted
                                    ? (root.theme ? root.theme.hover : "#5394b6")
                                    : (root.theme ? root.theme.empty : "#336279")
                                ColorizedIcon {
                                    anchors.centerIn: parent
                                    source: appRow.node && appRow.node.audio && appRow.node.audio.muted
                                        ? root._icon + "audio-volume-muted-symbolic.svg"
                                        : root._icon + "audio-volume-high-symbolic.svg"
                                    iconSize: 12
                                    iconColor: appRow.node && appRow.node.audio && appRow.node.audio.muted
                                        ? (root.theme ? root.theme.warn : "#d09caa")
                                        : (root.theme ? root.theme.text : "#c2c5c6")
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: AudioService.toggleAppMute(appRow.node)
                                }
                            }
                        }

                        LevelSlider {
                            width: parent.width - 10
                            theme: root.theme
                            value: appRow.node && appRow.node.audio ? appRow.node.audio.volume : 0
                            muted: appRow.node && appRow.node.audio ? appRow.node.audio.muted : false
                            onMoved: function(v) { AudioService.setAppVolume(appRow.node, v) }
                        }
                    }
                }

                Text {
                    width: parent.width
                    visible: AudioService.appStreams.length === 0
                    text: "Aktif uygulama sesi yok"
                    color: root.theme ? root.theme.textMuted : "#7fa8bc"
                    font.pixelSize: 10
                    font.family: root.theme ? root.theme.fontFamily : "monospace"
                    horizontalAlignment: Text.AlignHCenter
                    topPadding: 8
                }
            }
        }
    }
}
