// ============================================================
// BİLDİRİM TOAST'I — sağ üstte kısa süreli bildirim balonu
// 7 saniye sonra veya tıklanınca otomatik kaybolur
// Üzerine gelince timer durur, böylece kullanıcı okuyabilir
// ============================================================
import QtQuick
import qs.components

Item {
    id: root
    property Item theme: null
    property int notifId: -1
    property string summary: ""
    property string body: ""
    property int urgency: 0

    signal dismissed(int id)
    signal clicked(int id)

    width: 320
    height: card.implicitHeight
    Behavior on y { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

    // Giriş animasyonu: scale bounce + opacity fade
    SequentialAnimation {
        id: enterAnim
        running: true
        PropertyAction { target: root; property: "scale"; value: 0.8 }
        PropertyAction { target: root; property: "opacity"; value: 0 }
        ParallelAnimation {
            NumberAnimation { target: root; property: "scale"; duration: 350; to: 1; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "opacity"; duration: 450; to: 1; easing.type: Easing.OutCubic }
        }
        ScriptAction { script: dismissTimer.restart() }
    }

    // Çıkış animasyonu: scale + fade
    SequentialAnimation {
        id: exitAnim
        running: false
        ParallelAnimation {
            NumberAnimation { target: root; property: "scale"; duration: 450; to: 0.8; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "opacity"; duration: 450; to: 0; easing.type: Easing.OutCubic }
        }
        ScriptAction { script: root.dismissed(root.notifId) }
    }

    // Çıkışı başlat (manuel)
    function startExit() {
        if (exitAnim.running) return
        dismissTimer.stop()
        exitAnim.restart()
    }

    // 7 saniye sonra otomatik kaybol
    Timer {
        id: dismissTimer
        interval: 7000
        running: false
        repeat: false
        onTriggered: root.startExit()
    }

    NotificationCard {
        id: card
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        theme: root.theme
        summary: root.summary
        body: root.body
        urgency: root.urgency
        cardColor: root.theme ? root.theme.bgPopupBlur : "#000000"
        cornerRadius: root.theme && root.theme.islandRadius !== undefined ? root.theme.islandRadius : 28
        shellOutline: true
        hoverHighlight: false
        bodyMaxLines: 1
        closeAlwaysVisible: true
        onClicked: {
            root.clicked(root.notifId)
            root.startExit()
        }
        onCloseRequested: root.startExit()
        onHoveredChanged: {
            if (hovered) dismissTimer.stop()
            else dismissTimer.restart()
        }
    }
}
