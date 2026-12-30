# hypr-settings Rice — Kurulum ve Paylaşım

Hyprland (Lua config) + **qs-core** (Rust daemon) + **Quickshell** (Qt6/QML kabuk) +
**hypr-settings** (Python/PyGObject GTK4 + libadwaita ayar uygulaması) tabanlı,
monokrom Apple Bento görünümlü, paylaşılabilir bir masaüstü kurulumu.

> `optional/personal/` altındaki kişisel bileşenler (kampüs Wi-Fi watchdog vb.),
> `monitors_local.lua` ve `greetd/` bu rice'ın varsayılan parçası **değildir**.

## 1. Çekirdek bağımlılıklar

Arch/CachyOS paket adları:

- **Compositor:** `hyprland` (0.57+ Lua config desteği), `xdg-desktop-portal-hyprland`,
  `polkit-gnome`, `xdg-desktop-portal-gtk`
- **qs-core:** `rust`/`cargo` (yalnızca derleme için), `pipewire`, `wireplumber`,
  `playerctl`, `ddcutil`, `cliphist`, `wl-clipboard`, `udiskie`, `curl`
- **Quickshell:** `quickshell` yerine bu rice'ın alıştığı fork kullanılabilir
  (`noctalia-qs` 0.0.13+ / Qt 6.12; `quickshell` ikilisi ve Qt6 QML modülleri)
- **hypr-settings:** `python` (3.12+), `python-gobject` (PyGObject), `gtk4`,
  `libadwaita` (1.4+), `python-pillow` (monitör başına duvar kağıdı kırpma/ölçekleme); ek pip paketi gerekmez
- **Ortam yardımcıları:** `uwsm`, `sddm`/`greetd` (opsiyonel), `xwayland`,
  `font-inter` (veya Inter fontu), `papirus-icon-theme`, `bibata-cursor-theme`,
  `materia-gtk-theme`, `qt6ct`

