// ============================================================
// RENKLİ İKON BİLEŞENİ — SVG ikonları MultiEffect ile
// istenilen renge boyar. Tek renkli ikonlar için kullanılır.
//
// Netlik: kaynak SVG, ekranın fiziksel piksel boyutunda
// rasterize edilir; böylece 1.0x ve 1.25x ekranlarda ara
// ölçekleme (48 -> 17 px) bulanıklığı oluşmaz.
// ============================================================
import QtQuick
import QtQuick.Effects
import QtQuick.Window

Item {
    id: root

    property url source: ""         // SVG dosya yolu
    property color iconColor: "#c5c5c5"
    property int iconSize: 16

    readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1

    width: Math.round(iconSize)
    height: Math.round(iconSize)
    implicitWidth: width
    implicitHeight: height

    // Kaynak resim (görünmez, MultiEffect'e kaynak olur)
    Image {
        id: img
        anchors.fill: parent
        source: root.source
        // Fiziksel piksel ile birebir: 1.0x'te 17px, 1.25x'te 21px.
        sourceSize: Qt.size(
            Math.max(1, Math.round(root.width * root._dpr)),
            Math.max(1, Math.round(root.height * root._dpr)))
        fillMode: Image.PreserveAspectFit
        smooth: true
        antialiasing: true
        mipmap: false
        visible: false
    }

    // Çoklu efekt: renklendirme (colorization)
    MultiEffect {
        anchors.fill: parent
        source: img
        antialiasing: true
        colorization: 1.0
        colorizationColor: root.iconColor
    }
}
