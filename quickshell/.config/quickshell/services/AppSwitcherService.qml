// ============================================================
// UYGULAMA DEĞİŞTİRİCİ SERVİSİ (Singleton)
// qs-core `appSwitcher` konusunu dinler; açık uygulamaları, seçim
// oturumunu ve dairesel carousel konumunu yönetir.
// ============================================================
pragma Singleton
import QtQuick
import qs.components

Item {
    id: root
    visible: false

    // Dairesel görünür yuva yarıçapı: 3-4 uygulamada 3'lü, 5-6'da 5'li,
    // 7+ uygulamada 7'li görünüm. Varsayılan ada kapsülünde 7 küçük logo
    // kenar gölgeleriyle birlikte sığar.
    // Açık oturumda görünür yarıçap ve kapsül genişliği donar: uygulama açılıp
    // kapanırken barın genişliği/yerleşimi zıplamaz. Yeni oturumda güncellenir.
    // 7+ uygulamada 7 logo görünür; genişlikler kenar boşluğu ≈ ikon aralığı
    // (~6–8 px) olacak şekilde dar tutulur.
    readonly property int _defaultVisibleRadius: appCount >= 7 ? 3 : (appCount >= 5 ? 2 : 1)
    readonly property int _defaultCapsuleWidth: appCount >= 7 ? 186
        : (appCount >= 5 ? 146 : (appCount >= 2 ? 98 : 40))
    readonly property int visibleRadius: sessionOpen && _sessionRadius > 0
        ? _sessionRadius : _defaultVisibleRadius
    readonly property int capsuleWidth: sessionOpen && _sessionWidth > 0
        ? _sessionWidth : _defaultCapsuleWidth
    // Görünür yarıçapa ek güvenli kopya tamponu: hızlı/kesintisiz kaydırmada
    // canonical'a dönüş animasyon ortasında snap yapmasın (kesintisiz döngü).
    readonly property int copiesPerSide: visibleRadius + 2
    readonly property int slotCopyCount: 2 * copiesPerSide + 1

    property int _sessionRadius: 0
    property int _sessionWidth: 0
    property string _sessionActiveKey: ""
    property string _sessionActiveAddress: ""
    property bool sessionOpen: false
    property bool _hasSnapshot: false
    property var _lastData: null

    // Sunucudan gelen sıralı uygulamalar (kapalıyken MRU sırası).
    property var apps: []
    property string activeKey: ""
    property string activeAddress: ""
    property int revision: 0

    // Açık oturumdaki sarımsız (unwrapped) seçim konumu; dairesel
    // animasyonun yönünü kaybetmemek için canonical 0..n-1 ile sınırlı değil.
    property int selectedPos: 0

    readonly property int appCount: apps ? apps.length : 0
    readonly property int selectedIndex: appCount > 0
        ? ((selectedPos % appCount) + appCount) % appCount : -1
    readonly property string selectedKey: {
        if (selectedIndex < 0 || !apps || selectedIndex >= apps.length) return ""
        return String(apps[selectedIndex].key || "")
    }

    // Görünüm 5'li dairesel modelden canonical konuma sessizce dönecekken
    // (selectedPos/apps değişmeden önce) yayılır; tile animasyonları durdurulur.
    signal positionWillReset()
    // Oturum açıkken Hyprland'de aktif pencere bizim seçimimiz dışında
    // değiştiyse (başka pencereye tıklama, çalışma alanı değiştirme, pencere
    // kapanması vb.) yayılır; görünüm switcher'ı kapatır.
    signal externalFocusChanged()

    function hasSnapshot() { return root._hasSnapshot }
    // Shell açılışında CoreClient'ın bağlanıp snapshot almasını sağlar.
    function warmUp() { return root.appCount }

    CoreClient {
        id: core
        onMessage: function(topic, data) {
            if (topic !== "appSwitcher" || !data) return
            root._receive(data)
        }
    }

    function refreshNow() {
        core.send("app_switcher_refresh", {})
    }

    function _indexOfKey(list, key) {
        for (var i = 0; i < list.length; i++)
            if (String(list[i].key || "") === String(key || "")) return i
        return -1
    }

    function _receive(data) {
        root._hasSnapshot = true
        root._lastData = data
        root.revision = Number(data.revision || 0)
        if (!root.sessionOpen) {
            root.apps = data.apps || []
            root.activeKey = String(data.activeKey || "")
            root.activeAddress = String(data.activeAddress || "")
            root.selectedPos = 0
            return
        }
        root._applyOpen(data, false)
    }

    // Loader içeriği oluşturulduğunda çağrılır: sunucu sırasını dondur,
    // aktif uygulamayı merkeze seç ve tek seferlik doğrulama iste.
    function begin() {
        root.sessionOpen = true
        root._sessionRadius = root._defaultVisibleRadius
        root._sessionWidth = root._defaultCapsuleWidth
        root.selectedPos = 0
        root._sessionActiveKey = root._lastData
            ? String(root._lastData.activeKey || "") : ""
        root._sessionActiveAddress = root._lastData
            ? String(root._lastData.activeAddress || "") : ""
        if (root._lastData)
            root._applyOpen(root._lastData, true)
        else {
            root.apps = []
            root.selectedPos = 0
        }
        core.send("app_switcher_refresh", {})
    }

    // Oturum kapanınca (Esc/dış tık/odak değişimi/commit) ada katmanı klavye
    // odağını bırakır; qs-core aktif pencereyi kısa bir gecikmeyle yeniden
    // odaklar ki klavye odağı barda kilitli kalmasın.
    function end(refocusActive) {
        root.sessionOpen = false
        root._sessionRadius = 0
        root._sessionWidth = 0
        root._sessionActiveKey = ""
        root._sessionActiveAddress = ""
        if (refocusActive === true)
            core.send("app_switcher_refocus", {})
    }

    function _applyOpen(data, fresh) {
        var incoming = data.apps || []
        var nextActiveKey = String(data.activeKey || "")
        var nextActiveAddress = String(data.activeAddress || "")
        // Bizim commit'imiz dışında aktif pencere değiştiyse oturumu kapat.
        var focusChanged = !fresh && root.sessionOpen
            && (nextActiveKey !== root._sessionActiveKey
                || nextActiveAddress !== root._sessionActiveAddress)
        root._sessionActiveKey = nextActiveKey
        root._sessionActiveAddress = nextActiveAddress
        root.activeKey = nextActiveKey
        root.activeAddress = nextActiveAddress

        var oldApps = root.apps || []
        var oldKeys = []
        for (var oi = 0; oi < oldApps.length; oi++)
            oldKeys.push(String(oldApps[oi].key || ""))
        var prevKey = root.selectedKey
        var prevIndex = root.selectedIndex

        var byKey = {}
        for (var ni = 0; ni < incoming.length; ni++)
            byKey[String(incoming[ni].key || "")] = incoming[ni]

        var merged = []
        var seen = {}
        if (fresh) {
            for (var fi = 0; fi < incoming.length; fi++)
                merged.push(incoming[fi])
        } else {
            // Açıkken sıra zıplamasın: mevcut uygulamalar yerinde kalır,
            // yeni açılanlar sona eklenir, kapananlar çıkarılır.
            for (var i = 0; i < oldKeys.length; i++) {
                var k = oldKeys[i]
                if (byKey[k] !== undefined && !seen[k]) {
                    merged.push(byKey[k])
                    seen[k] = true
                }
            }
            for (var j = 0; j < incoming.length; j++) {
                var nk = String(incoming[j].key || "")
                if (!seen[nk]) {
                    merged.push(incoming[j])
                    seen[nk] = true
                }
            }
        }

        var mergedKeys = []
        for (var mi = 0; mi < merged.length; mi++)
            mergedKeys.push(String(merged[mi].key || ""))
        var orderChanged = fresh || mergedKeys.length !== oldKeys.length
        if (!orderChanged) {
            for (var ci = 0; ci < mergedKeys.length; ci++) {
                if (mergedKeys[ci] !== oldKeys[ci]) {
                    orderChanged = true
                    break
                }
            }
        }

        var targetKey = (fresh || oldKeys.length === 0) ? root.activeKey : prevKey
        if (fresh || oldKeys.length === 0) {
            if (root._indexOfKey(merged, targetKey) < 0)
                targetKey = merged.length > 0 ? String(merged[0].key || "") : ""
        } else if (root._indexOfKey(merged, targetKey) < 0) {
            if (merged.length === 0) {
                targetKey = ""
            } else {
                // Seçili uygulama kapandıysa en yakın komşuya geç.
                var near = prevIndex < 0 ? 0 : Math.min(prevIndex, merged.length - 1)
                targetKey = String(merged[near].key || "")
            }
        }

        var targetIndex = root._indexOfKey(merged, targetKey)
        if (targetIndex < 0) targetIndex = merged.length > 0 ? 0 : -1

        if (orderChanged || (!fresh && targetKey !== prevKey)) {
            // Sıra/kimlik değişti: canonical konuma sessizce otur.
            root.positionWillReset()
            root.apps = merged
            root.selectedPos = targetIndex < 0 ? 0 : targetIndex
        } else {
            root.apps = merged
        }
        if (focusChanged)
            root.externalFocusChanged()
    }

    function normalizePosition() {
        if (root.appCount <= 0) return
        if (root.selectedPos !== root.selectedIndex)
            root.selectedPos = root.selectedIndex
    }

    // Dairesel kopya modelinde (m=-C..C) görünür pencere ±R yuva olduğundan
    // güvenli selectedPos aralığı [-C*n+R, (C+1)*n-1-R]'tir (C = R+2 tampon).
    // Uzun kesintisiz kaydırmada bu aralıktan çıkılacaksa önce sessizce
    // canonical konuma dönülür; aksi halde merkez yuva için kopya bulunamaz.
    function _applyDelta(delta) {
        if (root.appCount <= 1 || delta === 0) return
        if (root.appCount >= 3) {
            var r = root.visibleRadius
            var c = root.copiesPerSide
            var next = root.selectedPos + delta
            var lo = -c * root.appCount + r
            var hi = (c + 1) * root.appCount - 1 - r
            if (next < lo || next > hi) {
                root.positionWillReset()
                root.selectedPos = root.selectedIndex
            }
        }
        root.selectedPos = root.selectedPos + delta
    }

    function move(delta) {
        root._applyDelta(delta)
    }

    function selectIndex(index) {
        var n = root.appCount
        if (n <= 0 || index < 0 || index >= n) return
        if (index === root.selectedIndex) return
        var d = index - root.selectedIndex
        if (d > n / 2) d -= n
        if (d < -n / 2) d += n
        root._applyDelta(d)
    }

    function activateSelected() {
        var idx = root.selectedIndex
        if (idx < 0 || !root.apps || idx >= root.apps.length) return
        var app = root.apps[idx]
        if (!app || !app.windows || app.windows.length === 0) return
        var address = String(app.windows[0].address || "")
        if (address === "") return
        core.send("app_switcher_activate", { address: address })
    }

    // Alt+Tab hızlı geçişi: qs-core'a en son kullanılan ikinci uygulamayı
    // (aktif uygulamadan farklı ilk MRU grubunu) odaklamasını söyler.
    function focusPreviousApp() {
        core.send("app_switcher_focus_previous", {})
    }
}
