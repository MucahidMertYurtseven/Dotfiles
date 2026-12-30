"""Veri-güdümlü şema: yeni bir ayar alanı tek girdiyle eklenir.

Her alan: (key, başlık, alt açıklama, tür, ek seçenekler)
türler: int, float, bool, str, combo, color
"""
from __future__ import annotations

import unicodedata

SIDEBAR_GROUPS = [
    ("Görünüm", [
        ("profiles", "Görünüm Profilleri", "document-save-symbolic"),
        ("appearance", "Tema & Duvar Kağıdı", "applications-graphics-symbolic"),
        ("bar", "Bar & Dynamic Island", "view-grid-symbolic"),
    ]),
    ("Sistem", [
        ("general", "Güç & Pil", "preferences-system-symbolic"),
        ("displays", "Ekranlar", "video-display-symbolic"),
        ("window", "Pencereler", "window-new-symbolic"),
        ("shortcuts", "Kısayollar", "input-keyboard-symbolic"),
        ("audio", "Ses & Medya", "audio-speakers-symbolic"),
    ]),
]

SIDEBAR = [item for _group, items in SIDEBAR_GROUPS for item in items]

PAGE_SUBTITLES = {
    "profiles": "Duvar kağıtları, bar düzeni, pencere görünümü ve temayı tek profilde saklayın.",
    "appearance": "Her ekran için duvar kağıdı seçin, kırpın ve uygulamanın temasını belirleyin.",
    "bar": "Üst bardaki modülleri ve Dynamic Island yüzlerini açıp kapatın.",
    "general": "Güç profillerini, uyku süresini ve pil bilgisini yönetin.",
    "displays": "Ekran çözünürlükleri, ölçekleme, yerleşim ve çalışma alanlarını düzenleyin.",
    "window": "Pencere boşlukları, kenarlıklar, bulanıklık ve pencere kuralları.",
    "shortcuts": "Klavye kısayollarını görüntüleyin, ekleyin veya devre dışı bırakın.",
    "audio": "Ses çıkışı, mikrofon, Bluetooth ses profili ve medya kontrolleri.",
}

WINDOW_FIELDS = [
    {"key": "preserve_split", "title": "Bölünmüş düzeni koru", "sub": "Yeni pencere açılırken mevcut bölünmeyi korur", "kind": "bool"},
    {"key": "gaps_in", "title": "Pencereler arası boşluk", "sub": "Yan yana pencereler arasındaki iç boşluk (piksel)", "kind": "int", "min": 0, "max": 64},
    {"key": "gaps_out", "title": "Ekran kenarı boşluğu", "sub": "Pencereler ile ekran kenarları arasındaki boşluk (piksel)", "kind": "int", "min": 0, "max": 64},
    {"key": "border_size", "title": "Kenarlık kalınlığı", "sub": "Pencere kenarlığı kalınlığı (piksel); 0 = kapalı", "kind": "int", "min": 0, "max": 16},
    {"key": "rounding", "title": "Köşe yuvarlaklığı", "sub": "Pencere köşelerinin yuvarlaklığı (piksel)", "kind": "int", "min": 0, "max": 64},
    {"key": "rounding_power", "title": "Köşe yumuşaklığı", "sub": "Yuvarlaklık eğrisi (0–12; büyük değer daha yumuşak)", "kind": "int", "min": 0, "max": 12},
    {"key": "active_opacity", "title": "Etkin pencere opaklığı", "sub": "Odaktaki pencerenin saydamlığı (1.00 = tamamen opak)", "kind": "float", "min": 0.0, "max": 1.0, "step": 0.05, "digits": 2},
    {"key": "inactive_opacity", "title": "Arka plan pencere opaklığı", "sub": "Odak dışındaki pencerelerin saydamlığı", "kind": "float", "min": 0.0, "max": 1.0, "step": 0.05, "digits": 2},
    {"key": "blur.enabled", "title": "Arka plan bulanıklığı", "sub": "Yarı saydam pencerelerin arkasını bulanıklaştır", "kind": "bool"},
    {"key": "blur.size", "title": "Bulanıklık gücü", "sub": "Bulanıklık yarıçapı (piksel)", "kind": "int", "min": 0, "max": 64},
    {"key": "blur.passes", "title": "Bulanıklık geçişi", "sub": "Daha yüksek değer daha yumuşak ama daha maliyetli bulanıklık", "kind": "int", "min": 0, "max": 10},
    {"key": "blur.ignore_opacity", "title": "Opaklığı yok say", "sub": "Pencere tam opak olsa da bulanıklığı uygula", "kind": "bool"},
    {"key": "shadow.enabled", "title": "Pencere gölgesi", "sub": "Pencerelerin arkasına yumuşak gölge ekle", "kind": "bool"},
    {"key": "shadow.range", "title": "Gölge boyutu", "sub": "Gölgenin pencere çevresine yayıldığı mesafe (piksel)", "kind": "int", "min": 0, "max": 64},
    {"key": "shadow.color", "title": "Gölge rengi", "sub": "0xAARRGGBB biçiminde renk (örn. 0xee0a0a0a)", "kind": "str", "placeholder": "0xee0a0a0a"},
]

