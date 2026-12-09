// ============================================================
// BİLDİRİM POPUP'I — sağ üstte bildirim listesini gösterir
// ListModel'e bağlıdır, her bildirimi tek tek veya topluca
// temizleme imkanı sağlar.
// ============================================================
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.components

Item {
    id: root
    property Item theme: null
    property bool open: false
    property bool dnd: false
    property var notificationModel: null     // shell.qml'deki ListModel
    signal toggleDnd()
    signal dismissNotif(int id)
    signal clearAll()

    readonly property string _icon: Quickshell.shellDir + "/bar/icons/"

    // Popup arkaplanı
    Rectangle {
        anchors.fill: parent
        color: theme ? theme.bgPopupBlur : "#b2102935"
        radius: theme ? theme.popupRadius : 12
        border.color: theme ? theme.border : "#66376075"; border.width: 1
    }

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; margins: theme?.popupPad ?? 12 }
        spacing: 8

        // Header: ikon + başlık + Tümünü Temizle + DND toggle
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Bildirim ikonu (DND / var / yok durumuna göre)
            ColorizedIcon {
                source: dnd ? root._icon + "notifications-disabled-symbolic.svg"
                    : (notificationModel && notificationModel.count > 0)
                        ? root._icon + "notifications-unread-symbolic.svg"
                        : root._icon + "notifications-symbolic.svg"
                iconSize: 18
                iconColor: dnd
                    ? (theme ? theme.warn : "#d09caa")
                    : (theme ? theme.text : "#c2c5c6")
            }

            // Başlık
            Text {
                text: dnd ? "Rahatsız Etmeyin Açık" : "Bildirimler"
                color: theme ? theme.text : "#c2c5c6"
                font.pixelSize: 13
                font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
                Layout.fillWidth: true
            }

            // DND toggle düğmesi
            Rectangle {
                width: 44; height: 24; radius: 12
                color: dnd ? (theme ? theme.warn : "#d09caa") : (theme ? theme.empty : "#336279")
                Rectangle {
                    x: dnd ? parent.width - width - 2 : 2; y: 2
                    width: 20; height: 20; radius: 10
                    color: dnd ? "#ffffff" : (theme ? theme.text : "#c2c5c6")
                    Behavior on x { NumberAnimation { duration: 150 } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleDnd()
                }
            }
        }

        // Ayraç çizgisi
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: theme ? theme.border : "#66376075"
            opacity: 0.6
        }

        // Bildirim listesi (kaydırılabilir)
        ScrollView {
            id: notifScroll
            Layout.fillHeight: true
            Layout.fillWidth: true
            clip: true
            visible: notificationModel ? notificationModel.count > 0 : false
            contentWidth: availableWidth
            ScrollBar.vertical.policy: ScrollBar.AsNeeded
            ScrollBar.vertical.interactive: true

            Column {
                width: notifScroll.availableWidth
                spacing: 6

                // Her bildirim için bir satır
                Repeater {
                    model: notificationModel

                    Rectangle {
                        id: notifItem
                        width: parent.width
                        implicitHeight: 54
                        radius: 6
                        color: ma.containsMouse
                            ? (theme ? theme.hover : "#5394b6")
                            : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 16
                            spacing: 8

                            // Önem derecesi çizgisi (toast ile uyumlu)
                            Rectangle {
                                width: 3; height: 40; radius: 1.5
                                Layout.alignment: Qt.AlignVCenter
                                color: urgency === 2 ? (theme ? theme.warn : "#d09caa")
                                     : urgency === 1 ? (theme ? theme.text : "#c2c5c6")
                                     : (theme ? theme.textMuted : "#7fa8bc")
                            }

                            // Bildirim görseli / uygulama ikonu
                            Rectangle {
                                width: 38; height: 38; radius: 6
                                Layout.alignment: Qt.AlignVCenter
                                color: theme ? theme.empty : "#336279"
                                clip: true
                                visible: (model.image || "") !== "" || (model.appIcon || "") !== ""

                                Image {
                                    anchors.fill: parent
                                    source: (model.image || "") !== ""
                                        ? model.image
                                        : Quickshell.iconPath(model.appIcon || "")
                                    sourceSize.width: 76
                                    sourceSize.height: 76
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                    visible: status === Image.Ready
                                }
                            }

                            // Bildirim içeriği: başlık + mesaj
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 2

                                Text {
                                    text: summary || ""
                                    color: theme ? theme.textBright : "#f7f7f7"
                                    font.pixelSize: 11
                                    font.bold: true
                                    font.family: theme ? theme.fontFamily : "Inter"
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: body || ""
                                    color: theme ? theme.text : "#c2c5c6"
                                    font.pixelSize: 10
                                    font.family: theme ? theme.fontFamily : "Inter"
                                    elide: Text.ElideRight
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    Layout.fillWidth: true
                                }
                            }

                            // Silme butonu (hover'da görünür)
                            Rectangle {
                                width: 22; height: 22; radius: 5
                                color: theme ? theme.hover : "#5394b6"
                                visible: ma.containsMouse
                                Layout.alignment: Qt.AlignVCenter

                                Rectangle {
                                    width: 12; height: 2; radius: 1
                                    anchors.centerIn: parent
                                    color: theme ? theme.text : "#c2c5c6"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        mouse.accepted = true
                                        root.dismissNotif(id)
                                    }
                                }
                            }
                        }

                        // Tüm satıra tıklayınca da sil
                        MouseArea {
                            id: ma
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton
                            onClicked: {
                                root.dismissNotif(id)
                            }
                        }
                    }
                }

            }
        }

        // Boş durum — ortalanmış ikon + açıklama
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: notificationModel ? notificationModel.count === 0 : true

            Column {
                anchors.centerIn: parent
                spacing: 8

                ColorizedIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    source: dnd ? root._icon + "notifications-disabled-symbolic.svg"
                        : root._icon + "notifications-symbolic.svg"
                    iconSize: 34
                    iconColor: theme ? theme.textMuted : "#7fa8bc"
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: dnd ? "Rahatsız Etmeyin açık" : "Bildirim yok"
                    color: theme ? theme.text : "#c2c5c6"
                    font.pixelSize: 12
                    font.bold: true
                    font.family: theme ? theme.fontFamily : "Inter"
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 190
                    horizontalAlignment: Text.AlignHCenter
                    text: dnd ? "Bildirimler sessize alındı."
                        : "Yeni bildirimler burada görünecek."
                    color: theme ? theme.textMuted : "#7fa8bc"
                    font.pixelSize: 9
                    font.family: theme ? theme.fontFamily : "Inter"
                    wrapMode: Text.WordWrap
                }
            }
        }

        // Tümünü temizle
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            visible: notificationModel ? notificationModel.count > 0 : false
            color: clearAllFooter.containsMouse
                ? (theme ? theme.hover : "#5394b6")
                : "transparent"
            radius: 6

            Text {
                anchors.centerIn: parent
                text: "Tümünü Temizle"
                color: clearAllFooter.containsMouse
                    ? (theme ? theme.textBright : "#f7f7f7")
                    : (theme ? theme.textMuted : "#7fa8bc")
                font.pixelSize: 11
                font.bold: true
                font.family: theme ? theme.fontFamily : "Inter"
            }

            MouseArea {
                id: clearAllFooter
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.clearAll()
            }
        }
    }
}
