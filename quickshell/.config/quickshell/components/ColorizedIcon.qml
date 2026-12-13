// ============================================================
// RENKLİ İKON BİLEŞENİ — SVG ikonları MultiEffect ile
// istenilen renge boyar. Tek renkli ikonlar için kullanılır.
//
// Netlik: kaynak SVG sabit 64x64 fiziksel dokuya rasterize
// edilir. Böylece Qt6'nın 1.25x kesirli ölçeklemede DPR'yi
// 1'e yuvarlamasından kaynaklanan düşük çözünürlük oluşmaz.
// ============================================================
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property url source: ""         // SVG dosya yolu
    property color iconColor: "#c5c5c5"
    property int iconSize: 16

    width: Math.round(iconSize)
    height: Math.round(iconSize)
    implicitWidth: width
    implicitHeight: height

    // Kaynak resim (görünmez, MultiEffect'e kaynak olur)
    Image {
        id: img
        width: 64
        height: 64
        source: root.source
        sourceSize: Qt.size(64, 64)
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        antialiasing: true
        visible: false
        layer.enabled: true
        layer.textureSize: Qt.size(64, 64)
        layer.smooth: true
    }

    // Çoklu efekt: renklendirme (colorization)
    MultiEffect {
        anchors.fill: parent
        source: img
        antialiasing: true
        // Kaynak ikonlar #c5c5c5 / #2e3436 dolgulu gelir; colorization
        // çarpma tabanlı olduğu için önce beyaza çekilir, sonra tam
        // istenen renge boyanır (#E4E4E8, #68D391, #63B3ED...).
        brightness: 1.0
        colorization: 1.0
        colorizationColor: root.iconColor
    }
}
