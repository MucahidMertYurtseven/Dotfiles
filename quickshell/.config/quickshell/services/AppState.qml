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
    readonly property string notifIcon: dndEnabled
        ? "notifications-disabled-symbolic.svg"
        : hasNotifs ? "notifications-unread-symbolic.svg" : "notifications-symbolic.svg"
    property string lastClosedPopup: ""      // dış tıklamayla kapanan popup
    property double lastClosedAt: 0          // kapanma zamanı (ms)
    property double popupOpenedAt: 0         // açılma zamanı (ms)
    property string controlCenterSection: "home" // hedef sayfa: home/wifi/bluetooth/notifications/battery/brightness/audio/power
    property string controlCenterPage: "home"    // o an gösterilen sayfa
    property bool standalonePage: false          // üst bardan doğrudan açılan bağımsız sayfa
    property int controlCenterHeight: 256        // Kontrol Merkezi kapsül yüksekliği
    property bool controlCenterKeyboard: false   // Wi-Fi şifre alanı gibi yazı gerektiren durumlar
    property int controlCenterRequest: 0         // aynı bölüme tekrar tıklamada sayfa/odak tetikleyicisi

    // Tek kaynak: Kontrol Merkezi kapsül yükseklikleri.
    function controlCenterPageHeight(page) {
        switch (page) {
            case "home": return 256
            case "power": return 312
            case "battery": return 346
            case "brightness": return 244
            case "volume": return 356
            default: return 360
        }
    }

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
