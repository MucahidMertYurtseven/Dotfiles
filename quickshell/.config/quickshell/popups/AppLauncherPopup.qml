import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false

    signal closeRequested()

    property var _allApps: []
    property var _favorites: []
    property var _filteredApps: []
    property int _selectedIndex: 0

    anchors.fill: parent

    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgPopupBlur : "#000000"
        radius: theme && theme.islandRadius !== undefined ? theme.islandRadius : 28
        border.width: theme && theme.shellBorderWidth !== undefined ? theme.shellBorderWidth : 1
        border.color: theme && theme.shellBorderColor !== undefined ? theme.shellBorderColor : "#202024"
        antialiasing: true
        clip: true
    }

    onVisibleChanged: {
        if (visible) {
            _selectedIndex = 0
            _loadApps()
            searchField.text = ""
            searchField.forceActiveFocus()
        }
    }
    Component.onCompleted: _loadApps()

    function _loadApps() {
        core.send("apps_refresh", {})
    }

    function _toggleFav(file) {
        core.send("apps_toggle_favorite", { file: file })
    }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic !== "apps" || !data) return
            root._allApps = data.apps || []
            root._favorites = data.favorites || []
            root._filter()
        }
    }

    function _sameAppList(a, b) {
        if (a.length !== b.length) return false
        for (var i = 0; i < a.length; i++) {
            if (a[i].file !== b[i].file || a[i].name !== b[i].name ||
                a[i].comment !== b[i].comment || a[i].icon !== b[i].icon)
                return false
        }
        return true
    }

    function _filter() {
        var q = searchField.text.toLowerCase().trim()
        var prevList = root._filteredApps || []
        var selectedFile = (root._selectedIndex >= 0 && root._selectedIndex < prevList.length)
            ? String(prevList[root._selectedIndex].file || "") : ""
        // Favoriler app_favorites.json'daki kullanıcı sırasıyla önce gelir;
        // geri kalan uygulamalar alfabetiktir.
        var favRank = {}
        for (var fi = 0; fi < root._favorites.length; fi++) {
            if (!Object.prototype.hasOwnProperty.call(favRank, root._favorites[fi]))
                favRank[root._favorites[fi]] = fi
        }

        var result = []
        for (var i = 0; i < root._allApps.length; i++) {
            var a = root._allApps[i]
            if (q === "" || a.name.toLowerCase().indexOf(q) >= 0 || a.comment.toLowerCase().indexOf(q) >= 0) {
                result.push(a)
            }
        }

        result.sort(function(a, b) {
            var hasA = Object.prototype.hasOwnProperty.call(favRank, a.file)
            var hasB = Object.prototype.hasOwnProperty.call(favRank, b.file)
            if (hasA && hasB) return favRank[a.file] - favRank[b.file]
            if (hasA !== hasB) return hasA ? -1 : 1
            return a.name.localeCompare(b.name)
        })

        var same = _sameAppList(prevList, result)
        if (!same) root._filteredApps = result
        var newIndex = 0
        if (selectedFile !== "") {
            for (var si = 0; si < result.length; si++) {
                if (String(result[si].file || "") === selectedFile) {
                    newIndex = si
                    break
                }
            }
        }
        if (newIndex !== root._selectedIndex) root._selectedIndex = newIndex
        if (!same) {
            Qt.callLater(function() { if (appList) appList.positionViewAtBeginning() })
        }
    }

    function findSearchField() {
        return searchField
    }

    // Mıknatıs/dalga etkisi: seçili (fareyle hover edilen veya klavyeyle
    // gezilen) satıra uzaklık ağırlığı. 0 = kendisi, 1 = hemen komşu;
    // 2+ nötr (dalga kısa ve derli toplu kalsın).
    function _proximity(idx) {
        if (idx < 0 || root._selectedIndex < 0) return 0
        var d = Math.abs(idx - root._selectedIndex)
        if (d === 0) return 1
        if (d === 1) return 0.6
        return 0
    }

    function _launchSelected() {
        if (_selectedIndex >= 0 && _selectedIndex < root._filteredApps.length) {
            var app = root._filteredApps[_selectedIndex]
            if (app.file || app.exec) {
                // Exec temizliği ve Path/Terminal/Electron bayrakları qs-core
                // tarafında (apps.rs) yapılır; buraya yalnızca kimlik gönderilir.
                core.send("apps_launch", { file: app.file || "", exec: app.exec || "" })
                AppState.activePopup = ""
            }
        }
    }

    PopupGrabHandle {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        onClicked: root.closeRequested()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: theme ? theme.popupPad : 12
        anchors.rightMargin: theme ? theme.popupPad : 12
        anchors.bottomMargin: theme ? theme.popupPad : 12
        anchors.topMargin: (theme ? theme.popupPad : 12) + 4
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            radius: 6
            color: theme ? theme.hover : "#1C1C1E"

            TextInput {
                id: searchField
                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                verticalAlignment: Text.AlignVCenter
                color: theme ? theme.textBright : "#f7f7f7"
                font.pixelSize: 13
                font.family: theme ? theme.fontFamily : "Inter"
                clip: true

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 0
                    text: "Uygulama ara..."
                    color: theme ? theme.textMuted : "#909092"
                    font: parent.font
                    visible: parent.text === ""
                }

                onTextChanged: root._filter()
                Keys.onUpPressed: (event) => {
                    if (root._selectedIndex > 0) root._selectedIndex--
                    event.accepted = true
                }
                Keys.onDownPressed: (event) => {
                    if (root._selectedIndex < root._filteredApps.length - 1) root._selectedIndex++
                    event.accepted = true
                }
                Keys.onReturnPressed: (event) => {
                    root._launchSelected()
                    event.accepted = true
                }
                Keys.onEscapePressed: (event) => {
                    AppState.activePopup = ""
                    event.accepted = true
                }
                Component.onCompleted: forceActiveFocus()
            }
        }

        Rectangle {
            Layout.fillWidth: true; height: 1
            color: theme ? theme.border : "#262628"
            opacity: 0.6
        }

        // Dalga animasyonu için satırlar büyürken dış wrapper içinde kırpılır;
        // ListView kendi genişliğinden 12 px içeride durur ki %5 büyüme yatayda
        // taşmadan list kutusuna sığsın.
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            ListView {
                id: appList
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 30
                clip: false
                model: root._filteredApps
                currentIndex: root._selectedIndex
                spacing: 2

                onCurrentIndexChanged: {
                    root._selectedIndex = currentIndex
                }

                delegate: Item {
                    id: delegateRoot
                    width: appList.width
                    height: 38
                    readonly property real prox: root._proximity(index)
                    scale: 1 + 0.06 * prox
                    z: prox * 100

                    Behavior on scale {
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        id: rowBg
                        anchors.fill: parent
                        radius: 6
                        color: theme ? theme.hover : "#1C1C1E"
                        // Renk yalnızca üzerinde olunan/seçili satırda; komşular
                        // sadece büyüyüp öne çıkar, renk almaz.
                        opacity: index === root._selectedIndex ? 1 : 0
                        Behavior on opacity {
                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }
                    }

                    // Main click handler (defined first so it's behind the star)
                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root._selectedIndex = index
                            root._launchSelected()
                        }
                        onEntered: { root._selectedIndex = index }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.rightMargin: 8
                        spacing: 6

                        Image {
                            id: iconImg
                            source: modelData.icon ? "file://" + modelData.icon : ""
                            sourceSize { width: 48; height: 48 }
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            visible: status === Image.Ready
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Text {
                            text: "\u2699"
                            color: theme ? theme.text : "#c2c5c6"
                            font.pixelSize: 18
                            visible: !iconImg.visible
                            Layout.preferredWidth: 28
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Text {
                            text: modelData.name
                            color: index === root._selectedIndex
                                ? (theme ? theme.textBright : "#f7f7f7")
                                : (theme ? theme.text : "#c2c5c6")
                            font.pixelSize: 12
                            font.family: theme ? theme.fontFamily : "Inter"
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Text {
                            text: {
                                var favSet = {}
                                for (var fi = 0; fi < root._favorites.length; fi++)
                                    favSet[root._favorites[fi]] = true
                                return favSet[modelData.file] ? "\u2605" : "\u2606"
                            }
                            color: {
                                var favSet = {}
                                for (var fi = 0; fi < root._favorites.length; fi++)
                                    favSet[root._favorites[fi]] = true
                                return favSet[modelData.file] ? (theme ? theme.warn : "#E6E6E6") : (theme ? theme.textMuted : "#909092")
                            }
                            font.pixelSize: 20
                            Layout.preferredWidth: 28
                            Layout.alignment: Qt.AlignVCenter

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root._toggleFav(modelData.file)
                                    root._selectedIndex = index
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: root._filteredApps.length + " uygulama"
            color: theme ? theme.textMuted : "#909092"
            font.pixelSize: 10
            font.family: theme ? theme.fontFamily : "Inter"
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
