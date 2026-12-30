// ============================================================
// Apple Bento greetd giriş ekranı — Quickshell + Quickshell.Services.Greetd
// Tüm ekranlarda duvar kağıdı; giriş kartı yalnızca aktif ekranda.
// ============================================================
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Greetd

ShellRoot {
    id: root

    // Bento paleti (bar / lockscreen ile aynı monokrom dil + durum renkleri)
    readonly property color bgDark: "#0A0A0C"
    readonly property color cardBg: "#141418"
    readonly property color capsuleBg: "#1F1F24"
    readonly property color textMain: "#E4E4E8"
    readonly property color textMuted: "#9A9AA2"
    readonly property color green: "#68D391"
    readonly property color blue: "#63B3ED"
    readonly property color red: "#F87171"
    readonly property color borderSoft: "#26262B"
    readonly property string fontFamily: "Inter"

    property string activeScreen: ""
    // Greetd oturum adı çalışma ortamından gelir; sabit kullanıcı adı yok.
    property string userName: (Quickshell.env("USER") || Quickshell.env("LOGNAME") || "")
    property string displayName: userName
    property string sessionName: "Hyprland"
    property string password: ""
    property string errorText: ""
    property string statusText: ""
    property bool busy: false
    property bool launching: false
    property int failureTick: 0
    property string _pendingPassword: ""

    readonly property bool greetdAvailable: Greetd.available

    function screenExists(name) {
        if (!name) return false
        for (var i = 0; i < Quickshell.screens.length; i++) {
            var s = Quickshell.screens[i]
            if (s && s.name === name) return true
        }
        return false
    }

    function setActive(name) {
        if (!name || root.activeScreen === name) return
        root.activeScreen = name
    }

    function ensureActiveScreen() {
        if (root.screenExists(root.activeScreen)) return
        var f = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        if (root.screenExists(f)) {
            root.activeScreen = f
        } else if (Quickshell.screens.length > 0) {
            root.activeScreen = Quickshell.screens[0].name
        } else {
            root.activeScreen = ""
        }
    }

    Component.onCompleted: {
        root.ensureActiveScreen()
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            root.ensureActiveScreen()
        }
    }

    function submit() {
        if (root.busy || root.password.length === 0) return
        root.errorText = ""
        root.statusText = "Doğrulanıyor…"
        root._pendingPassword = root.password
        root.busy = true
        Greetd.createSession(root.userName)
    }

    function powerAction(action) {
        // Uyku / Yeniden Başlat / Kapat — greetd oturumunda systemctl
        var cmd = action === "suspend" ? "suspend"
            : action === "reboot" ? "reboot" : "poweroff"
        Quickshell.execDetached(["systemctl", cmd])
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (!responseRequired) return
            Greetd.respond(root._pendingPassword)
        }
        function onAuthFailure(message) {
            Greetd.cancelSession()
            root.busy = false
            root._pendingPassword = ""
            root.password = ""
            root.statusText = ""
            root.errorText = message || "Yanlış şifre"
            root.failureTick++
        }
        function onReadyToLaunch() {
            root.busy = true
            root.launching = true
            root.statusText = "Oturum başlatılıyor…"
            Greetd.launch(
                ["/usr/bin/uwsm", "start", "-e", "-D", "Hyprland", "hyprland.desktop"],
                ["XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=Hyprland",
                 "XDG_SESSION_DESKTOP=Hyprland"]
            )
        }
        function onLaunched() {
            root.launching = true
            root.statusText = "Oturum başlatılıyor…"
        }
        function onError(error) {
            Greetd.cancelSession()
            root.busy = false
            root._pendingPassword = ""
            root.password = ""
            root.statusText = ""
            root.errorText = error || "Giriş hatası"
            root.failureTick++
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: scr
            property var modelData
            readonly property bool isActive: root.activeScreen === modelData.name

            screen: modelData
            anchors.top: true
            anchors.left: true
            anchors.right: true
            anchors.bottom: true
            exclusiveZone: 0
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "greetd:bento"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: scr.isActive
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            // ---- arka plan: tüm ekranlarda duvar kağıdı ----
            Rectangle {
                anchors.fill: parent
                color: root.bgDark
            }

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#141418" }
                    GradientStop { position: 0.55; color: "#0A0A0C" }
                    GradientStop { position: 1.0; color: "#0A0A0C" }
                }
                opacity: wallpaperImage.status === Image.Ready ? 0 : 0.6
            }

            Image {
                id: wallpaperImage
                anchors.fill: parent
                source: "file:///etc/greetd/wallpaper"
                fillMode: Image.PreserveAspectCrop
                asynchronous: false
                cache: false
                smooth: true
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }

            // Okunabilirlik için koyu Bento perdesi
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0.04, 0.04, 0.047, 0.62)
            }

            // Aktif ekran takibi (fare hangi ekrana girerse giriş kartı orada)
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                onEntered: root.setActive(scr.modelData.name)
                onPositionChanged: root.setActive(scr.modelData.name)
                onClicked: root.setActive(scr.modelData.name)
            }

            // ---- giriş kartı: yalnızca aktif ekranda ----
            Item {
                id: cardWrap
                anchors.centerIn: parent
                width: Math.min(540, parent.width - 48)
                height: cardColumn.implicitHeight
                visible: scr.isActive
                opacity: 0
                scale: 0.92
                transformOrigin: Item.Center

                Component.onCompleted: {
                    if (scr.isActive) {
                        opacity = 1
                        scale = 1
                    }
                }
                onVisibleChanged: {
                    if (visible) {
                        opacity = 1
                        scale = 1
                        Qt.callLater(function() {
                            if (passwordInput)
                                passwordInput.forceActiveFocus()
                        })
                    }
                }

                Behavior on opacity {
                    NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: 400
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.4
                    }
                }

                Connections {
                    target: root
                    function onActiveScreenChanged() {
                        if (scr.isActive) {
                            cardWrap.opacity = 1
                            cardWrap.scale = 1
                            Qt.callLater(function() {
                                if (passwordInput)
                                    passwordInput.forceActiveFocus()
                            })
                        }
                    }
                }

                ColumnLayout {
                    id: cardColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    spacing: 14

                    // ============ 1) ÜST KART: saat + tarih + profil ============
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 176
                        radius: 24
                        color: root.cardBg
                        border.color: root.borderSoft
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 24
                            anchors.rightMargin: 20
                            anchors.topMargin: 18
                            anchors.bottomMargin: 18
                            spacing: 16

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 2

                                Text {
                                    id: clockText
                                    text: "00:00"
                                    color: root.textMain
                                    font.family: root.fontFamily
                                    font.pixelSize: 68
                                    font.weight: Font.Bold
                                    font.letterSpacing: -2
                                }

                                Text {
                                    id: dateText
                                    text: ""
                                    color: root.textMuted
                                    font.family: root.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.Medium
                                }
                            }

                            // Kullanıcı profil kapsülü
                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: profileRow.implicitWidth + 24
                                implicitHeight: 46
                                radius: 16
                                color: root.capsuleBg
                                border.color: root.borderSoft
                                border.width: 1

                                RowLayout {
                                    id: profileRow
                                    anchors.centerIn: parent
                                    spacing: 10

                                    Rectangle {
                                        width: 28
                                        height: 28
                                        radius: 14
                                        color: root.textMain
                                        Text {
                                            anchors.centerIn: parent
                                            text: root.displayName.length > 0
                                                ? root.displayName.charAt(0).toUpperCase() : "M"
                                            color: root.bgDark
                                            font.family: root.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.Bold
                                        }
                                    }
                                    Text {
                                        text: root.displayName
                                        color: root.textMain
                                        font.family: root.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                        }
                    }

                    // ============ 2) MERKEZ KART: şifre + oturum ============
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: centerColumn.implicitHeight + 40
                        radius: 24
                        color: root.cardBg
                        border.color: root.borderSoft
                        border.width: 1

                        ColumnLayout {
                            id: centerColumn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 20
                            anchors.rightMargin: 20
                            anchors.topMargin: 20
                            spacing: 12

                            // Maskeli şifre kapsülü
                            Item {
                                Layout.fillWidth: true
                                implicitHeight: 56

                                Rectangle {
                                    id: passwordCapsule
                                    anchors.fill: parent
                                    radius: 16
                                    color: root.capsuleBg
                                    border.width: (root.errorText !== "" || passwordInput.activeFocus) ? 2 : 1
                                    border.color: root.errorText !== ""
                                        ? root.red
                                        : (passwordInput.activeFocus ? root.green : root.borderSoft)
                                    Behavior on border.color {
                                        ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
                                    }
                                }

                                TextInput {
                                    id: passwordInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 18
                                    anchors.rightMargin: 66
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: TextInput.Password
                                    passwordCharacter: "●"
                                    passwordMaskDelay: 0
                                    inputMethodHints: Qt.ImhSensitiveData
                                    color: root.textMain
                                    font.family: root.fontFamily
                                    font.pixelSize: 15
                                    selectionColor: root.green
                                    selectedTextColor: root.bgDark
                                    enabled: !root.busy && !root.launching
                                    activeFocusOnPress: true
                                    clip: true
                                    onTextChanged: root.password = text
                                    onAccepted: root.submit()
                                    Keys.onReturnPressed: (event) => {
                                        root.submit()
                                        event.accepted = true
                                    }
                                    Keys.onEnterPressed: (event) => {
                                        root.submit()
                                        event.accepted = true
                                    }
                                }

                                Text {
                                    anchors.left: passwordInput.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: passwordInput.text === ""
                                    text: "Şifre"
                                    color: root.textMuted
                                    font.family: root.fontFamily
                                    font.pixelSize: 15
                                }

                                // Sağdaki Enter ipucu kapsülü
                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 46
                                    height: 28
                                    radius: 10
                                    color: root.password.length > 0 && !root.busy
                                        ? root.green : root.capsuleBg
                                    border.color: root.password.length > 0 && !root.busy
                                        ? root.green : root.borderSoft
                                    border.width: 1
                                    Text {
                                        anchors.centerIn: parent
                                        text: "↵"
                                        color: root.password.length > 0 && !root.busy
                                            ? root.bgDark : root.textMuted
                                        font.family: root.fontFamily
                                        font.pixelSize: 14
                                        font.bold: true
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        enabled: root.password.length > 0 && !root.busy
                                        onClicked: root.submit()
                                    }
                                }
                            }

                            // Hata / durum satırı
                            Text {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 16
                                visible: root.errorText !== "" || root.statusText !== ""
                                text: root.errorText !== "" ? root.errorText : root.statusText
                                color: root.errorText !== "" ? root.red : root.textMuted
                                font.family: root.fontFamily
                                font.pixelSize: 12
                                horizontalAlignment: Text.AlignHCenter
                            }

                            // Oturum seçici kapsülü
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 44
                                radius: 14
                                color: root.capsuleBg
                                border.color: root.borderSoft
                                border.width: 1

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 16
                                    anchors.rightMargin: 16
                                    spacing: 10

                                    Rectangle {
                                        width: 8
                                        height: 8
                                        radius: 4
                                        color: root.blue
                                    }
                                    Text {
                                        text: "Oturum"
                                        color: root.textMuted
                                        font.family: root.fontFamily
                                        font.pixelSize: 12
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: root.sessionName
                                        color: root.blue
                                        font.family: root.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: "▾"
                                        color: root.textMuted
                                        font.family: root.fontFamily
                                        font.pixelSize: 11
                                    }
                                }
                            }

                            // greetd bağlantı uyarısı (yalnızca test/geliştirme ortamı)
                            Text {
                                Layout.fillWidth: true
                                visible: !root.greetdAvailable
                                text: "greetd soketi bulunamadı"
                                color: root.textMuted
                                font.family: root.fontFamily
                                font.pixelSize: 10
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }

                        // Yanlış şifrede sarsılma animasyonu
                        transform: Translate { id: shakeTranslate; x: 0 }
                        SequentialAnimation {
                            id: shakeAnim
                            PropertyAction { target: shakeTranslate; property: "x"; value: 0 }
                            NumberAnimation { target: shakeTranslate; property: "x"; to: -12; duration: 55 }
                            NumberAnimation { target: shakeTranslate; property: "x"; to: 12;  duration: 55 }
                            NumberAnimation { target: shakeTranslate; property: "x"; to: -9;  duration: 50 }
                            NumberAnimation { target: shakeTranslate; property: "x"; to: 9;   duration: 50 }
                            NumberAnimation { target: shakeTranslate; property: "x"; to: -6;  duration: 45 }
                            NumberAnimation { target: shakeTranslate; property: "x"; to: 6;   duration: 45 }
                            NumberAnimation { target: shakeTranslate; property: "x"; to: -3;  duration: 40 }
                            NumberAnimation { target: shakeTranslate; property: "x"; to: 3;   duration: 40 }
                            NumberAnimation { target: shakeTranslate; property: "x"; to: 0;   duration: 35 }
                        }
                        Connections {
                            target: root
                            function onFailureTickChanged() {
                                shakeAnim.restart()
                            }
                        }
                    }

                    // ============ 3) ALT KAPSÜL: güç butonları ============
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 68
                        radius: 20
                        color: root.cardBg
                        border.color: root.borderSoft
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            anchors.topMargin: 10
                            anchors.bottomMargin: 10
                            spacing: 9

                            Repeater {
                                model: [
                                    { "label": "Uyku", "icon": "☾", "action": "suspend" },
                                    { "label": "Yeniden Başlat", "icon": "↻", "action": "reboot" },
                                    { "label": "Kapat", "icon": "⏻", "action": "poweroff" }
                                ]

                                Rectangle {
                                    id: powerBtn
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 14
                                    color: pm.containsMouse ? "#26262B" : root.capsuleBg
                                    border.color: root.borderSoft
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: 8
                                        Text {
                                            text: modelData.icon
                                            color: root.textMain
                                            font.family: root.fontFamily
                                            font.pixelSize: 16
                                        }
                                        Text {
                                            text: modelData.label
                                            color: root.textMuted
                                            font.family: root.fontFamily
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                        }
                                    }

                                    MouseArea {
                                        id: pm
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.powerAction(modelData.action)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Saat/tarih zamanlayıcısı (ekran başına değil root'ta tutulur gibi
            // görünse de burada hafif; 1 sn)
            property date nowDate: new Date()
            Timer {
                interval: 1000
                running: true
                repeat: true
                triggeredOnStart: true
                onTriggered: {
                    scr.nowDate = new Date()
                    var d = scr.nowDate
                    var hh = String(d.getHours()).padStart(2, "0")
                    var mm = String(d.getMinutes()).padStart(2, "0")
                    clockText.text = hh + ":" + mm
                    var months = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
                        "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]
                    var days = ["Pazar", "Pazartesi", "Salı", "Çarşamba",
                        "Perşembe", "Cuma", "Cumartesi"]
                    dateText.text = days[d.getDay()] + ", " + d.getDate() + " "
                        + months[d.getMonth()] + " " + d.getFullYear()
                }
            }
        }
    }
}
