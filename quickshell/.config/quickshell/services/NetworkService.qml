// ============================================================
// AĞ SERVİSİ (Singleton) — Wi-Fi ve Bluetooth yönetimi
// Quickshell'in native NetworkManager ve BlueZ modüllerini kullanır.
// nmcli / bluetoothctl çıktısı parse edilmez; her şey DBus üzerinden
// reaktif gelir (tarama, sinyal, bağlantı, batarya, eşleştirme).
// ============================================================
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Bluetooth

Item {
    id: root
    visible: false

    readonly property string _icons: Quickshell.shellDir + "/bar/icons/"
    // ---------------- Wi-Fi ----------------
    readonly property var wifiDevice: {
        var list = Networking.devices.values
        for (var i = 0; i < list.length; i++) {
            if (list[i].type === DeviceType.Wifi)
                return list[i]
        }
        return null
    }

    readonly property bool wifiAvailable: wifiDevice !== null
    readonly property bool wifiEnabled: Networking.wifiEnabled
    readonly property bool wifiHardwareEnabled: Networking.wifiHardwareEnabled
    readonly property bool wifiScanning: wifiDevice ? wifiDevice.scannerEnabled : false
    readonly property var wifiNetworks: wifiDevice ? wifiDevice.networks.values : []
    readonly property int wifiState: wifiDevice ? wifiDevice.state : ConnectionState.Unknown
    readonly property bool wifiConnecting: wifiState === ConnectionState.Connecting
    readonly property bool wifiConnected: wifiState === ConnectionState.Connected

    readonly property var connectedWifi: {
        if (!wifiDevice || wifiState === ConnectionState.Disconnected
                || wifiState === ConnectionState.Disconnecting)
            return null
        var list = wifiNetworks
        for (var i = 0; i < list.length; i++) {
            if (list[i].connected || list[i].state === ConnectionState.Connected)
                return list[i]
        }
        return null
    }

    readonly property string connectedSsid: connectedWifi ? connectedWifi.name : ""
    readonly property real connectedSignal: connectedWifi ? connectedWifi.signalStrength : 0
    readonly property string wifiStatusText: {
        if (!wifiEnabled) return "Kapalı"
        if (wifiConnecting) return "Bağlanıyor..."
        if (connectedSsid !== "") return connectedSsid
        return "Bağlı değil"
    }

    // Bağlı olan en üstte, bilinen ağlar önde, sonra sinyal gücüne göre
    readonly property var wifiNetworksSorted: {
        var arr = wifiNetworks.slice()
        arr.sort(function(a, b) {
            if (a.connected !== b.connected) return a.connected ? -1 : 1
            if (a.known !== b.known) return a.known ? -1 : 1
            return (b.signalStrength || 0) - (a.signalStrength || 0)
        })
        return arr
    }

    // ---------------- Bluetooth ----------------
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btAvailable: btAdapter !== null
    readonly property bool btEnabled: btAdapter ? btAdapter.enabled : false
    readonly property bool btDiscovering: btAdapter ? btAdapter.discovering : false
    readonly property bool btPairable: btAdapter ? btAdapter.pairable : false
    readonly property var btDevices: btAdapter ? btAdapter.devices.values : []

    // Eşleştirme durumu (popup'ta geri bildirim için)
    property string btPairState: ""      // "" | "pairing" | "failed"
    property string btPairError: ""

    readonly property var btDevicesSorted: {
        var arr = btDevices.slice()
        arr.sort(function(a, b) {
            if (a.connected !== b.connected) return a.connected ? -1 : 1
            if (a.paired !== b.paired) return a.paired ? -1 : 1
            return root.btDisplayName(a).localeCompare(root.btDisplayName(b))
        })
        return arr
    }

    readonly property int btConnectedCount: {
        var n = 0
        for (var i = 0; i < btDevices.length; i++)
            if (btDevices[i].connected) n++
        return n
    }

    readonly property var btConnectedDevice: {
        if (!btEnabled) return null
        for (var i = 0; i < btDevices.length; i++)
            if (btDevices[i].connected) return btDevices[i]
        return null
    }

    readonly property string btStatusText: {
        if (!btEnabled) return "Kapalı"
        if (btConnectedDevice) return root.btDisplayName(btConnectedDevice)
        return "Bağlı değil"
    }

    // Başlangıç ve bağlantı değişimlerinde D-Bus gecikmesini telafi et.
    function refreshNow() {
        if (wifiDevice && wifiEnabled) {
            if (!wifiDevice.scannerEnabled)
                wifiDevice.scannerEnabled = true
        }
        if (btAdapter && btEnabled) {
            ensureBtPairable()
            if (!btAdapter.discovering)
                btAdapter.discovering = true
        }
    }

    Component.onCompleted: {
        refreshNow()
        verifyTimer.start()
    }

    Connections {
        target: root.wifiDevice
        function onStateChanged() {
            if (root.wifiDevice
                    && (root.wifiDevice.state === ConnectionState.Disconnected
                        || root.wifiDevice.state === ConnectionState.Connecting
                        || root.wifiDevice.state === ConnectionState.Connected)) {
                root.refreshNow()
                // Bağlantı değişiminde başlatılan tarama sürekli açık kalmasın;
                // aksi halde arka planda 10 saniyede bir tüm bantlar taranır.
                scanStopTimer.restart()
            }
        }
    }

    Timer {
        id: verifyTimer
        interval: 800
        repeat: false
        onTriggered: {
            root.refreshNow()
            scanStopTimer.restart()
        }
    }

    Timer {
        id: scanStopTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (root.wifiDevice) root.wifiDevice.scannerEnabled = false
            if (root.btAdapter) root.btAdapter.discovering = false
        }
    }

    // ---------------- Wi-Fi işlemleri ----------------
    function setWifiEnabled(on) {
        Networking.wifiEnabled = !!on
    }

    function toggleWifi() {
        Networking.wifiEnabled = !Networking.wifiEnabled
    }

    function setWifiScanning(on) {
        if (!wifiDevice) return
        on = !!on
        if (wifiDevice.scannerEnabled !== on)
            wifiDevice.scannerEnabled = on
    }

    function rescanWifi() {
        if (!wifiDevice) return
        wifiDevice.scannerEnabled = false
        rescanTimer.restart()
    }

    function connectWifi(net, psk) {
        if (!net) return
        if (psk !== undefined && psk !== null && String(psk).length > 0)
            net.connectWithPsk(String(psk))
        else
            net.connect()
    }

    function disconnectWifi() {
        if (connectedWifi)
            connectedWifi.disconnect()
    }

    function forgetWifi(net) {
        if (net)
            net.forget()
    }

    function wifiIsSecured(net) {
        return net ? net.security !== WifiSecurityType.Open : false
    }

    function wifiIsEnterprise(net) {
        if (!net) return false
        var s = net.security
        return s === WifiSecurityType.Wpa2Eap
            || s === WifiSecurityType.WpaEap
            || s === WifiSecurityType.Wpa3SuiteB192
            || s === WifiSecurityType.Leap
    }

    function wifiSecurityText(net) {
        if (!net) return ""
        if (net.security === WifiSecurityType.Open) return "Açık"
        return WifiSecurityType.toString(net.security)
    }

    // Bar ikonu: bağlıyken her zaman kalın (excellent) varyant kullanılır.
    // Sinyal gücüne göre ince/kalın geçişi yalnızca ağ listesinde yapılır.
    function wifiSignalIcon(strength, connected) {
        return connected
            ? _icons + "network-wireless-signal-excellent-symbolic.svg"
            : _icons + "network-wireless-signal-none-symbolic.svg"
    }

    // Ağ listesi için sinyal gücüne göre kademeli ikon.
    function wifiNetworkIcon(strength) {
        var s = strength || 0
        if (s > 0.70) return _icons + "network-wireless-signal-excellent-symbolic.svg"
        if (s > 0.40) return _icons + "network-wireless-signal-ok-symbolic.svg"
        if (s > 0.18) return _icons + "network-wireless-signal-weak-symbolic.svg"
        return _icons + "network-wireless-signal-none-symbolic.svg"
    }


    // ---------------- Bluetooth işlemleri ----------------
    function setBtEnabled(on) {
        if (btAdapter)
            btAdapter.enabled = !!on
    }

    function toggleBt() {
        if (btAdapter)
            btAdapter.enabled = !btAdapter.enabled
    }

    // BlueZ'de adaptör "pairable" kapalıysa eşleştirme reddedilebiliyor.
    // Tarama/eşleştirme öncesi açık olduğundan emin ol.
    function ensureBtPairable() {
        if (btAdapter && !btAdapter.pairable)
            btAdapter.pairable = true
    }

    function setBtScanning(on) {
        if (!btAdapter) return
        on = !!on
        if (on) ensureBtPairable()
        if (btAdapter.discovering !== on)
            btAdapter.discovering = on
    }

    function connectBt(dev) {
        if (!dev) return
        if (dev.connected) {
            dev.disconnect()
            return
        }
        if (dev.paired) {
            dev.connect()
            return
        }
        // Eşleşmemiş cihaz: önce pair; kısa süre sonra otomatik connect dene
        ensureBtPairable()
        root._pairingDevice = dev
        root._pairAttempts = 0
        root.btPairState = "pairing"
        root.btPairError = ""
        dev.pair()
        pairTimer.restart()
    }

    function forgetBt(dev) {
        if (dev)
            dev.forget()
    }

    function btDisplayName(dev) {
        if (!dev) return ""
        var n = dev.name || dev.deviceName || dev.address || "Bilinmeyen cihaz"
        // Bazı cihazlar adının sonuna ":/" gibi çöp karakterler ekliyor
        n = String(n).replace(/[:\/\\\s]+$/, "").trim()
        return n.length > 0 ? n : (dev.address || "Bilinmeyen cihaz")
    }

    function btBatteryPct(dev) {
        if (!dev || !dev.batteryAvailable || dev.battery === undefined || dev.battery < 0)
            return -1
        var b = dev.battery
        return Math.round(b <= 1.0 ? b * 100 : b)
    }

    function btIconSource(dev) {
        if (!dev) return _icons + "network-bluetooth-activated-symbolic.svg"
        var ic = String(dev.icon || "")
        if (ic.indexOf("audio") >= 0 || ic.indexOf("headset") >= 0 || ic.indexOf("headphone") >= 0)
            return _icons + "audio-volume-high-symbolic.svg"
        if (ic.indexOf("keyboard") >= 0)
            return _icons + "input-keyboard-symbolic.svg"
        if (ic.indexOf("mouse") >= 0)
            return _icons + "computer-symbolic.svg"
        var sys = ic.length > 0 ? Quickshell.iconPath(ic) : ""
        if (sys && String(sys).length > 0)
            return sys
        return _icons + "network-bluetooth-activated-symbolic.svg"
    }

    // ---------------- Eski API uyumluluğu ----------------
    // Eski API uyumluluğu
    readonly property var networks: wifiNetworks
    function scan() { rescanWifi() }
    function toggle() { toggleWifi() }
    function btToggle() { toggleBt() }

    Timer {
        id: rescanTimer
        interval: 120
        repeat: false
        onTriggered: if (root.wifiDevice) root.wifiDevice.scannerEnabled = true
    }

    property var _pairingDevice: null
    property int _pairAttempts: 0
    Timer {
        id: pairTimer
        interval: 1200
        repeat: true
        running: false
        onTriggered: {
            if (!root._pairingDevice || root._pairAttempts >= 12) {
                if (root._pairingDevice && !root._pairingDevice.paired) {
                    root.btPairState = "failed"
                    root.btPairError = "Eşleşme başarısız. Cihazı eşleştirme moduna alıp tekrar dene."
                    pairErrorTimer.restart()
                }
                root._pairingDevice = null
                stop()
                return
            }
            root._pairAttempts++
            if (root._pairingDevice.paired) {
                if (!root._pairingDevice.connected)
                    root._pairingDevice.connect()
                root._pairingDevice = null
                root.btPairState = ""
                root.btPairError = ""
                stop()
            }
        }
    }

    Timer {
        id: pairErrorTimer
        interval: 8000
        repeat: false
        onTriggered: {
            if (root.btPairState === "failed") {
                root.btPairState = ""
                root.btPairError = ""
            }
        }
    }
}