**Opsiyonel / kullanım bazlı:** `docker`, `udiskie` ikonları için bir
sistem tepsisi (bu rice'ta gerekmez), `gammastep`, `satty`, `mpv`, `kitty`,
`alacritty`, `thunar`, `zen-browser` (nasıl isterseniz kendi tarayıcınızı
`binds.lua` tablosundan değiştirebilirsiniz), `btop`, `fish`, `sass` yok.

## 2. Kurulum

```bash
git clone <kendi-forkunuz> ~/dotfiles
cd ~/dotfiles
./install.sh                 # önce DRY-RUN: neyin bağlanacağını/yedekleneceğini listeler
./install.sh --apply         # symlink + mevcutlar için ~/.config/<ad>.bak.<tarih>
# qs-core ikilisini de derleyip ~/.local/bin'e kurmak için:
./install.sh --apply --build-qs-core
# opsiyonel greetd (kişisel, root gerekir; varsayılan kapalı):
# ./install.sh --with-greetd  → elle: sudo cp -a greetd/. /etc/greetd/
```

Kurulumun yapmadıkları:
- `optional/personal/**` (ör. kampüs Wi-Fi watchdog) **hiç kurulmaz**.
- `monitors_local.lua` kişiye özeldir; qs-core ilk açılışta `~/.config/qs-core/local.json`
  yoksa makine-nötr varsayılanı yazar (isterseniz `hypr-settings → Ekranlar` ile düzenleyin).
- Mevcut `*.bak.*` / silinmiş arşivler silinmez.

`home/.config` yalnızca temel dosyaları bağlar:
`fish kitty alacritty btop gtk-3.0 gtk-4.0 qt6ct xsettingsd autostart mimeapps.list`.

### qs-core ilk açılış

`qs-core` çalışırken `~/.config/qs-core/` altında:
`settings.json` (paylaşılabilir tercihler), `local.json` (makineye özel),
`profiles/*.json`, `state.json` oluşturur ve `~/.config/hypr/modules/`
altına `user_overrides.lua` + `monitors_local.lua` üretir (ikisi de gitignore'ludur).

```bash
systemctl --user daemon-reload
systemctl --user enable --now qs-core quickshell
hyprctl reload
```

> İlk açılıştan önce `hyprctl reload` yaptıysanız `user_overrides.lua` henüz
> olmadığı için Lua modülleri güvenli varsayılanlarla açılır (pcall).

## 3. Görünüm profilleri

`hypr-settings → Görünüm Profilleri` yalnızca **görünüşü** kaydeder: monitör başına
duvar kağıdı, mod ve kaydırma; pencere boşlukları/kenarlık/köşe/opaklık/blur/gölge;
bar modülleri; tema/GTK/ikon/cursor/font (yazı tipi, ikon paketi, imleç paketi
ve boyutu, GTK teması, kenarlık rengi). Kısayollar, güç ayarları, ekran düzeni,
ses, pencere kuralları ve favoriler profillere girmez. Profil dosyaları `~/.config/hypr-settings/profiles/<ad>.json`
altında yerel olarak tutulur; arayüzde ham JSON gösterilmez.

## 4. hypr-settings (GUI)

```bash
hypr-settings            # veya ~/.local/bin/hypr-settings
```

- **Gezinme:** Sol kenar çubuğunda gruplanmış 8 bölüm ve `Ctrl+F` ile açılan
  **ayar arama** alanı vardır. Pencere çerçevesizdir; taşımak için kenar çubuğu
  üstü veya üst şerit sürüklenir, kapatmak için `Ctrl+Q` / `Ctrl+W` kullanılır.
  Kenar çubuğundaki düğmeyle menü ikon rayına daraltılabilir; pencere 900 px
  altına indiğinde menü üstteki düğmeyle açılır ve pencere ~360 px'e kadar
  küçültülebilir. Arama, sayfa adlarının yanı sıra tek tek ayarları
  da (ör. “duvar kağıdı”, “pil”, “kısayol”) bulur; `Enter` ilk sonucu açar.
- **Bölümler:** Görünüm Profilleri · Tema & Duvar Kağıdı · Bar & Dynamic Island ·
  Güç & Pil · Ekranlar · Pencereler · Kısayollar · Ses & Medya.
- **Taslak → Kaydet / Sıfırla:** Sayfalardaki değişiklikler önce taslakta tutulur;
  üst çubuktaki **Kaydet** düğmesine (veya `Ctrl+S`) basılmadan hiçbir ayar
  uygulanmaz. Kaydedilmemiş değişiklik varken “Kaydedilmemiş değişiklikler”
  göstergesi görünür ve **Sıfırla** son kaydedilen duruma döner. Kaydet,
  Hyprland ile ilgili sayfalarda (Pencere, Kısayollar, Ekranlar, Tema) yapılandırmayı
  otomatik yeniden yükler ve `hyprctl configerrors` sonucunu bildirir. Sıfırlama,
  sayfa değiştirme veya uygulamayı kapatma taslak kirliyken onay ister; aynı
  sayfaya dönmek taslağı silmez. Profil sayfası kendi Kaydet/Yükle düğmelerini
  kullanır.
- **Geri bildirim:** Başarılı işlemler kısa süreli bildirim/toast ve durum
  şeridiyle, hatalar nedeni ve çözüm önerisiyle kalıcı şeritte gösterilir;
  silme işlemleri (profil, pencere kuralı) onay ister. Durum şeridi içerik akışını
  itmeyen overlay katmanındadır; sayfalar düzenleme sırasında gereksiz yeniden
  kurulmaz. Sayısal +/- kontrolleri fare tekerleğiyle değer değiştirmez.
  Uygulamada ve GTK ayar dosyalarında olay/girdi sesleri ve GTK4 hata zili
  kapalıdır (`gtk-enable-event-sounds=0`, `gtk-enable-input-feedback-sounds=0`,
  `gtk-error-bell=0`; çalışma zamanında `Gtk.Settings` üzerinden startup/activate
  aşamalarında kapatma ve tema kaydederken bu anahtarları kalıcı yazma);
  `gtk-sound-theme-name=ocean` satırı temizlenir; Enter/ok tuşu/geri/silme/uyarı
  sesleri çalmaz.
- **Görünüm Profilleri:** Üstte büyük 16:9 örnek görselli (yalnız duvar kağıdı +
  bar/Dynamic Island dizilimi; sahte uygulama penceresi yok), adı tek satırda
  kısaltılmış ve kısa ekran/modül özeti ortalanmış profil kartları ve
  kaydetme alanı; altında seçili profilin monitör düzeni tuvali, ortalanmış dar
  sütunda kategorize modül/ayar kartları ve açılır “Pencere ve tema ayarları”
  bölümü bulunur. Monitörler KDE Ekran Düzeni tarzında çerçevesiz, canlı
  `hyprctl monitors` konumları ve mantıksal (fiziksel/ölçek + dikey/yatay dönüş)
  boyutlarıyla orantılı tek tuvalde çizilir; sürüklemede görünüm dönüşümü sabit
  kalır (yalnız seçilen monitör imleci 1:1 izler, diğerleri kıpırdamaz), monitör
  başka monitörün içine giremez ve hareket eksenindeki en yakın kenara iter.
  Bırakınca sistem yerleşimi `local.json`'a kaydedilip Hyprland'e uygulanır.
  Monitör önizlemesinin yüksekliği ilk yerleşimde `HEIGHT_FOR_WIDTH` ölçümüyle
  belirlenir; sayfa kaydırılınca veya sonradan önizleme küçükten büyüğe geçmez.
  Modüller “Bar” ve “Dynamic Island”, pencere ayarları “Pencere”, “Bulanıklık”,
  “Gölge” ve “Tema” kartlarında tek sütun satırlar halinde listelenir. GTK
  teması, ikon paketi, imleç paketi ve yazı tipi listeleri ayrı taranır. Yapılan
  değişiklikler önce taslakta tutulur; “Profili Güncelle” seçili profilin
  dosyasını günceller ve masaüstüne uygular, “Sıfırla” kaydedilmemiş
  değişiklikleri geri alır, “Profili Yükle” kayıtlı profili uygular. Başka bir
  sayfada ya da bar/Quickshell üzerinden duvar kağıdı değiştirildiğinde masaüstü
  seçili profille diğer görünüm alanlarında aynı kalıp yalnız duvar kağıdı
  farklıysa Profiller sayfasında başlık satırında “Duvar kağıdı değişti” rozeti
  belirir ve tek aksiyon düğmesi “Duvar Kağıdını Güncelle” olur; aynı işi yapan
  ikinci bir düğme yoktur ve rozet satır yüksekliğini değiştirmediği için
  içerik kaymaz. Sayfa açıkken `local.json`, `settings.json`,
  `wallpaper_crops.json` yanında `/tmp/qs_theme.json` ve
  `/tmp/qs_current_wallpaper.png` değişimleri de algılanır; bar/Quickshell
  seçicisiyle değişim eşzamanlı yansır, tam sayfa yeniden kurulmaz. Profil adı satır içinde düzenlenebilir
  (Kaydet / Vazgeç düğmeleriyle); aynı adla kaydetmede önce üzerine yazma onayı
  istenir. Kaydet / Yükle / Sil işlemleri yalnızca görünümü kapsar. Profil kaydedilirken her iki monitörün o anki etkin duvar kağıdı
  yakalanır. Profil yüklemek, dosya yolu aynı görünse bile tüm bağlı çıkışlara
  duvar kağıdını kırpma/offset/zoom ayarlarıyla her zaman yeniden uygular
  (Quickshell barıyla aynı `fade` 1.5 sn geçişi); `/tmp/qs_current_wallpaper.png`
  + greetd duvar kağıdı senkronunu günceller. Monitör önizleme etiketlerinde
  ölçek sonrası mantıksal çözünürlük yerine gerçek çözünürlük gösterilir.
- **Tema & Duvar Kağıdı:** “Duvar Kağıdı” ve “Tema” sekmeleri. Monitör başına
  duvar kağıdı; sabit boyutlu, aranabilir görsel ızgara, alt klasör katlayıcıları,
  tam dosya yolu alanı, sürüklenebilir monitör çerçevesiyle görsel kırpma ve
  modlar (Doldur/kırp, Sığdır, Esnet, Ortala, Döşe). Tema sekmesinde GTK teması,
  ikon teması, imleç teması ve yazı tipi yazı yazmak yerine kurulu paketlerden
  açılır listeyle seçilir; paket klasörleri izlenir, yeni kurulan paketler
  otomatik listeye eklenir (ayrıca “Yenile” düğmesi vardır). Değişiklikler
  Kaydet’e kadar taslakta kalır; kaydederken iki monitörün duvar kağıdı ve tema
  ayarları birlikte uygulanır, GTK/ikon/imleç dosyaları atomic yazılır ve
  `gsettings` / `hyprctl setcursor` çağrılır. Kırpma editöründe çerçeve köşeli
  (yuvarlatma yok), köşe ve kenar ortalarında kare tutamaçlar vardır; hem
  köşelerden hem kenarlardan sürüklenerek kırpma alanı küçültülüp büyütülebilir
  (yakınlaştırma `wallpaper_crops.json` yan dosyasında kalıcı tutulur,
  `local.json` şeması değişmez).
- **Bar & Dynamic Island:** Çalışma alanları, sistem durumu, sağ üst kapsül,
  bildirim zili, saat, medya ve hava durumu açılıp kapatılır. Medya modülü
  kapatıldığında “Şarkı sözlerini göster” anahtarı devre dışı kalır. Saat, medya ve hava
  durumunun tümü kapatılırsa Dynamic Island tamamen gizlenir; sağ üst kapsül
  kapatıldığında sağ bölüm tamamen kaybolur. Modüller ve Dynamic Island yumuşak
  fade/scale animasyonlarıyla görünüp kaybolur. **Medya kapalıyken** ilgili servisler,
  sistem medya tuşları, Ses sayfası medya kontrolleri ve backend komutları devre
  dışı kalır. Favori uygulamalar ikonlu/adlı uygulama seçici ile eklenir; her
  satırın solundaki 3 yatay çizgili tutamaçtan tutup sürükleyince satır canlı
  olarak diğerlerinin arasında yer açarak taşınır (canlı sıralama), Kaydet ile
  kalıcı olur. Super+R launcher’ında favoriler bu kullanıcı sırasıyla önce
  gelir; kalan uygulamalar alfabetik sıralanır.
- **Güç & Pil:** Priz/batarya güç profilleri, otomatik tasarruf, uyku süresi ve
  salt-okunur pil/şarj limiti bilgisi. Harici ekranın priz/batarya yenileme hızı
  kuralları Ekranlar sayfasındadır.
- **Ekranlar:** Bağlı ekran özeti, dahili/harici mod, ölçekleme, **Yön
  (Yatay/Dikey)** seçimi, güç kuralı, çalışma alanı aralıkları ve KDE tarzı
  sürüklenebilir yerleşim tuvali. Yön seçimi `local.json`'da `orientation`
  olarak saklanır; `monitors_local.lua` üzerinden Hyprland'in `transform` alanına
  (0/1) iletilir ve güç kuralı keyword'ünde de korunur. Monitörler daha küçük
  çizilir, çevrede yerleştirme alanı bırakılır; sağ/sol/üst/alt hizalanacak
  şekilde sürüklenir, kenarlar/merkezler yaklaşınca otomatik yapışır. Sürükleme
  sırasında ölçek sabit kalır, tuval gerekirse kaydırılır; konum balonu ve
  sayısal koordinat alanları canlı güncellenir. Kaydet’te doğrulanıp uygulanır
  ve Hyprland yeniden yüklenir.
- **Pencereler:** Görünüm ayarları (boşluk, kenarlık, köşe, opaklık, blur, gölge)
  ve pencere kuralları (uygulama sınıfı / başlık, yüzde olarak opaklık, yüzer —
  yeni açılan pencereler için — ve tam opak) taslakta düzenlenir. Üstteki canlı
  “Temsili” pencere önizlemesi aktif + arka plan penceresiyle duvar kağıdı
  üzerinde opaklık, bulanıklık camı, gölge, yuvarlaklık/yumuşaklık, kenarlık ve
  boşlukları kaydetmeden önce gösterir. Kaydet sonrası 15 saniyelik geri sayımlı
  “Geri Al” seçeneği çıkar; tıklanınca önceki pencere ayarları ve kuralları geri
  yüklenip Hyprland'e uygulanır. Örnek sınıf değerleri ve açıklama kutusu
  içerir. Başlık alanına düz metin yazılırsa
  Hyprland'in tam eşleşmesi yerine başlıkta geçen ifade olarak aranır; birden
  fazla alan doldurulursa hepsinin eşleşmesi gerekir. Tam opak seçilince opaklık alanı devre dışı
  kalır; Kaydet kuralı `0.XX override` biçiminde yazar, Hyprland’i yeniden yükler
  ve yapılandırma hatalarını denetler.
- **Kısayollar:** Türkçe eylem adları, tuş yakalama, çakışma uyarısı, canlı
  kısayol listesinde arama ve taslakta ekleme/güncelleme/kaldırma; Kaydet ile
  uygulanır ve Hyprland yeniden yüklenir.
- **Ses & Medya:** Kaydırıcıyla ses düzeyi, sessize alma, insan-okunur aygıt
  adlarıyla varsayılan hoparlör/mikrofon, Bluetooth ses profili (müzik/görüşme)
  ve medya kontrolleri; değişiklikler Kaydet’te uygulanır.
- **Marka/ikon:** hypr-settings’in iki yarım çark ve mor switchten oluşan özgün
  logosu sidebar’da ve uygulama ikonunda kullanılır; hicolor ikon seti
  `install.sh` ile kurulur (`io.github.hyprsettings`).
- **Zero-daemon:** pencere açıkken çalışır; kapanınca 0 süreç/0 timer bırakır.
- **Hareket dili:** Sayfa geçişleri ve kenar çubuğu gezinme/arama geçişi 180–200 ms
  yumuşak crossfade, durum şeridi 180 ms fade, detay/geri alma/duvar kağıdı
  güncelleme açılırları 220 ms slide, kart/sekme/çip/karo/girdi durumları 140–180 ms
  `easeOutCubic` CSS geçişleriyle sistem hareketine uyumludur; monitör/kırpma/favori
  sürükleme etkileşimlerine gecikme eklenmez.
- **Tema uyumu:** `THEME_JSON_PATH` (varsayılan `/tmp/qs_theme.json`) yalnızca
  `active` vurgu rengini sağlar; yüzeyler sabit monokrom Bento’dur. Vurgu üstü
  metin ve kart üstü vurgu WCAG ≥4.5:1 olacak şekilde hesaplanır; dosya
  değişimleri `Gio.FileMonitor` ile izlenir (polling yok). Statik kural CSS'i
  (pencere arka planı dahil) yalnız bir kez yüklenir; renk değişiminde yalnız
  üç `@define-color` satırı taşıyan ayrı accent provider güncellenir; tam stil
  ağacı yeniden yüklenmez.

### Test / ortam değişkenleri

`XDG_CONFIG_HOME`, `QS_CORE_BIN`, `QS_CORE_SOCK`, `HYPRCTL_BIN`, `WPCTL_BIN`,
`PACTL_BIN`, `AWWW_BIN`, `MEDIA_CTL_BIN`, `GSETTINGS_BIN`, `THEME_JSON_PATH`,
`BATTERY_SYSFS_DIR`. Tüm testler `/tmp/hypr-settings-test/` altında sahte CLI ve
`xvfb-run` ile yapılabilir; gerçek cihaz/oturum gerekmez.

## 5. Sorun giderme

- **polkit-gnome ajanı çalışmıyor / GUI yetki penceresi çıkmıyor:** `autostart.lua`
  içindeki `pgrep -f "^/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1"`
  deseni kendi komut satırıyla eşleşmeyecek şekilde sabitlenmiştir. Tek seferlik:
  `/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 &`
- **qs-core açılmıyor:** `systemctl --user status qs-core`; `~/.config/qs-core/settings.json`
  bozuksa `.prev` yedeğinden geri dönün (`cp settings.json.prev settings.json`).
- **`Theme.qml` kayboldu:** `quickshell.service` ExecStartPre mantığı
  `bar/Theme.qml.next(.example)` / `lockscreen/Theme.qml.example` dosyalarından
  geri kopyalar; dosyaları elle düzenlemeyin (AUTOGENERATED).
- **`user_overrides.lua` bozuk:** `hyprland.lua` sonundaki yükleme `pcall` ile
  korunur; Lua modülleri de `pcall` ile okur, varsayılanlarla açılır. Yeniden
  üretmek için `qs-core ctl settings_patch '{}'` yeterlidir.
- **`monitors_local.lua`:** artık `~/.config/qs-core/local.json`'dan üretilir;
  elle düzenlemek yerine `hypr-settings → Ekranlar` veya `qs-core ctl local_patch`
  kullanın.
- **Wi-Fi kopmaları:** kampüs servisi kişiseldir (`optional/personal/`); rice
  varsayılanı sizi kapsamaz. Kendi ağınızın watchdog'unu ayrıca kurun.

## 6. Kaldırma / geri alma

Zaman damgalı yedekler `~/.config/<ad>.bak.<ts>` altında durur. Geri almak için
ilgili symlink'i kaldırıp yedeği eski yerine taşıyın:

```bash
rm ~/.config/hypr && mv ~/.config/hypr.bak.<ts> ~/.config/hypr
rm ~/.local/bin/hypr-settings ~/.local/share/applications/hypr-settings.desktop
systemctl --user disable --now quickshell qs-core
```

`~/.config/qs-core/` ve `~/.config/hypr/modules/{user_overrides,monitors_local}.lua`
üretilmiş dosyalardır; silinebilir (bir sonraki açılışta yeniden üretilir).

## 7. Sızıntı kontrolü

```bash
tools/check_leaks.sh
```

Paylaşılabilir yollarda `/home/<kullanıcı>`, kullanıcı adı, e-posta, kampüs adı,
hostname, token/API anahtarı, private key veya özel IP deseni arar. `optional/personal/`,
`greetd/` ve `.git` kapsam dışıdır; hiçbir dosyayı silmez.
