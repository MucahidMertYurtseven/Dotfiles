// ============================================================
// UYGULAMA DURUMU (Singleton) — popup/OSD/DND durumlarını
// tüm bileşenler arasında paylaşmak için merkezi state
// ============================================================
pragma Singleton
import QtQuick
import Quickshell.Hyprland

QtObject {
    property string activePopup: ""          // hangi popup açık
    property string popupScreen: ""          // popup hangi monitörde açık (screen.name)
    property bool dndEnabled: false          // rahatsız etmeyin
    property bool hasNotifs: false           // okunmamış bildirim var mı
    property int notifCount: 0               // takip edilen bildirim sayısı
    property string lastClosedPopup: ""      // dış tıklamayla kapanan popup
    property double lastClosedAt: 0          // kapanma zamanı (ms)
    property double popupOpenedAt: 0         // açılma zamanı (ms)
    property string controlCenterTab: "wifi"  // Kontrol Merkezi aktif sekmesi
    property int controlCenterHeight: 340     // Kontrol Merkezi dinamik yüksekliği

    // OSD durumu
    property string osdType: ""      // "volume" | "brightness" | "layout"
    property real osdValue: 0
    property int osdTimer: 0
    property string osdScreen: ""    // OSD hangi monitörde gösterilecek
    property string toastScreen: ""  // toast hangi monitörde gösterilecek

    function focusedScreenName() {
        return Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }

    function showOsd(type, value) {
        osdType = type
        osdValue = value
        osdScreen = focusedScreenName()
        osdTimer++
    }

    function toggleDnd() {
        dndEnabled = !dndEnabled
    }
}
