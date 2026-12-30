// ============================================================
// DİNAMİK ADA — 600x360 pano yöneticisi
// cliphist geçmişinde anlık arama, metin/renk/görsel önizleme,
// ↑/↓/Enter/Esc ve tek tıkla kopyalama. Ayrı pencere yoktur.
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool active: false

    signal closeRequested()

    readonly property var entries: ClipboardService.entries
    property var filtered: []
    property int selectedIndex: 0
    property string status: ""

    readonly property var current: (selectedIndex >= 0 && selectedIndex < filtered.length)
        ? filtered[selectedIndex] : null
    readonly property color textColor: theme ? theme.text : "#E8E8EC"
    readonly property color brightColor: theme ? theme.textBright : "#FFFFFF"
    readonly property color mutedColor: theme ? theme.textMuted : "#9A9AA4"
    readonly property color accentColor: theme ? theme.accentBright : "#FFFFFF"
    readonly property string fontFamily: theme ? theme.fontFamily : "Inter"

    onActiveChanged: {
        if (active)
            _activate()
    }

    Component.onCompleted: {
        if (active)
            _activate()
    }

    function _activate() {
        status = ""
        searchField.text = ""
        selectedIndex = 0
        _rebuild()
        ClipboardService.refresh()
        focusTimer.restart()
    }

    onCurrentChanged: {
        if (active)
            ClipboardService.previewEntry(current)
    }

    function _rebuild() {
        var q = String(searchField.text || "").toLowerCase().trim()
        var list = ClipboardService.entries || []
        var arr = []
        for (var i = 0; i < list.length; i++) {
            var e = list[i]
            if (!e)
                continue
            if (q === "" || String(e.label || e.preview || "").toLowerCase().indexOf(q) >= 0)
                arr.push(e)
        }
        filtered = arr
        if (selectedIndex >= arr.length)
            selectedIndex = Math.max(0, arr.length - 1)
        if (selectedIndex < 0)
            selectedIndex = 0

        if (arr.length === 0) {
            ClipboardService.previewEntry(null)
        } else {
            Qt.callLater(function() {
                ClipboardService.previewEntry(root.current)
                if (listView)
                    listView.positionViewAtIndex(root.selectedIndex, ListView.Contain)
            })
        }
    }

    function _select(i) {
        if (i < 0 || i >= filtered.length)
            return
        selectedIndex = i
        if (listView)
            listView.positionViewAtIndex(i, ListView.Contain)
    }

    // Mıknatıs/dalga etkisi: seçili (fareyle hover edilen veya klavyeyle
    // gezilen) satıra uzaklık ağırlığı. 0 = kendisi, 1 = hemen komşu;
    // 2+ nötr (dalga kısa ve derli toplu kalsın).
    function _proximity(idx) {
        if (idx < 0 || selectedIndex < 0) return 0
        var d = Math.abs(idx - selectedIndex)
        if (d === 0) return 1
        if (d === 1) return 0.6
        return 0
    }

    function _copySelected() {
        if (!current)
            return
        status = ""
        ClipboardService.copyEntry(current)
    }

    Timer {
        id: focusTimer
        interval: 180
        repeat: false
        onTriggered: searchField.forceActiveFocus()
    }

    Connections {
        target: ClipboardService
        function onEntriesChanged() {
            if (root.active)
                root._rebuild()
        }
        function onCopied() {
            if (root.active)
                root.closeRequested()
        }
        function onCopyFailed(msg) {
            if (root.active)
                root.status = msg
        }
    }

    // Ada gövdesi zaten opak #0A0A0C; burada yalnızca üst ışık var.
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 1
        height: 1
        radius: 1
        color: Qt.rgba(1, 1, 1, 0.07)
    }

    PopupGrabHandle {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        onClicked: root.closeRequested()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: theme ? theme.popupPad : 14
        anchors.rightMargin: theme ? theme.popupPad : 14
        anchors.bottomMargin: theme ? theme.popupPad : 14
        anchors.topMargin: (theme ? theme.popupPad : 14) + 4
        spacing: 8

        // ---- arama + kapat ----
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            radius: 10
            color: theme ? theme.empty : "#131315"
            border.width: 1
            border.color: searchField.activeFocus
                ? (theme ? theme.border : "#4A4A54") : "transparent"

            // Büyüteç — fonta bağlı kalmadan çizilir
            Item {
                id: magnifier
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16

                Rectangle {
                    width: 10
                    height: 10
                    radius: 5
                    color: "transparent"
                    border.width: 1.5
                    border.color: root.mutedColor
                }

                Rectangle {
                    width: 1.5
                    height: 5
                    radius: 1
                    color: root.mutedColor
                    x: 10
                    y: 9
                    rotation: -45
                    transformOrigin: Item.TopLeft
                }
            }

            TextInput {
                id: searchField
                anchors.left: magnifier.right
                anchors.leftMargin: 9
                anchors.right: rightInfo.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                color: root.brightColor
                font.pixelSize: 13
                font.family: root.fontFamily
                selectionColor: root.accentColor
                selectedTextColor: "#0A0A0C"
                clip: true

                onTextChanged: root._rebuild()

                Keys.onUpPressed: (event) => {
                    root._select(root.selectedIndex - 1)
                    event.accepted = true
                }
                Keys.onDownPressed: (event) => {
                    root._select(root.selectedIndex + 1)
                    event.accepted = true
                }
                Keys.onReturnPressed: (event) => {
                    root._copySelected()
                    event.accepted = true
                }
                Keys.onEscapePressed: (event) => {
                    root.closeRequested()
                    event.accepted = true
                }
            }

            Text {
                anchors.left: searchField.left
                anchors.verticalCenter: parent.verticalCenter
                visible: searchField.text === ""
                text: "Panodan ara…"
                color: root.mutedColor
                font: searchField.font
            }

            Row {
                id: rightInfo
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.filtered.length + " / " + root.entries.length
                    color: root.mutedColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
                }

                Rectangle {
                    width: 22
                    height: 22
                    radius: 6
                    color: closeHover.containsMouse ? (theme ? theme.hover : "#1C1C1E") : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: root.textColor
                        font.pixelSize: 14
                        font.family: root.fontFamily
                    }

                    MouseArea {
                        id: closeHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }
            }
        }

        // ---- liste + önizleme ----
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 340
                clip: true

                // Satırlar %5 büyürken 10 px yan boşluk içinde kalır; dış Item
                // hem dikey kaydırmayı hem yatay taşma kırpmasını yapar.
                ListView {
                    id: listView
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - 20
                    clip: false
                    model: root.filtered
                    currentIndex: root.selectedIndex
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Item {
                        id: row
                        width: listView.width
                        height: 50
                        readonly property real prox: root._proximity(index)
                        scale: 1 + 0.06 * prox
                        z: prox * 100

                        Behavior on scale {
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }

                        Rectangle {
                            id: rowBg
                            anchors.fill: parent
                            radius: 8
                            color: theme ? theme.hover : "#2A2A32"
                            // Renk yalnızca üzerinde olunan/seçili satırda; komşular
                            // sadece büyüyüp öne çıkar, renk almaz.
                            opacity: index === root.selectedIndex ? 1 : 0
                            Behavior on opacity {
                                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            // Tür rozeti / renk kutusu
                            Item {
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 7
                                    color: theme ? theme.empty : "#1C1C22"
                                    visible: modelData.kind !== "color"

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.kind === "image" ? "▣" : "T"
                                        color: root.textColor
                                        font.pixelSize: 12
                                        font.bold: true
                                        font.family: root.fontFamily
                                    }
                                }

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 22
                                    height: 22
                                    radius: 5
                                    color: modelData.color
                                    border.color: Qt.rgba(1, 1, 1, 0.35)
                                    border.width: 1
                                    visible: modelData.kind === "color"
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.label
                                    color: root.selectedIndex === index ? root.brightColor : root.textColor
                                    font.pixelSize: 11
                                    font.family: root.fontFamily
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.kind === "image" ? "Görsel"
                                        : (modelData.kind === "color" ? "Renk" : "Metin")
                                    color: root.mutedColor
                                    font.pixelSize: 9
                                    font.family: root.fontFamily
                                }
                            }

                            Text {
                                visible: root.selectedIndex === index
                                text: "↵"
                                color: root.accentColor
                                font.pixelSize: 12
                                font.family: root.fontFamily
                            }
                        }

                        MouseArea {
                            id: rowHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root._select(index)
                            onClicked: {
                                root._select(index)
                                root._copySelected()
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 24
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    visible: root.filtered.length === 0
                    text: ClipboardService.loading
                        ? "Pano okunuyor…"
                        : (root.entries.length === 0 ? "Pano geçmişi boş" : "Eşleşen öğe yok")
                    color: root.mutedColor
                    font.pixelSize: 11
                    font.family: root.fontFamily
                }
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: theme ? theme.border : "#2A2A32"
                opacity: 0.55
            }

            // ---- önizleme ----
            Rectangle {
                Layout.preferredWidth: 196
                Layout.fillHeight: true
                radius: 10
                color: theme ? theme.empty : "#131315"
                border.color: theme ? theme.border : "#262628"
                border.width: 1
                clip: true

                Image {
                    id: imgPreview
                    anchors.fill: parent
                    anchors.margins: 8
                    visible: root.current !== null && root.current.kind === "image"
                        && ClipboardService.previewImage !== ""
                    source: ClipboardService.previewImage
                    sourceSize.width: 400
                    sourceSize.height: 260
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                }

                Column {
                    visible: root.current !== null && root.current.kind === "color"
                    anchors.centerIn: parent
                    spacing: 10

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 144
                        height: 90
                        radius: 10
                        color: root.current ? root.current.color : "transparent"
                        border.color: theme ? theme.textMuted : "#909092"
                        border.width: 1
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.current ? String(root.current.preview).toUpperCase() : ""
                        color: root.brightColor
                        font.pixelSize: 11
                        font.bold: true
                        font.family: root.fontFamily
                    }
                }

                Flickable {
                    id: previewFlick
                    visible: root.current !== null && root.current.kind === "text"
                    anchors.fill: parent
                    anchors.margins: 10
                    clip: true
                    contentWidth: width
                    contentHeight: previewText.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    Text {
                        id: previewText
                        width: parent.width
                        text: ClipboardService.previewText
                        color: root.textColor
                        font.pixelSize: 10
                        font.family: root.fontFamily
                        lineHeight: 1.25
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: !root.current
                    text: "Önizleme\niçin öğe seç"
                    horizontalAlignment: Text.AlignHCenter
                    color: root.mutedColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
                }

                Text {
                    anchors.centerIn: parent
                    visible: root.current !== null && root.current.kind === "image"
                        && ClipboardService.previewImage === ""
                        && !ClipboardService.previewLoading
                    text: ClipboardService.previewText !== "" ? ClipboardService.previewText : "Önizleme yok"
                    color: root.mutedColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
                }

                Text {
                    anchors.centerIn: parent
                    visible: ClipboardService.previewLoading
                    text: "Önizleme…"
                    color: root.mutedColor
                    font.pixelSize: 10
                    font.family: root.fontFamily
                }
            }
        }

        // ---- alt bilgi ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "↑↓ Gezin · Enter Kopyala · Esc Kapat"
                color: root.mutedColor
                font.pixelSize: 9
                font.family: root.fontFamily
            }

            Item { Layout.fillWidth: true }

            Text {
                text: root.status !== ""
                    ? root.status
                    : (ClipboardService.loading ? "Yükleniyor…" : "")
                color: root.status !== "" ? (theme ? theme.warn : "#E6E6E6") : root.mutedColor
                font.pixelSize: 9
                font.family: root.fontFamily
            }
        }
    }
}