POWER_FIELDS = [
    {"key": "ac_profile", "title": "Prizde güç profili", "sub": "Priz takılıyken kullanılacak güç modu", "kind": "combo", "options": ["power-saver", "balanced", "performance"]},
    {"key": "battery_profile", "title": "Bataryada güç profili", "sub": "Pil ile çalışırken kullanılacak güç modu", "kind": "combo", "options": ["power-saver", "balanced", "performance"]},
    {"key": "auto_battery_saver", "title": "Bataryaya geçince tasarruf", "sub": "Prizden çıkınca seçili batarya profiline otomatik geç", "kind": "bool"},
    {"key": "sleep_minutes", "title": "Boşta uyku süresi", "sub": "Dakika; 0 = otomatik uyku kapalı", "kind": "int", "min": 0, "max": 240},
]

POWER_PROFILE_LABELS = [
    ("power-saver", "Güç tasarrufu"),
    ("balanced", "Dengeli"),
    ("performance", "Yüksek performans"),
]
POWER_PROFILE_VALUES = [v for v, _l in POWER_PROFILE_LABELS]
POWER_PROFILE_LABEL_BY_VALUE = {v: l for v, l in POWER_PROFILE_LABELS}

THEME_FIELDS = [
    {"key": "active_border", "title": "Pencere kenarlık rengi", "sub": "Otomatik için 'auto' veya '#rrggbb' biçiminde renk yazın", "kind": "str", "placeholder": "auto veya #b0a6dd"},
    {"key": "font_family", "title": "Yazı tipi", "sub": "Arayüzde kullanılan yazı tipi ailesi (örn. Inter)", "kind": "str", "placeholder": "Inter"},
    {"key": "gtk_theme", "title": "GTK teması", "sub": "Uygulamaların ve GTK pencerelerinin teması", "kind": "str", "placeholder": "Materia-dark"},
    {"key": "icon_theme", "title": "İkon teması", "sub": "Masaüstü simge seti", "kind": "str", "placeholder": "Papirus-Dark"},
    {"key": "cursor_theme", "title": "İmleç teması", "sub": "Fare imleci seti", "kind": "str", "placeholder": "Bibata-Modern-Ice"},
    {"key": "cursor_size", "title": "İmleç boyutu", "sub": "Piksel cinsinden fare imleci boyutu", "kind": "int", "min": 8, "max": 96},
]

DISPLAY_FIELDS = [
    {"key": "vrr", "title": "Değişken yenileme hızı (VRR)", "sub": "0 = kapalı, 1 = açık, 2 = yalnızca tam ekranda", "kind": "int", "min": 0, "max": 3},
]

BAR_MODULES = {
    "workspaces": {"title": "Çalışma alanları", "sub": "Sol barda çalışma alanı göstergesi"},
    "sysmon": {"title": "Sistem durumu", "sub": "Sol barda CPU, bellek ve sıcaklık göstergesi"},
    "right_capsule": {"title": "Sağ üst kapsül", "sub": "Ağ, Bluetooth, pil, parlaklık, ses ve güç simgeleri"},
    "notifications": {"title": "Bildirim zili", "sub": "Sağ üst kapsüldeki bildirim simgesi ve sayacı"},
    "clock": {"title": "Saat", "sub": "Dynamic Island saat yüzü"},
    "media": {"title": "Medya", "sub": "Dynamic Island medya yüzü ve ekolayzır"},
    "weather": {"title": "Hava durumu", "sub": "Dynamic Island hava durumu yüzü"},
}

