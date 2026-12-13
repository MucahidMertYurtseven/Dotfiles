// ============================================================
// DİNAMİK ADA — 700x164 yatay duvar kağıdı tekerleği
// Merkez kart tam opak; komşular kademeli küçülür/solar.
// Tekerlek, touchpad, sol/sağ ok, Enter ve tıklama destekli.
// ============================================================
import QtQuick
import QtQuick.Effects
import Quickshell
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool active: false

    signal closeRequested()

    readonly property real cardW: 180
    readonly property real cardH: 101

    property var items: []
    property bool loading: false
    property string error: ""
    property int currentIndex: 0
    property bool _firstLoad: true

    property real _wheelAccum: 0
    property double _wheelLast: 0

    // Tema komutu gönderildi; qs-core'un "theme" ack'ini bekliyoruz.
    property bool _themePending: false
    property string _themePath: ""

    readonly property color textColor: theme ? theme.text : "#E8E8EC"
    readonly property color brightColor: theme ? theme.textBright : "#FFFFFF"
    readonly property color mutedColor: theme ? theme.textMuted : "#9A9AA4"
    readonly property color accentColor: theme ? theme.accentBright : "#FFFFFF"
    readonly property color bgColor: theme ? theme.bgDark : "#0A0A0C"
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
        refresh()
        Qt.callLater(function() { listView.forceActiveFocus() })
    }

    function refresh() {
        if (items.length === 0)
            loading = true
        error = ""
        core.send("wallpapers_refresh", {})
    }

    function _load(data) {
        var list = data.items || []
        var arr = []
        for (var i = 0; i < list.length; i++) {
            var it = list[i]
            if (!it || !it.path)
                continue
            arr.push({
                path: String(it.path),
                thumb: "file://" + String(it.thumb || ""),
                name: String(it.name || "")
            })
        }
        items = arr
        loading = false
        error = arr.length === 0 ? "Duvar kağıdı bulunamadı" : ""
        // StrictlyEnforceRange ilk yerleşimde merkeze en yakın kartı
        // seçebiliyor; ilk kartı (veya korunan indeksi) açıkça merkezle.
        if (listView.currentIndex >= arr.length)
            listView.currentIndex = 0
        Qt.callLater(function() {
            if (listView.count > 0) {
                var idx = root._firstLoad ? 0
                    : Math.max(0, Math.min(listView.count - 1, root.currentIndex))
                root._firstLoad = false
                listView.currentIndex = idx
                root.currentIndex = idx
                listView.positionViewAtIndex(idx, ListView.Center)
            }
            listView.forceActiveFocus()
        })
    }

    function _step(delta) {
        if (items.length === 0)
            return
        var next = listView.currentIndex + delta
        next = Math.max(0, Math.min(items.length - 1, next))
        if (next !== listView.currentIndex)
            listView.currentIndex = next
    }

    function _applyCurrent() {
        var it = items[currentIndex]
        if (!it || !it.path)
            return
        // Duvar kağıdını uygula; tema türetmesi canlı olarak aksın.
        Quickshell.execDetached(["awww", "img",
            "--transition-type", "fade",
            "--transition-duration", "1.5", it.path])
        Quickshell.execDetached(["cp", it.path, "/tmp/qs_current_wallpaper.png"])
        _themePath = it.path
        _themePending = true
        if (!core.send("theme_generate", { image: it.path, auto: true, live: true }))
            themeRetryTimer.restart()
        else
            themeAckTimer.restart()
    }

    Timer {
        id: themeAckTimer
        interval: 900
        repeat: false
        onTriggered: {
            if (!root._themePending)
                return
            // qs-core yanıt vermedi; adayı kilitlemeyelim.
            root._themePending = false
            root.closeRequested()
        }
    }

    Timer {
        id: themeRetryTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (!root._themePending)
                return
            if (core.send("theme_generate",
                    { image: root._themePath, auto: true, live: true })) {
                themeAckTimer.restart()
            } else {
                root._themePending = false
                root.closeRequested()
            }
        }
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic === "theme") {
                if (root._themePending) {
                    root._themePending = false
                    themeAckTimer.stop()
                    themeRetryTimer.stop()
                    root.closeRequested()
                }
                return
            }
            if (topic !== "wallpapers" || !data)
                return
            root._load(data)
        }
    }

    // ---- başlık ----
    Item {
        id: header
        anchors.top: parent.top
        anchors.topMargin: 14
        anchors.left: parent.left
        anchors.right: parent.right
        height: 30

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 15
            anchors.verticalCenter: parent.verticalCenter
            text: "Duvar Kağıtları"
            color: root.brightColor
            font.pixelSize: 13
            font.bold: true
            font.family: root.fontFamily
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(300, parent.width - 280)
            horizontalAlignment: Text.AlignHCenter
            visible: root.items.length > 0
            text: {
                var it = root.items[root.currentIndex]
                return it ? it.name : ""
            }
            color: root.mutedColor
            font.pixelSize: 11
            font.family: root.fontFamily
            elide: Text.ElideMiddle
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.items.length > 0
                text: (root.currentIndex + 1) + " / " + root.items.length
                color: root.mutedColor
                font.pixelSize: 10
                font.family: root.fontFamily
            }

            Rectangle {
                width: 22
                height: 22
                radius: 6
                color: closeHover.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"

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

    // ---- yatay tekerlek ----
    ListView {
        id: listView
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: 2
        anchors.bottomMargin: 6
        orientation: ListView.Horizontal
        spacing: 18
        // İlk/son kartın da ekran ortasına gelebilmesi için yan boşluk.
        leftMargin: (width - root.cardW) / 2
        rightMargin: (width - root.cardW) / 2
        clip: true
        focus: true
        model: root.items
        keyNavigationWraps: false
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: (width - root.cardW) / 2
        preferredHighlightEnd: (width - root.cardW) / 2
        highlightMoveDuration: 260
        snapMode: ListView.SnapToItem
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 600
        currentIndex: 0

        onCurrentIndexChanged: root.currentIndex = Math.max(0, currentIndex)

        Keys.onReturnPressed: (event) => {
            root._applyCurrent()
            event.accepted = true
        }
        Keys.onEnterPressed: (event) => {
            root._applyCurrent()
            event.accepted = true
        }
        Keys.onEscapePressed: (event) => {
            root.closeRequested()
            event.accepted = true
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: (wheel) => {
                var dx = wheel.angleDelta.x
                var dy = wheel.angleDelta.y
                var d = Math.abs(dx) > Math.abs(dy) ? dx : dy
                if (d === 0)
                    return
                root._wheelAccum += d
                if (Math.abs(root._wheelAccum) < 120)
                    return
                var now = Date.now()
                if (now - root._wheelLast < 220)
                    return
                root._wheelLast = now
                var step = root._wheelAccum < 0 ? 1 : -1
                root._wheelAccum = 0
                root._step(step)
            }
        }

        delegate: Item {
            id: cardDelegate
            width: root.cardW
            height: root.cardH

            readonly property real _pitch: width + listView.spacing
            readonly property real _d: Math.abs((x + width / 2)
                - (listView.contentX + listView.width / 2)) / _pitch

            scale: _d < 1
                ? 1.0 - 0.20 * _d
                : Math.max(0.62, 0.80 - 0.18 * (_d - 1))
            opacity: _d < 1
                ? 1.0 - 0.35 * _d
                : Math.max(0.30, 0.65 - 0.35 * (_d - 1))
            transformOrigin: Item.Center
            z: 2 - Math.min(1, _d)

            // Kart zemini
            Rectangle {
                anchors.fill: parent
                radius: 12
                color: "#121216"
            }

            Image {
                id: cardImage
                anchors.fill: parent
                source: modelData.thumb
                sourceSize.width: 400
                sourceSize.height: 225
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                visible: false
            }

            Rectangle {
                id: cardMask
                anchors.fill: parent
                radius: 12
                color: "#FFFFFF"
                layer.enabled: true
                visible: true
                z: -1
            }

            MultiEffect {
                anchors.fill: parent
                source: cardImage
                maskEnabled: true
                maskSource: cardMask
                visible: cardImage.status === Image.Ready
            }

            // Seçili kart çerçevesi
            Rectangle {
                anchors.fill: parent
                anchors.margins: -1
                radius: 13
                color: "transparent"
                border.width: index === listView.currentIndex ? 2 : 1
                border.color: index === listView.currentIndex
                    ? root.accentColor
                    : Qt.rgba(1, 1, 1, 0.14)
            }

            // Merkez kartta uygula ipucu
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 34
                radius: 12
                visible: index === listView.currentIndex
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: "#B8000000" }
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    text: "↵ Uygula"
                    color: root.brightColor
                    font.pixelSize: 9
                    font.bold: true
                    font.family: root.fontFamily
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (index === listView.currentIndex)
                        root._applyCurrent()
                    else
                        listView.currentIndex = index
                }
            }
        }
    }

    // Kenar fade-out: yanlara kayan kartlar ada zeminiyle yumuşakça birleşir.
    Rectangle {
        id: leftEdgeFade
        anchors.left: parent.left
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        width: 86
        enabled: false
        z: 6
        bottomLeftRadius: 24
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0.0
                color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 1.0)
            }
            GradientStop {
                position: 0.55
                color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.70)
            }
            GradientStop {
                position: 1.0
                color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.0)
            }
        }
    }

    Rectangle {
        id: rightEdgeFade
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        width: 86
        enabled: false
        z: 6
        bottomRightRadius: 24
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0.0
                color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.0)
            }
            GradientStop {
                position: 0.45
                color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 0.70)
            }
            GradientStop {
                position: 1.0
                color: Qt.rgba(root.bgColor.r, root.bgColor.g, root.bgColor.b, 1.0)
            }
        }
    }

    // Boş / yükleniyor durumu
    Text {
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        visible: root.items.length === 0
        text: root.loading ? "Duvar kağıtları yükleniyor…"
            : (root.error !== "" ? root.error : "Duvar kağıdı bulunamadı")
        color: root.mutedColor
        font.pixelSize: 11
        font.family: root.fontFamily
    }
}
