// ============================================================
// RENKLİ İKON BİLEŞENİ — SVG ikonları MultiEffect ile
// istenilen renge boyar. Tek renkli ikonlar için kullanılır.
// ============================================================
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property url source: ""         // SVG dosya yolu
    property color iconColor: "#c5c5c5"
    property int iconSize: 16

    width: iconSize
    height: iconSize
    implicitWidth: iconSize
    implicitHeight: iconSize

    // Kaynak resim (görünmez, MultiEffect'e kaynak olur)
    Image {
        id: img
        anchors.fill: parent
        source: root.source
        sourceSize: Qt.size(48, 48)
        fillMode: Image.PreserveAspectFit
        smooth: true
        antialiasing: true
        mipmap: true
        visible: false
    }

    // Çoklu efekt: renklendirme (colorization)
    MultiEffect {
        anchors.fill: parent
        source: img
        // Material Symbols SVG'leri siyah dolgulu gelir; MultiEffect'in
        // colorization'ı çarpma tabanlı olduğu için önce beyaza çekilir.
        brightness: 1.0
        colorization: 1.0
        colorizationColor: root.iconColor
    }
}