BAR_MODULE_ORDER = (
    "workspaces", "sysmon", "right_capsule",
    "notifications", "clock", "media", "weather",
)
ISLAND_MODULES = ("clock", "media", "weather")

BAR_INTEGRATION_NOTE = (
    "Değişiklikler Kaydet'e basınca uygulanır. Saat, medya ve hava durumunun tümü kapatılırsa "
    "Dynamic Island tamamen gizlenir."
)

BIND_TYPES = ["exec", "close", "float", "fullscreen", "focus", "move", "resize", "drag", "resize_mouse"]
BIND_TYPE_LABELS = {
    "exec": "Komut çalıştır",
    "close": "Pencereyi kapat",
    "float": "Yüzer pencereye geçir",
    "fullscreen": "Tam ekran yap",
    "focus": "Pencereye odaklan",
    "move": "Pencereyi taşı",
    "resize": "Pencereyi boyutlandır",
    "drag": "Pencereyi sürükle",
    "resize_mouse": "Fareyle boyutlandır",
}

RULE_FIELDS = [
    {"key": "name", "title": "Kural adı", "kind": "str", "placeholder": "İsteğe bağlı"},
    {"key": "class", "title": "Uygulama sınıfı", "kind": "str", "placeholder": "örn. kitty"},
    {"key": "title", "title": "Pencere başlığı", "kind": "str", "placeholder": "İsteğe bağlı; başlıkta geçen ifade (örn. Thunar)"},
    {"key": "opacity", "title": "Opaklık (%)", "kind": "str", "placeholder": "örn. 90 (boş = değiştirme)"},
    {"key": "float", "title": "Pencereyi yüzer yap", "kind": "bool"},
    {"key": "opaque", "title": "Pencereyi tamamen opak yap", "kind": "bool"},
]

MEDIA_PRIORITY = [
    "Önce çalan oynatıcı",
    "Son kontrol edilen oynatıcı",
    "Tarayıcı dışı oynatıcılar",
    "Tarayıcılar",
    "Diğer oynatıcılar",
]


# ---------------------------------------------------------------------------
# Global arama dizini
# ---------------------------------------------------------------------------

def _norm_tr(text: str) -> str:
    s = str(text or "").lower().replace("ı", "i").replace("İ", "i")
    s = unicodedata.normalize("NFKD", s)
    s = "".join(c for c in s if not unicodedata.combining(c))
    return s


def _search_entries():
    page_titles = {pid: label for pid, label, _icon in SIDEBAR}
    entries = []

    def add(page_id, title, detail="", keywords=""):
        entries.append({
            "page_id": page_id,
            "page_title": page_titles.get(page_id, page_id),
            "title": title,
            "detail": detail,
            "search": _norm_tr(" ".join([title, detail, keywords, page_titles.get(page_id, "")])),
        })

    add("profiles", "Görünüm profilleri", "Duvar kağıdı, bar düzeni, pencere ve temayı kaydet, yükle, yeniden adlandır veya sil", "profil tema kaydet yükle sil")
    add("profiles", "Duvar kağıdı önizlemesi", "Profilde kayıtlı duvar kağıdı görseli ve masaüstü maketi", "duvar kağıdı resim görsel önizleme")
    for pid, title, _icon in SIDEBAR:
        if pid != "profiles":
            add(pid, title, PAGE_SUBTITLES.get(pid, ""))

    for f in WINDOW_FIELDS:
        add("window", f["title"], f.get("sub", ""), f["key"])
    add("window", "Pencere kuralları", "Belirli uygulamalar için yüzer, opak veya opaklık kuralları", "pencere kuralı kural class float opacity")
    add("window", "Pencere kuralı örnekleri", "Uygulama sınıfı, pencere başlığı ve opaklık örnekleri", "örnek sınıf başlık opaklık yüzer tam opak")
    add("window", "Hyprland'e uygula", "Pencere ayarlarını Hyprland'e yeniden yükle", "yeniden yükle reload uygula")

    for f in POWER_FIELDS:
        add("general", f["title"], f.get("sub", ""), f["key"])
    add("general", "Pil durumu", "Pil seviyesi, şarj durumu ve şarj limiti", "pil batarya şarj limiti seviye")
    add("general", "Harici ekran güç kuralı", "Priz ve bataryada farklı yenileme hızı", "priz batarya yenileme hızı hz monitör")

    for f in THEME_FIELDS:
        add("appearance", f["title"], f.get("sub", ""), f["key"])
    add("appearance", "Duvar kağıdı", "Monitör başına duvar kağıdı seç, kırp ve uygula", "duvar kağıdı wallpaper resim kırp sığdır döşe esnet")
    add("appearance", "Sığdırma modu", "Doldur, sığdır, esnet, ortala veya döşe", "kırp crop fit stretch center tile")
    add("appearance", "Tema vurgu rengi", "Duvar kağıdından türetilen vurgu rengi ve tema ayarları", "tema renk vurgu palette")
    add("appearance", "Diğer ekrana kopyala", "Seçili ekranın duvar kağıdı ve kırpmasını diğer ekrana kopyala", "kopyala monitör ekran")

    for key, meta in BAR_MODULES.items():
        add("bar", meta["title"], meta.get("sub", ""), key)
    add("bar", "Sistem izleme aralığı", "CPU/RAM ölçüm sıklığı", "sysmon aralık cpu ram")
    add("bar", "Şarkı sözleri", "Müzik çalarken şarkı sözlerini göster", "lyrics şarkı sözü medya")
    add("bar", "Uygulama favorileri", "Uygulama başlatıcıdaki sık kullanılan uygulamalar", "favori uygulama başlatıcı")

    add("displays", "Bağlı ekranlar", "Bağlı monitörler, çözünürlük ve ölçekleme bilgisi", "monitör ekran çözünürlük ölçek scale")
    add("displays", "Dahili ekran", "Dizüstü ekranı çözünürlüğü, yenileme hızı ve ölçekleme", "edp dahili dizüstü")
    add("displays", "Harici ekran", "HDMI ekran çözünürlüğü, priz ve batarya modları", "hdmi harici monitör mod hz güç kuralı")
    add("displays", "Ekran yerleşimi", "Monitörlerin yan yana konumu", "yerleşim konum pozisyon düzen")
    add("displays", "Çalışma alanları", "Çalışma alanı aralıkları ve varsayılan alanlar", "workspace çalışma alanı")
    add("displays", "VRR", "Değişken yenileme hızı", "vrr değişken yenileme")

    add("shortcuts", "Kısayol ekle", "Yeni klavye kısayolu tanımla veya mevcut kısayolu değiştir", "kısayol tuş bind ekle override devre dışı")
    add("shortcuts", "Kısayol ara", "Kayıtlı kısayollar içinde ara", "kısayol ara")
    for label in BIND_TYPE_LABELS.values():
        add("shortcuts", label, "Kısayol eylemi", "kısayol eylem")

    add("audio", "Ses düzeyi", "Hoparlör veya kulaklık ses seviyesi", "ses volume hoparlör")
    add("audio", "Çıkış ve giriş aygıtları", "Varsayılan hoparlör, mikrofon ve sessize alma", "çıkış giriş mikrofon sink source mute")
    add("audio", "Bluetooth ses profili", "Müzik veya görüşme için Bluetooth ses kalitesi", "bluetooth a2dp hfp kulaklık")
    add("audio", "Medya kontrolleri", "Önceki, oynat/duraklat, sonraki", "medya müzik oynat duraklat")
    return entries


SEARCH_ENTRIES = _search_entries()


def search_settings(query: str, limit: int = 30):
    tokens = [t for t in _norm_tr(query).split() if t]
    if not tokens:
        return []
    scored = []
    seen = set()
    for e in SEARCH_ENTRIES:
        if all(tok in e["search"] for tok in tokens):
            key = (e["page_id"], e["title"], e["detail"])
            if key in seen:
                continue
            seen.add(key)
            # Başlıkta ve sayfa adında eşleşme üste çıksın.
            score = 0
            title_n = _norm_tr(e["title"])
            page_n = _norm_tr(e["page_title"])
            for tok in tokens:
                if title_n.startswith(tok):
                    score += 4
                elif tok in title_n:
                    score += 2
                if tok in page_n:
                    score += 1
            scored.append((score, e))
    scored.sort(key=lambda item: (-item[0], item[1]["page_title"], item[1]["title"]))
    return [e for _s, e in scored[:limit]]
