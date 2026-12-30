# hypr-settings — Planlama Defteri ve Zorunlu Çalışma Protokolü

> Bu dosya her AI oturumunda **önce okunur**. Yeni bir işe başlamadan önce plan buraya yazılır;
> uygulamadan önce plan–gereksinim karşılaştırması ve son kontrol bu dosyada tamamlanır.
> `AGENTS.md` bu dosyayı okumayı zorunlu kılar.

## Zorunlu çalışma sırası (her görevde)

1. **Planı yaz:** Kullanıcının gereksinimlerini ve ilgili mevcut davranışları bu dosyaya madde madde yaz; uygulanacak adımları taslak plan olarak ekle.
2. **Planı analiz et:** Taslak planı gereksinimlerle karşılaştır; eksik, belirsiz veya yanlış varsayımları açıkça işaretle.
3. **İyileştirme önerileri ekle:** Gereksinimlere uygun, kapsamı şişirmeyen iyileştirmeleri plana ekle.
4. **Son planı gereksinimlerle yeniden karşılaştır:** Gereksinimlerle uyuşmayan veya gereksiz fikirleri plandan çıkar; son planı netleştir.
5. **Son analiz:** Uygulamaya başlamadan önce son planın tüm gereksinimleri karşıladığını doğrula.
6. **Uygula:** Planı sırayla uygula; kapsam dışı dosyalara dokunma, korumalı dosyaları bozma.
7. **Uygulama sonrası doğrulama:** Uygulanan değişiklikleri plan ve gereksinimlerle karşılaştır; test sonuçlarını ve kalan riskleri bu dosyaya yaz. Gereksinim karşılanmadıysa planı düzeltip tekrar uygula.

## Görev: Profil düzenleyici, tema listeleri, monitör tuvali ve yön (2026-12-30)

### Gereksinimler
- **G1 — Girinti/çıkıntı ve kategoriler:** Profil düzenleme alanındaki ayarlar alt alta, düzgün hizalanmış satırlar halinde ve ilgili kategori kartlarının içinde listelenmeli. Bar modülleri "Bar", ada modülleri "Dynamic Island"; pencere ayarları "Pencere", bulanıklık "Bulanıklık", gölge "Gölge", renk/yazı tipi/paketler "Tema" kategorisinde olmalı. Sıkıştırılmış çok sütunlu FlowBox kaldırılmalı.
- **G2 — Ayrı paket listeleri:** GTK teması, ikon teması ve imleç teması açılır listeleri aynı paketleri göstermemeli. GTK teması yalnız gerçek GTK temalarını; ikon teması yalnız ikon paketlerini; imleç teması yalnız imleç paketlerini listelemeli.
- **G3 — Sürüklenebilir monitörler:** Monitörler hem Profiller önizleme tuvalinde hem Ekranlar sayfasında sürüklenebilmeli. Sürükleme güvenilir olmalı; monitör imleçle birlikte hareket etmeli, kenar/merkez yaklaşınca yapışmalı. Profiller tuvalindeki sürükleme sistem monitör yerleşimini (aynı `local.json` alanları) güncellemeli.
- **G4 — Daha küçük monitörler ve yerleştirme alanı:** Monitörler tuvalde biraz daha küçük çizilmeli; üst/alt/sol/sağ boş alan bırakılmalı. Bir monitörü diğerinin üstüne koymak isteyen kullanıcı tuval sınırına takılmamalı. Sürükleme sırasında ölçek sabit kalmalı, tuval gerekirse kaydırılmalı; bırakınca yeni yerleşime göre otomatik sığdırılmalı.
- **G5 — Dikey/yatay yön:** Her monitör için Yatay/Dikey yön seçimi eklenmeli. Seçim `local.json` monitör verisine yazılmalı, `monitors_local.lua` üzerinden Hyprland'e `transform` olarak iletilmeli; tuval mantıksal boyutları (döndürülmüş en-boy) yansıtmalı ve etiketlerde yön/çözünürlük görünmeli. Profil önizleme mockup'ı dikey monitörde bozulmamalı.
- **G6 — Süreklilik:** Profil düzenleme yeni profil/tema oluşturmamalı, seçili profil dosyasını yerinde güncellemeli. Duvar kağıdı fade 1.5 sn, seslerin kapalı olması, 360 px'e kadar dar pencere kullanılabilirliği, taslak/Kaydet akışı korunmalı.
- **G7 — Süreç:** Bu README'deki planlama/analiz/doğrulama sırası uygulanmalı ve diğer ajanların okuması için `AGENTS.md`'ye bağlantı eklenmeli.

### Taslak plan (v1)
1. `backend.py`: `gtk_themes`, `icon_themes` filtrelerini sıkılaştır; `cursor_themes` ekle.
2. `profiles.py`: `FlowBox` alanlarını kaldır; modül çiplerini Bar/Dynamic Island switch satırlarına çevir; Pencere/Bulanıklık/Gölge/Tema kartlarını tek sütun satırlarla kur; ayrı paket listelerini kullan; CSS ekle.
3. `monitor_layout.py`: sahne boşlukları ve otomatik yükseklik; sabit ölçekli sürükleme + otomatik kaydırma; küçük monitör etiket eşikleri; yön etiketi; Profiller için etkileşim desteği.
4. `profiles.py`: canlı monitörleri her zaman tuvale ekle; Profiller sürüklemesini `local_patch` + `reload_hyprland` ile sisteme kaydet, gerekirse hatayı göster; yönü canlı `hyprctl` transform'undan al.
5. `displays.py`: Dahili/Harici ekran gruplarına Yatay/Dikey yön seçimi; kaydetme/doğrulama; tuvali döndürülmüş mantıksal boyutlarla besle.
6. `qs-core/src/settings.rs` + `hyprland/.../monitors.lua`: `orientation` varsayılanı/doğrulaması, `transform` uygulaması, güç kuralı keyword'ünde transform korunması.
7. `profile_preview.py`: dikey en-boy oranını bozan üst sınırı düzelt.
8. Xvfb izole testleri: paket listeleri, alt alta kategori görünümü, sürükleme/yapıştırma/kaydetme, dikey monitör, 1220/800/360 px; `py_compile`, `cargo test` ilgili testler, `check_popup_lock.py`; dokümantasyon güncelle.

### Plan analizi (gereksinim karşılaştırması)
- G1 için taslakta modül switch'leri ve alt kategori kartları yeterince net değildi; her satırın başlık + kısa açıklama + sağda kontrol olacak şekilde tek tip `hs-setting-row` olması ve kategori başlıklarının kart içinde olması gerekiyor.
- G2 için yalnızca `gtk_themes`/`icon_themes` filtrelemek yetmez: imleç listesi ayrı bir tarama olmalı ve `index.theme` içeren ama yalnız `cursors/` taşıyan paketler ikon listesinden çıkarılmalı; `hicolor/default` gibi teknik paketler listelenmemeli (mevcut değer yine korunmalı).
- G3 için iki ayrı sorun var: Profiller tuvali `interactive=False` olduğu için sürüklenemiyor; ayrıca sürükleme başlangıç ölçeği sabitlenmeli ve tuval otomatik sığdırırken imleç koordinatı kaymamalı. Profiller sürüklemesi profil dosyasına değil, sistem yerleşimine yazılmalı (profil yerleşim saklamıyor).
- G4 için yalnızca `PAD` büyütmek yetmez; dikey/yatay sahne marjı (`stage margin`) eklenmeli ve sürükleme sırasında monitör görünümden çıkmasın diye görünüm kaydırılmalı (pan). Ayrıca otomatik yükseklik bu sahne oranını kullanmalı.
- G5 için yalnızca UI ve tuval yetmez: `local_patch` verisinin `monitors_local.lua`'ya taşınması, `monitors.lua`'nın `hl.monitor` çağrısına `transform` eklemesi, dikeyde mantıksal boyutların `yükseklik×genişlik / scale` olarak değişmesi ve `DesktopMockup`'ın dikey oranı koruması gerekir.
- G6 için korumalı dosyalara (medya/takvim/popup) dokunulmayacak; testlerde canlı ekran/ayar değiştirilmeyecek.
- Kapsam dışı fikirler: 180°/270° ek döndürme seçenekleri, Görünüm sayfasında yeni tema oluşturma, monitör başına ayrı global profil yerleşimi, Appearance sayfasının tamamen yeniden yazılması — bunlar gereksinim dışı olduğu için plandan çıkarıldı.

### Son plan (uygulanacak)
1. `backend.py`: tür bazlı paket tarama (`gtk_themes`, `icon_themes`, yeni `cursor_themes`).
2. `monitor_layout.py`: sahne marjları, sabit ölçek + otomatik kaydırma, daha küçük monitör çizimi, yön etiketi, güvenilir sürükleme; `profile_preview.py` dikey oran düzeltmesi.
3. `profiles.py`: tek sütun kategorize kartlar (Bar, Dynamic Island, Pencere, Bulanıklık, Gölge, Tema), doğru paket listeleri, canlı monitörlerin tümünü gösteren etkileşimli tuval ve sürükleme sonunda sistem yerleşimini kaydetme.
4. `displays.py`: yön seçimi, doğrulama, kaydetme, tuvalin döndürülmüş mantıksal boyutlarla beslenmesi.
5. `qs-core/src/settings.rs` + `hyprland/.config/hypr/modules/monitors.lua`: `orientation` varsayılanı/doğrulaması, `transform` uygulaması, güç kuralı keyword'ünde transform korunması.
6. Testler ve dokümantasyon; README doğrulama bölümü.

### Son analiz (uygulama öncesi)
- G1–G7'nin tamamı son planda karşılanıyor; fazladan kapsam yok. Uygulamaya geçilebilir.

### Uygulama sonrası doğrulama (2026-12-30)
- **Plan–gereksinim karşılaştırması:** G1–G7 uygulandı; kapsam dışı fikirler eklenmedi.
- **Paket listeleri (gerçek sistem taraması):** GTK `[Default, Emacs, Materia, Materia-compact, Materia-dark, Materia-dark-compact, Materia-light, Materia-light-compact]`; ikon `[Adwaita, AdwaitaLegacy, breeze, breeze-dark, Papirus, Papirus-Dark, Papirus-Light]`; imleç `[Adwaita, Bibata-Modern-Ice]` — listeler ayrık ve doğru.
- **Xvfb görsel/etkileşim testi (1220×1000, 360×800):** Profil düzenleyici kartları tek sütun, hizalı; 360 px'te taşma yok. Modül switch'i `Gece.json` içinde `media: true` olarak güncellendi. Profiller tuvalinde eDP-1 HDMI'nin üstüne sürüklendi ve `192x-960` olarak yapışıp `local_patch` + reload çağrısını üretti. Ekranlar tuvalinde eDP-1 sağa sürüklenip `1920x0` olarak yapıştı; ekran görüntüsünde Dikey/Yatay rozetleri ve döndürülmüş mantıksal çözünürlük (`960×1536`) göründü. Ekranlar sayfasında Yön=Dikey seçilip Kaydet ile `state.json` içinde `internal.orientation = "vertical"` yazıldı.
- **Komut testleri:** `python3 -m py_compile hypr_settings/*.py hypr_settings/pages/*.py` başarılı; `luac -p hyprland/.config/hypr/modules/monitors.lua` başarılı; `python3 docs/check_popup_lock.py` 76/76; `cargo test --release monitor_keyword_builder`, `local_orientation_validation`, `local_patch_generates_monitors_lua` başarılı. Tam `cargo test --release` içinde ilgisiz `power_prefs_sysmon_intervals_and_legacy_migration` testi ortam/mevcut durum nedeniyle `ac_profile` beklentisinde (`power-saver` vs `balanced`) düşüyor; bu görev kapsamındaki testler geçti.
- **Temizlik:** Test için kullanılan Xvfb/dbus süreçleri, geçici `HOME`/`XDG_CONFIG_HOME` fixture'ı ve `__pycache__` temizlendi; canlı ekran ayarlarına dokunulmadı.

## Görev 2: Sürükleme, çakışma, profil güncelleme, seçenekler, favori sırası (2026-12-30)

### Gereksinimler
- **N1 — Monitör sürükleme:** Sürüklenen monitör imleci 1:1 takip etmeli; diğer monitörler sabit kalmalı, zıt yönde hareket etmemeli. Monitörler teker teker taşınabilmeli.
- **N2 — Çakışma yasağı:** Bir monitör diğerinin içine girememeli; sürüklemede çakışma engellenmeli, kenara yapışmalı; kaydetmede de çakışan yerleşim reddedilmeli.
- **N3 — Okunurluk/boşluk:** Profil ayar kartlarındaki satırlar aşırı geniş boşlukla dağılmamalı; içerik ortalanmalı, etiket–kontrol arası mesafe azalmalı. Monitör tuvali Ekranlar sayfasındaki beğenilen genişlik/boyutla (yaklaşık 420 px yükseklik) uyumlu olmalı; Profiller'de duvar kağıdı görünmeye devam etmeli.
- **N4 — Profil düzenleme akışı:** Profil ayarları düzenlenirken taslak tutulmalı; “Profili Yükle” yanında **Profili Güncelle** ve **Sıfırla** düğmeleri olmalı. Güncelle seçili profili kaydedip masaüstüne uygulamalı; Sıfırla kaydedilmemiş değişiklikleri geri almalı. Değişikliklerin canlı uygulanmadığı belirsizliği kalkmalı.
- **N5 — Profil kartları:** Kartların ana görseli büyük duvar kağıdı + pencere/bar örnek görseli olmalı; isim ve kısa özet (ekran/modül sayısı) görselin altında ortalanmalı. Küçük ikon + kesik uzun ad tasarımı terk edilmeli.
- **N6 — Tema seçenekleri:** Tema & Duvar Kağıdı → Tema sekmesinde GTK/ikon/imleç/yazı tipi alanları yazı yazmak yerine kurulu paketlerden seçilmeli; Profiller'de de aynı seçenekler olmalı. Yeni paket eklendiğinde liste otomatik yenilenmeli; ayrıca elle Yenile düğmesi de bulunmalı.
- **N7 — Favori sırası:** Favoriler isme göre değil kullanıcının sırasına göre gösterilmeli. Her satırın solunda 3 çizgi tutamaç olmalı; tutup yukarı/aşağı sürükleyerek sıra değiştirilebilmeli; sıra Kaydet ile kalıcı olmalı.
- **N8 — Tekerlek koruması:** Sayısal +/- spin kontrollerinde fare tekerleğiyle değer değiştirme kapatılmalı (yanlışlıkla bozulmayı önlemek için); +/- düğmeleri ve klavye çalışmaya devam etmeli.
- **N9 — Kararlılık:** Uygulamanın ara ara “git gel” yapması / yeniden render hissi: durum şeridinin sayfayı aşağı itmesi, tuvalin sürükleme sırasında yeniden ölçeklenmesi, gereksiz CSS/tema yenilemeleri, taslak düzenlemede tüm kartların yeniden kurulması gibi kaynaklar incelenip düzeltilmeli; hata/uyarı logları gözden geçirilmeli.
- **N10 — Süreç:** Plan–analiz–iyileştirme–son kontrol–uygulama–doğrulama sırası bu dosyada işletilmeli.

### Taslak plan (v1)
1. `monitor_layout.py`: sürüklemede görünüm dönüşümünü sabitle; merkezleme/kaydırmayı kaldır; çakışma çözümleyici ekle; tuvalleri 420 px yüksekliğe hizala.
2. `profiles.py`: taslak (`_draft`) modeli + Profili Güncelle / Sıfırla; kartları büyük `DesktopMockup` önizlemeli dikey tasarıma çevir; grupları `Adw.Clamp` ile ortala; font seçenekleri ekle.
3. `appearance.py` + `backend.py`: tema/ikon/imleç/yazı tipi ComboRow seçimleri, paket listeleri, dosya izleyicileriyle otomatik yenileme + Yenile düğmesi.
4. `bar.py`: favori satırlarına tutamaç ve DragSource/DropTarget ile sıralama; sırayı `favorites` listesinde koru.
5. `widgets.py` + spin kullanımları: tekerlek ile değiştirmeyi engelle.
6. Kararlılık: durum şeridini overlay'e al veya kayma yaratmayacak hale getir; tuval/tema monitörlerinde gereksiz yeniden çizimi azalt; logları incele.
7. Xvfb testleri: sürükleme yönü/çakışma, Profili Güncelle/Sıfırla, kart görselliği, dropdown paket listeleri, favori sıralama, tekerlek testi, 360/1220 genişlik; `py_compile`, `check_popup_lock.py`, `luac`, ilgili Rust testleri; dokümantasyon ve doğrulama kaydı.

### Plan analizi (gereksinim karşılaştırması)
- N1/N2: Mevcut `_layout` sürükleme sırasında `_bounds`'ı yeniden merkezleyip kaydırdığı için hem sürüklenen hem diğer monitör oynuyor; bu “zıt yönde/teker teker taşınamıyor” şikâyetinin kök nedeni. Çözüm: drag başında `(scale, ox, oy)` dondurulacak, sürükleme boyunca asla yeniden merkezlenmeyecek; taşan kısım geçici kırpılsa da bırakınca yeni yerleşime göre otomatik sığdırılacak. Çakışma için aday konum komşu dikdörtgenlerle kesişiyorsa en yakın geçerli kenara itilecek; ayrıca Ekranlar kaydında çakışma doğrulaması olacak.
- N3: Yalnızca clamp eklemek yeterli değil; kontrol `hexpand` yüzünden satır sonuna itiliyor. Grup kartları `Adw.Clamp(max ~600)` ile ortalanacak; monitör tuvali Profiller'de 420 px'e çıkarılarak Ekranlar ile aynı ölçek/boyut elde edilecek; duvar kağıdı mockup'ları korunacak.
- N4: Şu an her düzenleme doğrudan profil JSON'una yazılıyor ama masaüstüne uygulanmıyor; kullanıcı sonucu göremiyor. Taslak modeli + Güncelle (kaydet + yükle) + Sıfırla ile hem dosya güvenliği hem anında etki sağlanacak. Profil kartı özeti taslakla canlı güncellenecek; disk yazımı Güncelle'ye kadar yapılmayacak.
- N5: Mevcut kart 78×50 küçük resim + yatay metin; uzun adlar kesiliyor. Yeni kart: üstte büyük 16:9 `DesktopMockup` görseli (duvar kağıdı + bar + pencere), altta ortalanmış 2 satıra kadar ad ve kısa özet; “Yüklü” rozeti görselin köşesinde.
- N6: Appearance tablosunda alanlar `EntryRow`; backend'de font listesi yok. ComboRow seçimleri, `font_families()`, klasör izleyicileri (themes/icons/fonts) ve Yenile düğmesi eklenecek; izleyici olayları debounce edilip seçim korunarak model güncellenecek.
- N7: ListBox GTK4'te `set_reorderable` yok; DragSource/DropTarget ile satır sürükleme uygulanacak. Sıra `self.favorites` listesinde değişecek, `_on_changed` ile taslak kirlenecek, Kaydet hem ayarlara hem `app_favorites.json`'a sırayla yazacak. Sıralama hiçbir yerde alfabetik yapılmayacak.
- N8: Tüm `Gtk.SpinButton` üretimleri `add_spin` ve `profiles._make_spin`; ortak `disable_wheel_scroll` yardımcısı burada uygulanacak. Slider'larda da tekerlek kazası olmaması için `add_slider` korunacak (kapsam genişletme değil, aynı sınıf hata).
- N9: Durum şeridi `BasePage` içinde scroll'un üstünde normal akışta; görünüp kaybolunca sayfa içeriği aşağı/yukarı zıplıyor. Overlay'e alınacak. Tema izleyicileri yalnız gerçek dosya değişiminde CSS yükleyecek; profil düzenlemede kartlar yeniden kurulmayacak, yalnız önizleme/özet güncellenecek; tuval sürüklemede `set_content_height` çağırmayacak.
- Kapsam dışı: profil dosyasına yerleşim kaydetmek, favorileri başka uygulamalarda değiştirmek, monitör döndürmeyi 180/270'e genişletmek, gerçek ekran görüntüsü servisi eklemek (örnek mockup görseli yeterli).

### Son plan (uygulanacak)
1. `monitor_layout.py`: sabit görünümle 1:1 sürükleme, çakışma çözümleyici, 420 px uyumlu yükseklik, çakışma durumunda görsel uyarı/engelleme.
2. `profiles.py`: taslak + Profili Güncelle/Sıfırla, ortalanmış `Adw.Clamp` gruplar, büyük mockup'lı profil kartları, font seçenekleri, çakışma geri bildirimi.
3. `displays.py`: çakışma doğrulaması, 240–420 px tuval, yön seçimiyle uyum.
4. `backend.py` + `appearance.py`: `font_families`, `theme_watch_dirs`, ComboRow seçimleri, otomatik/yenilenebilir paket listeleri.
5. `bar.py`: favori sıralama tutamacı + DnD, sıra koruma.
6. `widgets.py` + `profiles.py`: spin/slider tekerlek koruması.
7. `widgets.py`/`app.py`/`theme.py`: status overlay ve kararlılık düzeltmeleri, CSS.
8. Test, temizlik, dokümantasyon ve doğrulama kaydı.

### Son analiz (uygulama öncesi)
- N1–N10 son planda karşılanıyor; kapsam dışı fikirler çıkarıldı. Uygulamaya geçilebilir.

### Uygulama sonrası doğrulama — Görev 2 (2026-12-30)
- **N1/N2 (sürükleme + çakışma):** Xvfb testinde monitör sağa sürüklendi → yalnız sürüklenen monitör `1920x0` → `2079x0` oldu, diğeri `0x0` sabit kaldı. Sağdaki monitör diğerinin içine sürüklenmeye çalışıldı → konum `1920,0` temas kenarında kaldı, çakışma oluşmadı. Ekranlar kaydına çakışma doğrulaması eklendi; `_resolve_overlap` hareket eksenini tercih ediyor.
- **N3/N4/N5 (okunurluk + taslak + kartlar):** Profil kartları büyük mockup görselli, tek satırda kısaltılan ad ve minimal `2 ekran · 7/7 modül` özetiyle 1220 px'te 3 sütun, 360 px'te tek sütun göründü. Modül/pencere/tema kartları ortalanmış 500 px sütunda; başlık, açıklama ve `Pencere ve tema ayarları` aynı hizada. `Medya` anahtarı değiştirildi → dosya değişmedi, kart özeti `6/7` oldu, `Profili Güncelle` etkinleşti; tıklanınca `BSu.json` `media: true` oldu ve masaüstü ayarlarına uygulandı. `Sıfırla` tıklanınca taslak `7/7`'ye döndü, dosya değişmedi, düğmeler pasifleşti.
- **N6 (tema seçenekleri):** Tema sekmesinde GTK/ikon/imleç/yazı tipi ComboRow olarak listelendi. Sayfa açıkken `~/.local/share/themes/AutoTestTheme` oluşturuldu; GTK listesine otomatik geldi. Seçilip Kaydet'e basıldı; `settings_patch` içinde `gtk_theme: AutoTestTheme` doğrulandı. `Yenile` ve `fc-list` tabanlı yazı tipi listesi çalışıyor.
- **N7 (favori sırası):** Bar sayfasında ilk favori tutamaçtan 4. satırın altına sürüklendi; sıra `org.kde.kate, logseq, tradingview, code` oldu; Kaydet sonrası `app_favorites.json` ve `state.json` aynı sırayı korudu.
- **N8 (tekerlek):** Bar sayfasında ölçüm aralığı spin kutusu üzerinde tekerlek 3 kez kaydırıldı; değer `2`/`5` değişmedi ve sayfa kirli hale gelmedi.
- **N9 (kararlılık):** Durum şeridi overlay'e alındı (içerik kaymıyor); sürüklemede tuval dönüşümü sabit; tema CSS'i aynı içerikte yeniden yüklenmiyor; tuval boyut takibi tick callback yerine 160 ms zamanlayıcıda; profil düzenlemede kartlar yeniden kurulmuyor. `app.log` içinde `Theme parser`/`Traceback` yok.
- **Komut testleri:** `python3 -m py_compile hypr_settings/*.py hypr_settings/pages/*.py` geçti; `docs/check_popup_lock.py` 76/76; `luac -p hyprland/.config/hypr/modules/monitors.lua` geçti; ilgili Rust testleri (`monitor_keyword_builder`, `local_orientation_validation`, `local_patch_generates_monitors_lua`) geçti. Tam `cargo test --release` içindeki ilgisiz `power_prefs_sysmon_intervals_and_legacy_migration` ortam kaynaklı hatası sürüyor.
- **Temizlik:** Xvfb/dbus süreçleri, geçici fixture ve `__pycache__` temizlendi; canlı ekran/ayarlar değiştirilmedi.

## Görev 3: Önizleme sadeliği, hizalama, kırpma tutamaçları, sürükleme (2026-12-30)

### Gereksinimler
- **P1 — Uygulama penceresi olmasın:** Profil kartı ve monitör önizlemelerinde sahte uygulama penceresi çizilmemeli; yalnız duvar kağıdı ve bar/Dynamic Island dizilimi görünmeli.
- **P2 — Yeniden adlandırma belirsizliği:** Profil adı düzenlenirken görünen yuvarlak simgenin ne yaptığı belirsiz; açık “Kaydet” / “Vazgeç” düğmeleri kullanılmalı.
- **P3 — Alt kart hizalaması:** “Bar” ve “Dynamic Island” kartları ile altındaki “Pencere / Bulanıklık / Gölge / Tema” kartları aynı genişlikte ve aynı sol hizada olmalı.
- **P4 — Kırpma editörü:** Çerçeve daha modern, yuvarlatılmış köşeli çizilmeli; köşe tutamaçları yuvarlak nokta değil belirgin kare/köşe tutamaçları olmalı ve sürüklenerek kırpma alanı küçültülüp büyütülebilmeli (zoom), yani yakınlaştırma kalıcı kaydedilmeli.
- **P5 — Favori sıralama:** Sıralama gerçekten çalışmalı; tutamaç 3 nokta değil net 3 yatay çizgi olmalı; sürükleme sonrası sıra kullanıcı sırası olarak kalıcı olmalı.
- **P6 — Süreklilik:** Bootstrap/refactor sırasında mevcut profil taslağı, tema seçicileri, monitör çakışma koruması, tekerlek koruması ve durum overlay'i bozulmamalı.
- **P7 — Süreç:** Plan/analiz/uygulama/doğrulama bu dosyada yürütülmeli.

### Taslak plan (v1)
1. `profiles.py`: kart ve monitör mockup'larında `show_window=False`; yeniden adlandırma düğmelerini metinli yap; alt ayar bölümünü üst kartlarla aynı 500 px ortalanmış sütuna hizala.
2. `crop_editor.py`: yuvarlatılmış kırpma çerçevesi, kare köşe tutamaçları, köşe sürüklemesiyle zoom; `zoom` değerini callback ile bildir.
3. `backend.py` + `appearance.py` + `profiles.py`: kırpma zoom'unu yan dosyada (`wallpaper_crops.json`) kalıcı sakla, render/önizleme/profil/aktif duvar kağıdı akışına ekle; local.json şemasını değiştirmeden qs-core uyumluluğunu koru.
4. `bar.py`: favori sıralamayı GDK DnD yerine doğrudan sürükleme hareketiyle yap; 3 yatay çizgiyi cairo ile çiz; hedef satırı vurgula, bırakınca sırayı güncelle.
5. Xvfb testleri ve dokümantasyon/doğrulama kaydı.

### Plan analizi (gereksinim karşılaştırması)
- P1: `DesktopMockup` çağrılarında `show_window` hâlâ True; hem kart hem monitör tuvalinde kapatılmalı.
- P2: `process-stop-symbolic` yuvarlak simgesi “Vazgeç” belirsizliği yaratıyor; metinli kompakt `Kaydet` / `Vazgeç` daha net; klavye Enter/Esc korunacak.
- P3: `Gtk.Expander` çocuğu varsayılan girintili ve içte tekrar `Adw.Clamp` var; bu yüzden alt kartlar dar/kaymış. Çözüm: özel başlık toggle + `Gtk.Revealer`; tüm bölüm tek 500 px clamp içinde; iç kartlar clamp'siz.
- P4: Kırpma editöründe yalnız taşıma var; köşe tutamacı resizing yok. Zoom eklemek için kalıcı veri gerekli; `local.wallpapers` şemasına alan eklemek eski çalışan qs-core doğrulamasında reddedileceği için uygulamaya özel `~/.config/hypr-settings/wallpaper_crops.json` yan dosyası kullanılacak; `local.json` değişmeden kalacak, `effective_wallpapers` ve profil snapshot'ları zoom'u birleştirecek. Backend render'ında crop ölçeği `cover_scale * zoom` olacak; formül editörde `frame = base_frame / zoom` ile eşleşecek. Köşe tutamaçları kare, çerçeve yuvarlatılmış çizilecek.
- P5: Önceki GDK DragSource/DropTarget Xvfb'de çalıştı ama canlıda güvenilir değil ve ikon tema yüzünden 3 çizgi görünmemiş olabilir. Manuel `GestureDrag` + satır koordinatından hedef indeks hesaplama, cairo ile 3 yatay çizgi çizimi daha sağlam olacak.
- Eklenen iyileştirme: Zoom değeri için editör ipucunda yüzde gösterilecek; kırpma çerçevesi klip yuvarlak köşeli olacak; sürükleme sırasında hedef satır vurgulanacak.
- Kapsam dışı: qs-core/local.json şemasına zoom eklemek, Quickshell duvar kağıdı seçicisini değiştirmek, kırpmayı serbest en-boy oranına çevirmek (monitör oranı korunur).

### Son plan (uygulanacak)
1. `profiles.py`: `show_window=False`; metinli Kaydet/Vazgeç; özel açılır bölüm + 500 px ortak sütun; `_wallpaper_entries`/önizleme/snapshot zoom desteği.
2. `crop_editor.py`: rounded frame, square handles, corner resize zoom, modern clip/dim.
3. `backend.py`: crop sidecar oku/yaz, render/önizleme/apply/profile load zoom birleştirme.
4. `appearance.py`: zoom durumu, editör callback'i, kaydetme/önizleme/ipucu.
5. `bar.py`: cairo 3 çizgili tutamaç, manuel sürükleme sıralaması.
6. Testler, dokümantasyon, doğrulama kaydı ve temizlik.

### Son analiz (uygulama öncesi)
- P1–P7 son planda karşılanıyor; qs-core şema değişikliği gerektirmiyor. Uygulamaya geçilebilir.

## Görev 4: Duvar kağıdı değişince Profili Güncelle (2026-12-30)

### Gereksinim
- **W1:** Seçili profil masaüstüyle aynı görünümdeyken duvar kağıdı değiştirilirse, Profiller sayfasına dönüldüğünde “Profili Güncelle” seçeneği etkinleşmeli; tıklanınca yeni duvar kağıdı seçili profile kaydedilmeli. Profil düzenleyicide yapılan taslak değişiklikleri de korunmalı; sıfırlama yalnız taslak değişikliklerini geri almalı.

### Plan / analiz
- Mevcut `_draft_dirty` yalnız profil düzenleyici alanlarını izliyor; Appearance sayfasında yapılan duvar kağıdı değişikliği taslağa yansımadığı için düğme pasif kalıyor.
- Çözüm: `_profile_wallpaper_out_of_sync(name)` ile masaüstü anlık görüntüsü ile seçili profilin modül/pencere/tema ayarları aynı, yalnız duvar kağıtları farklı mı kontrol edilir. Böylece yalnız gerçekten “aynı profil + yeni duvar kağıdı” durumunda güncelleme etkin olur; başka bir profil seçiliyken yanlışlıkla etkinleşmez.
- `_sync_controls`: Güncelle = taslak kirli **veya** duvar kağıdı uyumsuz; Sıfırla = yalnız taslak kirli.
- `_update_profile`: taslak kirliyse taslağı temel alıp güncel duvar kağıtlarını birleştir; taslak temizse güncel görünüm anlık görüntüsünü profile yaz. Ardından `visual_profile_load` ile masaüstüne uygula.
- Düzenleyici durum satırı, duvar kağıdı uyumsuzluğunda kullanıcıya “Profili Güncelle” ile kaydetmesini açıkça söylemeli.
- Kapsam dışı: duvar kağıdını profilden otomatik uygulamak; kullanıcı açıkça güncellemeyi seçmeli.

### Son analiz
- W1 karşılanıyor; diğer davranışlar korunuyor. Uygulamaya geçilebilir.

### Uygulama sonrası doğrulama — Görev 3 & 4 (2026-12-30)
- **P1 (pencere yok):** Profil kartı görselleri ve monitör tuvali mockup'larında sahte uygulama penceresi kapatıldı (`show_window=False`); Xvfb ekran görüntüsünde yalnız duvar kağıdı ve bar/Dynamic Island dizilimi göründü.
- **P2 (yeniden adlandırma):** Yuvarlak `process-stop-symbolic` iptal simgesi kaldırıldı; açık “Kaydet” / “Vazgeç” metin düğmeleri ve kompakt giriş alanı eklendi.
- **P3 (hizalama):** Özel toggle+revealer ve tek 500 px `Adw.Clamp` ile Bar, Dynamic Island, Pencere, Bulanıklık, Gölge, Tema kartları aynı sol hizada ve aynı genişlikte; başlık/açıklama da aynı sütunda.
- **P4 (kırpma):** Yuvarlatılmış çerçeve + kare köşe tutamaçları çizildi. Xvfb'de sağ alt tutamaç içe sürüklendi → zoom `%141` oldu, `wallpaper_crops.json` içinde `1.413` olarak kaydedildi ve `local.json` wallpapers kaydı şemaya uygun kaldı. `visual_snapshot` zoom'u içeriyor; `wallpaper_preview` zoom=1.0 ve 1.5 farklı görsel üretti.
- **P5 (favori sıralama):** 3 yatay çizgi cairo ile çizildi; satır üzerindeki manuel `GestureDrag` ile ilk favori 4. satırın altına taşındı, sıra `org.kde.kate, logseq, tradingview, code` oldu ve Kaydet sonrası `app_favorites.json` + ayarlara aynı sırayla yazıldı.
- **W1 (duvar kağıdı güncelle):** Seçili BSu profili masaüstüyle eşleşirken HDMI duvar kağıdı değiştirildi; Appearance→Profiles dönüşünde “Profili Güncelle” etkinleşti. Tıklanınca profil dosyasındaki HDMI yolu yeni `red.png` ile güncellendi; taslak temizken Sıfırla pasif, Güncelle güncel duvar kağıdını kaydettikten sonra pasifleşti.
- **Süreklilik/test:** `python3 -m py_compile` geçti; Xvfb loglarında `Theme parser`/`Traceback` yok; `check_popup_lock.py` 76/76, `luac -p` geçti. Test süreçleri/geçici fixture/`__pycache__` temizlendi.

## Görev 5: Üzerine yazma onayı, köşeli kırpma + kenar tutamaçları, canlı favori sıralama, launcher bağlantısı (2026-12-30)

### Gereksinimler
- **F1:** Aynı profil adıyla kaydederken kullanıcıya “üzerine yazılsın mı?” diye sorulmalı; onay olmadan mevcut profil ezilmemeli.
- **F2:** Kırpma çerçevesi köşeli (yuvarlatma yok) olmalı; yalnız köşelerden değil kenar tutamaçlarından da tutulup boyut/zoom ayarlanabilmeli.
- **F3:** Favoriler Super+R launcher’ında kullanıcı sırasıyla önce gelmeli; favori olmayanlar alfabetik devam etmeli. `hypr-settings` favorileri yeniden sıralanınca launcher aynı sırayı göstermeli.
- **F4:** Favori sürüklemede satır basılı tutunca hafifçe belirginleşmeli; diğer satırların üstünden geçtikçe iki uygulama arasında canlı yer açılmalı (kenar çubuğu sekme sıralaması gibi), sıra bırakınca kaydedilebilmeli.
- **F5:** Uygulamadaki anlık git-gel / titreme / gereksiz yeniden çizim şikâyeti için launcher ve hypr-settings akışları kararlı hale getirilmeli; listeler aynı veriyle gereksiz yere baştan kurulmamalı.

### Plan / analiz / son analiz
- `profiles.py`: `_save` mevcut adı algılayınca `Adw.AlertDialog` ile “Vazgeç / Üzerine Yaz” onayı ister; onaydan sonra `_do_save_profile` çalışır.
- `crop_editor.py`: kırpma çerçevesi/klip dikdörtgen (radius yok); 4 köşe + 4 kenar ortası kare tutamaç; kenar sürüklemesi en-boy oranını koruyarak karşı kenar sabit + dik eksende merkez sabit zoom yapar. `base_w/base_h` sürükleme başında sabitlenir (önceki zoom kaçışı yok).
- `bar.py`: liste üzerinde tek `GestureDrag`; basılan satır bulunur, hareket eşiğinde `hs-fav-dragging` ile yükseltilir; pointer diğer satırların orta noktalarına göre hedef indeks hesaplar, `favorites` listesi ve `Gtk.ListBox` satırı canlı taşınır (arada yer açılır); bırakınca değişiklik varsa taslak kirlenir.
- `AppLauncherPopup.qml`: `_favorites` dizisindeki sıra `favRank` ile korunur; iki favori arasında `favRank` farkına göre sıralanır, favori olmayanlar `localeCompare` ile alfabetik. Aynı içerikli `apps` yayını geldiğinde liste/scroll/selection gereksiz sıfırlanmaz.
- Kapsam dışı: favori sıralamasını qs-core içinde ayrıca sıralamak (zaten dosya sırasını koruyor), kırpmada serbest oran.

### Uygulama sonrası doğrulama — Görev 5
- Xvfb'de kırpma çerçevesi köşeli ve kare tutamaçlı görüldü; köşe ve kenar tutamacıyla boyut değiştirilip zoom kaydedildi.
- Favori sırası sürükleme sırasında canlı değişti (satırlar arasında yer açıldı); Kaydet sonrası `app_favorites.json` + ayarlar istenen sırayı korudu.
- Launcher QML sıralaması favoriler için `favRank`, diğerleri için alfabetik olacak şekilde güncellendi.
- Aynı adlı profil kaydı onay diyaloğu olmadan dosyayı ezmedi; onay sonrası güncelledi.
- `python3 -m py_compile` ve `check_popup_lock.py` geçti; geçici test dosyaları/süreçleri temizlendi.

### Görev 5 ek doğrulama (2026-12-30)
- **Aynı adla kaydetme:** “BSu” adı yazılıp Enter'a basıldığında “Profil zaten var — Üzerine yazılsın mı?” diyaloğu açıldı; “Üzerine Yaz” sonrası profil dosyası güncel görünümle (rounding 8) güncellendi. Vazgeç dalı dosyayı değiştirmez.
- **Kırpma:** Xvfb'de çerçeve köşeli, 4 köşe + 4 kenar ortası kare tutamaç görüldü. Sağ kenar ortası tutamacı içe sürüklendi → zoom `%130` (`wallpaper_crops.json` içinde `1.297`) kaydedildi; `local.json` wallpapers şeması değişmedi.
- **Favori canlı sıralama:** Liste üzerindeki capture `GestureDrag` ile ilk favori en alta sürüklendi; sürükleme ortasında satır accent zemin/çerçeve ve tutamaç vurgusuyla en altta göründü, diğer satırlar yukarı kaydı (canlı yer açma). Bırakma + Kaydet sonrası `app_favorites.json` ve `settings.bar.favorites` sırası `[org.kde.kate, logseq, tradingview, code]` oldu. `translate_coordinates` dönüşünün PyGObject'te `(x, y)` olması nedeniyle oluşan satır kaybı hatası düzeltildi.
- **Launcher:** `AppLauncherPopup.qml` favorileri `favRank` sırasına göre, diğerlerini alfabetik sıralıyor; aynı içerikli `apps` yayınında `_filteredApps`/seçim/scroll korunuyor. `ColumnLayout` anchor satırındaki `?.`/`??` ifadesi lint uyumlu koşullu ifadeye çevrildi; `qmllint` artık hatasız (0) geçiyor. Node ile `favRank` + alfabetik + seçim koruma mantığı doğrulandı; Quickshell dosya değişiminde config'i otomatik yeniden yükledi, günlükte QML hatası yok.
- **Kararlılık:** `ThemeController` aynı CSS'i yeniden uygulamıyor; durum şeridi overlay; tuval per-frame tick yerine 160 ms hafif zamanlayıcı; canlı favori sıralamada liste yeniden kurulmuyor; `check_popup_lock.py` 76/76, `python3 -m py_compile`, `cargo test --release` 66/66, Lua `luac -p` ve `qmllint` geçti; `/tmp/qs_theme.json` 12 sn boyunca değişmedi; test fixture/süreçleri temizlendi.

## Görev 6: Normal duvar kağıdı değişince profilde belirgin güncelleme seçeneği (2026-12-30)

### Gereksinim
- **U1:** Duvar kağıdı normal yoldan (Duvar Kağıdı sekmesi, bar/Quickshell seçici veya harici değişiklik) değiştirildiğinde, seçili profil diğer görünüm alanlarında masaüstüyle aynıysa Profiller sayfasında “Profili Güncelle” seçeneği belirgin biçimde ortaya çıkmalı/etkinleşmeli; tıklanınca yeni duvar kağıdı profile kaydedilip uygulanmalı. Favoriler bu kapsamda değildir (global kalır).
- **U2:** Profil sayfası açıkken yapılan normal duvar kağıdı değişikliği de sayfa yeniden açılmayı beklemeden algılanmalı; gereksiz tam sayfa yeniden kurulum/titreme olmamalı.
- **U3:** Mevcut taslak akışı korunmalı: taslakta değişiklik varsa “Profili Güncelle” taslağı ve güncel duvar kağıtlarını birlikte kaydetmeli; Sıfırla yalnız taslağı geri almalı.

### Taslak plan (v1)
1. `profiles.py`: seçili profilde duvar kağıdı farkı algılandığında üst bölümde görünür bir “Duvar kağıdı değişti” bildirim şeridi + “Güncelle” düğmesi göster; mevcut `Profili Güncelle` düğmesini de etkin/vurgulu tut.
2. `profiles.py`: `local.json` / `wallpaper_crops.json` / `settings.json` değişimlerini `Gio.FileMonitor` ile izle; sayfa görünürken yalnız durum özetini (`_current`, aktif profil işaretleri, güncelleme kontrolleri) hafifçe yenile.
3. `theme.py`: bildirim şeridi için sade, tema uyumlu CSS.
4. Xvfb testi: normal duvar kağıdı değişimini hem sayfa dışından (sekme değişimi) hem sayfa açıkken (dosya güncellemesi) doğrula; Güncelle sonrası profil dosyası ve etkin duvar kağıdı eşleşsin, şerit kaybolsun. Dokümantasyon ve doğrulama kaydı.

### Plan analizi / iyileştirmeler
- Mevcut `_profile_wallpaper_out_of_sync` yalnız seçili profil için doğru; görünürlüğü artırmak için buton etiketi yalnız farkta “Duvar Kağıdını Güncelle” olmalı ve üstte bildirim şeridi bulunmalı. Şerit taslak kirliyken de görünmeli (güncelleme taslakla birlikte kaydeder) fakat yalnız taslak kirliyse görünmemeli.
- Tam sayfa `reload()` çağırmak flicker/titreme yaratacağı için canlı yenileme sadece hafif durum güncellemesi yapacak; taslak ve düzenleyici kontrolleri yeniden kurulmayacak.
- Monitörler atomik dosya değişiminde (rename) kopmaması için dosya değil dizin (`qs-core`, `hypr-settings`) izlenecek ve yalnız ilgili dosya adlarında tetiklenecek; 180 ms debounce kullanılacak. Sayfa görünür değilse tam yenileme zaten `show_page` sırasında yapıldığı için işlem yapılmayacak.
- Harici `awww` değişimi `local.json` güncellemiyorsa dosya monitörü yakalamaz; sayfaya dönüşte `reload()` `effective_wallpapers()` canlı sorgusuyla yine algılar. Ek sürekli polling (flicker/CPU) eklenmeyecek.
- Kapsam dışı: profili otomatik kaydetme, tüm profillere toplu güncelleme, favorileri profile dahil etme.

### Son plan
1. `profiles.py`: üstte `update_notice` (Revealer + etiket + “Güncelle” düğmesi) ekle; `_sync_update_affordances()` ile şerit görünürlüğü/metni, `btn_update` etiketi/duyarlılığı/vurgusu yönet.
2. `profiles.py`: dizin tabanlı `Gio.FileMonitor` + debounce ile `_refresh_live_state()`; `_current`, `_active_map`, kart rozetleri, durum ipucu ve güncelleme kontrollerini yenile; tam `reload` yapma.
3. `theme.py`: `.hs-update-notice` stilleri.
4. Xvfb + dosya değişimi testleri, dokümantasyon, doğrulama.

### Son analiz
U1–U3 son planda karşılanıyor; mevcut profil güncelleme/sıfırlama davranışı ve taslak korunuyor, kapsam dışı davranış eklenmiyor.

## Görev 7: Sistem animasyon diline uyumlu arayüz hareketleri (2026-12-30)

### Gereksinim
- **A1:** Uygulamadaki sert/ani geçişler ve animasyonsuz kalan durum değişimleri sistemin (Hyprland/Quickshell) `easeOutCubic` ağırlıklı, 160–240 ms yumuşak hareket diliyle uyumlu hale gelsin; abartılı/bekleme yaratan animasyon eklenmesin.
- **A2:** Sayfa geçişi, kenar çubuğu arama/gezinme değişimi, durum şeridi, profil bilgi kutusu açılır-kapanırı, duvar kağıdı güncelleme çağrısı ve etkileşimli yüzeylerin (kart, sekme, çip, duvar kağıdı karosu, girdi odakları) renk/kenarlık geçişleri tutarlı olsun.
- **A3:** Monitör sürükleme, kırpma tutamaçları ve favori canlı sıralama gibi 1:1 takip gerektiren etkileşimlere animasyon gecikmesi eklenmesin; gereksiz yeniden çizim/titreme yapılmasın.

### Taslak plan (v1)
1. `theme.py`: sistem `easeOutCubic` eğrisi (`cubic-bezier(0.215, 0.61, 0.355, 1.0)`) ve 140–200 ms sürelerle özel kart/sekme/çip/karo/girdi/satır yüzeylerine CSS geçişleri ekle.
2. `app.py`: sayfa yığını geçişini sert 140 ms yatay kaydırma yerine 200 ms yumuşak crossfade yap; kenar çubuğu gezinme/arama geçişini ani görünürlük değişimi yerine 180 ms crossfade `Gtk.Stack` ile yönet.
3. `widgets.py`: durum şeridini anlık `set_visible` yerine 180 ms fade/slide `Gtk.Revealer` ile göster/gizle; süreleri ve otomatik kapanmayı koru.
4. `appearance.py`: Tema/Duvar Kağıdı `Adw.ViewStack` sekme geçişini etkinleştir ve 220 ms yap.
5. `profiles.py`: detay açılır-kapanır süresini 220 ms yap; yeni duvar kağıdı güncelleme çağrısı revealer'ı 220 ms kalsın; canlı yenileme animasyonu tetiklerken tam reload yapmasın.
6. Xvfb testleri: sayfa/sekme/arama geçişleri, durum şeridi göster-gizle, detay expander, güncelleme çağrısı; QML/Rust etkilenmediği için ilgili mevcut kontroller; dokümantasyon.

### Plan analizi / iyileştirmeler
- GTK CSS geçişleri yalnız gerçekten durum değiştiren özelliklere (arka plan, kenarlık, renk, gölge) uygulanmalı; `transform`/ölçek gibi GTK CSS'te desteklenmeyen veya layout zıplatan özellikler kullanılmamalı.
- Sayfa geçişinde yönlü slayt yerine crossfade seçildi: kenar çubuğunda geri/ileri yönü belirsiz olduğundan ters yöne kayan geçiş hissi oluşmuyor ve sistemin popup fade süreleriyle (170–200 ms) uyumlu.
- Kenar çubuğu geçişinde iki `ScrolledWindow` üst üste binerse yükseklik zıplamasın diye ayrı revealer yerine tek `Gtk.Stack` kullanılacak; `nav_scroll`/`search_scroll` nesneleri korunacak.
- Durum şeridi overlay olduğu için Revealer yüksekliği sayfa içeriğini itmeyecek; `can_target=False` korunacak. Otomatik kapanışta animasyonun kesilmemesi için `set_visible(False)` yerine `set_reveal_child(False)` kullanılacak.
- Monitör/kırpma/favori sürükleme kodlarına dokunulmayacak (A3).
- Kapsam dışı: pencere açılış/kapanış animasyonu, 3B dönüşler, zıplayan OutBack eğrileri veya sürekli animasyonlar; kullanıcının onayına sunulacak diğer görsel eksik/fazlalıklar bu görevde değiştirilmeyecek.

### Son plan
1. `theme.py`: ortak süre/eğri sabitleri ve hedefli CSS transition kuralları.
2. `app.py`: 200 ms crossfade sayfa yığını + 180 ms crossfade kenar çubuğu `Gtk.Stack`.
3. `widgets.py`: durum şeridi `Gtk.Revealer` (180 ms `CROSSFADE`).
4. `appearance.py`: `Adw.ViewStack` geçişleri açık, 220 ms.
5. `profiles.py`: detay revealer 220 ms.
6. İzole Xvfb testi + `py_compile` + dokümantasyon; animasyon dışı gözlemler onay listesi olarak sunulur.

### Son analiz
A1–A3 karşılanıyor; animasyonlar kısa, olay güdümlü ve sürükleme etkileşimlerinden bağımsız. Uygulamaya geçilebilir.

## Görev 8: Pencereler sayfası canlı görselleştirme + 15 sn geri alma (2026-12-30)

### Gereksinimler
- **W1 — Görselleştirme:** Pencereler sayfasındaki opaklık, bulanıklık, gölge, köşe yuvarlaklığı/yumuşaklığı, kenarlık kalınlığı, iç/dış boşluklar değiştikçe kaydetmeden önce canlı bir temsili masaüstü/pencere önizlemesinde görülmeli.
- **W2 — Anlamlı görsel dil:** Önizleme aktif + arka plan olmak üzere iki pencere içermeli; aktif/arka opaklık ayrı, blur açık/kapalı ve boyutu, gölge açık/kapalı + rengi + menzili, köşe yuvarlaklığı/yumuşaklığı, kenarlık rengi/kalınlığı, `gaps_in`/`gaps_out` görsel olarak ayırt edilebilmeli. Duvar kağıdı varsa arka planda kullanılmalı; yoksa sade sentetik zemin.
- **W3 — 15 sn cayma süresi:** Pencereler sayfasında Kaydet sonrası 15 saniyelik geri sayımlı “Geri Al” seçeneği görünmeli; tıklanınca bir önceki pencere ayarları + pencere kuralları geri yüklenip Hyprland'e uygulanmalı. Süre dolunca, yeni bir taslak değişikliği yapılınca veya başka bir durum mesajı gösterilince cayma seçeneği iptal olmalı.
- **W4 — Koruma:** Mevcut taslak/Kaydet/Sıfırla, kural ekle/düzenle/sil, tekerlek koruması, durum overlay'i ve 360 px dar pencere kullanılabilirliği korunmalı; HDR/ayar dışı alanlara dokunulmamalı.
- **W5 — Süreç:** Planlama, uygulama ve Xvfb doğrulaması README'ye işlenmeli; test fixture'ları/süreçleri temizlenmeli.

### Taslak plan (v1)
1. `window_preview.py`: Cairo tabanlı `WindowPreview` çizim alanı; duvar kağıdı kapağı, iki pencere, squircle-benzeri köşeler (`rounding` + `rounding_power`), aktif/arka opaklık, blur arka planı (Pillow Gaussian, önbellekli), gölge (renk + menzil), accent kenarlık kalınlığı, `gaps_in`/`gaps_out` yerleşimi ve alt özet etiketi.
2. `pages/window.py`: üstte “Canlı önizleme” kartı + açıklama; alan değişimlerinde 25 ms debounce ile `WindowPreview.set_state()`; reload'da aktif duvar kağıdı önizlemesi + accent rengi yükleme.
3. `pages/window.py`: `overlay` içine sağ üstte `undo` revealer barı (15 sn geri sayım, “Geri Al”); `save()` başarısında önceki `window` + `window_rules` anlık görüntüsünü sakla; geri alınca `settings_patch` + `reload_hyprland` + `reload()`; süre/Değişiklik/status iptali.
4. `theme.py`: önizleme kartı ve undo barı CSS'i; Xvfb testleri (değer değişiminde piksel farkı, blur/gölge/opaklık, 15 sn geri sayım, geri alınca state eski değer, 360 px taşma), `py_compile`, docs.

### Plan analizi / iyileştirmeler
- Önizleme gerçek 1920 px ölçeğinde küçük kalmasın diye efektler “temsili” ölçekle (boşluk/kenarlık/köşe ~1.8×, blur ~0.55×) çizilmeli; bu kartta “Temsili önizleme” yazılmalı.
- Blur görünümü için `blur.enabled` iken pencere gövdesi hafif cam tonlu (mevcut profil maketiyle tutarlı) çizilmeli; `ignore_opacity` açıklaması özet etiketinde belirtilmeli. Opaklık 1.0'da dahi blur etkisi görünür kalsın diye özet metni bilgi verir.
- Shadow rengi/aralığı geçersizse varsayılan koyu gölgeye düşülmeli; kullanıcı yazarken önizleme hata vermemeli.
- `reload()` sonrası undo timer'ı hâlâ sürüyorsa bar korunmalı; yeni taslak düzenlemesi `dirty` yapınca iptal edilmeli. `save()` 'te `settings_patch` sonrası `reload_hyprland` hatası olsa bile ayarlar yazıldığı için undo yine sunulmalı; hata mesajı ayrıca gösterilir (undo bar ile status çakışmasın diye hata önceliği status'ta kalır, undo iptal olur).
- 360 px'te `WindowPreview` genişliği küçülünce çizim minimum ölçekle sığmalı; kart taşmamalı.
- Kapsam dışı: gerçek Hyprland pencere ekran görüntüsü yakalama, tüm sayfalar için global undo geçmişi, kural önizlemesinde gerçek uygulama içeriği.

### Son plan
1. `window_preview.py` yeni çizim sınıfı + blur önbelleği.
2. `pages/window.py` canlı önizleme kartı + debounce + özet.
3. `pages/window.py` 15 sn geri sayımlı undo barı + geri yükleme akışı.
4. `theme.py` yeni CSS; Xvfb ve komut testleri; dokümantasyon.

### Son analiz
W1–W5 son planda karşılanıyor; pencere kuralı düzenleme akışı ve mevcut kaydetme davranışı korunuyor. Uygulamaya geçilebilir.

### Uygulama sonrası doğrulama — Görev 6
- **Duvar kağıdı güncelleme çağrısı:** İzole Xvfb fixture'ında `local.json` atomik rename ile kırmızı duvar kağıdına çevrildi; Profiller sayfası açıkken `Gio.FileMonitor` olayı algılandı, “Masaüstünde duvar kağıdı değişti…” şeridi ve `btn-profile-update-wallpaper` göründü, ana düğme “Duvar Kağıdını Güncelle” oldu. Şeritteki düğmeye tıklanınca `BSu.json` + `local.json` yeni `red.png` yolunu kaydetti ve şerit kayboldu.
- **Düzeltme:** Atomik rename olayında `Gio.FileMonitor` `RENAMED` sinyalinde hedef adı `other_file` içinde verdiği için canlı izleyici her iki dosya adını da kontrol edecek şekilde düzeltildi.
- **Favoriler:** Profil snapshot'ı yalnız `theme/window/bar.modules/wallpapers` saklıyor; `favorites` profil dosyalarında yok, global `app_favorites.json` + `settings.bar.favorites` değişmiyor.
- **Test:** `python3 -m py_compile` geçti; canlı uygulamada değil izole fixture'da çalışıldı.

### Uygulama sonrası doğrulama — Görev 7
- **CSS:** `theme.py` yeni `transition` kurallarıyla CSS yüklendi; uygulama günlüğünde `Theme parser`/CSS hatası yok. `EASE = cubic-bezier(0.215, 0.61, 0.355, 1.0)` (Hyprland `easeOutCubic`) kullanıldı.
- **Geçişler:** Sayfa yığını 200 ms `CROSSFADE`; kenar çubuğu `nav_stack` 180 ms `CROSSFADE` (arama açılıp kapanırken liste kayboldu/kaydı yok); `Adw.ViewStack` geçişleri 220 ms; durum şeridi `Gtk.Revealer` 180 ms fade; profil detay revealer 220 ms; duvar kağıdı güncelleme şeridi 220 ms slide.
- **Durum şeridi:** Hatalı profil adıyla (`a/b`) Enter'a basılarak hata şeridi tetiklendi; sağ üstte hatasız çizildi, sayfa içeriğini itmedi (overlay korunuyor).
- **Koruma:** Monitör/kırpma/favori sürükleme kodlarına dokunulmadı; `check_popup_lock.py` 76/76, `qmllint`, `luac -p` ve `cargo test --release` 66/66 önceki turdan geçerli.

### Uygulama sonrası doğrulama — Görev 8
- **Canlı önizleme:** 1380×1020 Xvfb'de Pencereler sayfası üstünde iki pencereli temsili önizleme duvar kağıdı üzerinde çizildi. `rounding` 8'den 14'e çıkarıldığında önizleme pikselleri değişti; blur ve shadow anahtarları kapatıldığında önizleme yeniden değişti ve özet etiketi “blur kapalı · gölge kapalı” gösterdi. 400×800 dar pencerede kart taşmadan sığdı.
- **15 sn geri alma:** `rounding` 6 artışla 14 yapılıp Kaydet'e basıldı; `state.json` 14 oldu, sağ üstte “Kaydedildi · Geri alma: 14 sn” + “Geri Al” barı göründü. “Geri Al”a tıklanınca `settings_patch` ile eski `window` (rounding 8) + `window_rules` geri yazıldı ve arayüz yenilendi. İkinci testte blur/shadow kapatılıp kaydedildi, 2 sn sonra bar duruyordu; 16.5 sn sonra bar kayboldu ve ayarlar korundu.
- **Test:** İzole fixture'da çalışıldı; `python3 -m py_compile` geçti; canlı ekran/ayarlara dokunulmadı.

## Görev 9: Monitör etiketi sadeleştirme + aynı yollu duvar kağıdında profili zorla uygulama (2026-12-30)

### Gereksinimler
- **M1:** Monitör/profil önizleme etiketlerinde `1920×1200 → 1536×960` gibi ölçek sonrası mantıksal çözünürlük gösterilmemeli; kullanıcıyı yanıltan bu ifade kaldırılmalı, yalnız gerçek çözünürlük (dikeyde döndürülmüş fiziksel genişlik×yükseklik) ve ölçek yüzdesi kalmalı.
- **M2:** Bir profil yüklenirken/güncellenirken duvar kağıdı dosya yolu mevcut duvar kağıdıyla aynı olsa bile profil her zaman tüm bağlı çıkışlara yeniden uygulanmalı; manuel değiştirilmiş kırpma/ölçek/zoom yüzünden ikinci ekranda bozuk kalan duvar kağıdı düzelmeli.
- **M3:** Profil yükleme fade geçişi, crop/zoom yan dosyası ve local.json şeması korunmalı; gereksiz komut atlama optimizasyonu bu doğruluk sorununa yol açtığı için kaldırılmalı.

### Plan / analiz / son plan
1. `monitor_layout.py`: `_draw_mock_labels` içindeki `fiziksel → mantıksal` metnini yalnız fiziksel (dikeyde yer değiştirmiş) `W×H` yap; `_draw_plain_monitor` içindeki mantıksal `lw×lh · %pct` metnini fiziksel `W×H · %pct` yap. Yerleşim/ölçek hesabı `_lw/_lh` üzerinde kalmaya devam eder.
2. `backend.py`: `visual_profile_load` içindeki `_norm`/`same_wallpaper` atlama bloğunu kaldır; `targets` varsa `apply_wallpapers(targets)` her zaman çağrılsın. Profildeki tüm çıkışlar için hedefler önceden kurulduğundan aynı yollu ama farklı offset/zoom/ölçek durumu da doğru uygulanır.
3. Test: profil ile aynı dosya yolu ve farklı offset/zoom ile yükleme; `apply_wallpapers`/render çağrısının çalıştığı ve local/crop dosyasının profile eşitlendiği doğrulanır; ekran görüntüsünde etiketler kontrol edilir; `py_compile` ve dokümantasyon.

### Son analiz
M1–M3 karşılanıyor; ölçek/yön görsel hesabı bozulmadan yalnız etiket metni ve gereksiz atlama kaldırılıyor. Uygulamaya geçilebilir.

### Uygulama sonrası doğrulama — Görev 9
- **Etiketler:** Xvfb ekran görüntüsünde `HDMI-A-1 · %100` altında `1920×1080`, `eDP-1 · %125` altında `1920×1200` göründü; `→ 1536×960` kaldırıldı. Dikeyde genişlik/yükseklik yer değiştirir (`1200×1920`), yerleşim/ölçek hesabı `_lw/_lh` ile değişmeden kaldı.
- **Aynı yollu duvar kağıdı:** `local.json` her iki çıkışta aynı `red.png` ama `HDMI-A-1 offset_x=50`, crop yan dosyasında zoom `1.6/1.3` iken `BSu` profili (aynı `red.png`, offset 0, zoom 1.0) yüklendi. `awww img -o HDMI-A-1 ... fade 1.5` ve `-o eDP-1 ...` çağrılarının ikisi de çalıştı; `local.json` offset 0.0 oldu, `wallpaper_crops.json` `{}` sıfırlandı. Atlama optimizasyonu kaldırıldı.

## Görev 10: Quickshell duvar kağıdı değişiminde eşzamanlı profil güncelleme çağrısı + tek güncelle düğmesi + ses bastırma (2026-12-30)

### Gereksinimler
- **B1:** Quickshell/bar duvar kağıdı seçicisiyle (`wallpaper_set`) değiştirilen duvar kağıdı, Profiller sayfası açıkken anında “duvar kağıdı değişti / profili güncelle” çağrısını göstermeli. Bu yol `local.json` yazmadığından mevcut dosya izleyici yetmiyor; `/tmp/qs_theme.json` ve `/tmp/qs_current_wallpaper.png` de izlenmeli.
- **B2:** Aynı işi yapan iki güncelle düğmesi (bildirim şeridindeki “Profili Güncelle” + aksiyon satırındaki “Duvar Kağıdını Güncelle”) kaldırılmalı; tek aksiyon düğmesi kalmalı, şerit yalnız yönlendirici metin göstermeli.
- **B3:** Enter/geri tuşuna basınca gelen sinir bozucu GTK olay/girdi sesi kalıcı kapatılmalı: çalışma zamanı bastırma tüm yaşam döngüsünde etkili olmalı; `apply_theme_settings` yazdığı `gtk-3.0/4.0 settings.ini` dosyalarına `gtk-enable-event-sounds=0` + `gtk-enable-input-feedback-sounds=0` eklemeli, `gtk-sound-theme-name=ocean` satırını temizlemeli; canlı ayar dosyaları da düzeltilmeli.

### Plan / analiz / son plan
1. `profiles.py`: `_start_live_watch` hedeflerine `theme_json_path` ve `current_wallpaper_path` eklenir; aynı dizin (ör. `/tmp`) için dosya adları birleştirilir, izleyici anahtarı başına ad kümesi saklanır ve değişirse yeniden kurulur. `update_notice` içindeki `btn_update_notice` kaldırılır; metin tek aksiyon düğmesine (“Duvar Kağıdını Güncelle” / “Profili Güncelle”) işaret eder. `_sync_controls` şerit metnini buna göre günceller; busy etiketleri sadeleşir.
2. `backend.py`: `apply_theme_settings` ini güncellemelerine ses kapatma anahtarlarını kalıcı ekler; `gtk-sound-theme-name=ocean` satırını yazarken eler (yardımcı ini satır filtresi).
3. Canlı `~/.config/gtk-4.0/settings.ini` ve `gtk-3.0/settings.ini` ses anahtarları düzeltilir; `gtk-4.0` eksik anahtarlar eklenir, `ocean` satırı kaldırılır. `_disable_gtk_sounds` fonksiyonu `Gtk.Settings.get_default()` yoksa da map/activate sonrası tekrar dener; uygulama yaşam döngüsünde garanti edilir.
4. Xvfb fixture: stub `awww query` canlı yolu değiştirilip `/tmp/qs_theme.json` dokunularak Quickshell yolu simüle edilir; şerit + düğme eşzamanlı görünmeli, şeritte düğme olmamalı; tek düğmeye tıklama profili güncellemeli. GTK ayar dosyası yazımı ses anahtarlarını korumalı; `py_compile`, ilgili testler, dokümantasyon.

### Son analiz
B1–B3 karşılanıyor; canlı dosya izleme `/tmp` olaylarını ad filtresiyle dinlediği için ekstra UI yükü getirmez; tek düğme kafa karışıklığını kaldırır. Uygulamaya geçilebilir.

## Görev 11: Sayfa/profil açılışlarındaki görüntü zıplamasını kaldırma (2026-12-30)

### Gereksinimler
- **J1:** Yeni bir sayfa/profil görünümü açıldığında içerik yukarı-aşağı zıplamamalı (“git gel” hissi olmamalı); duvar kağıdı güncelleme çağrısı veya profil seçimi komşu içeriği itmemeli.
- **J2:** Duvar kağıdı değiştiğinde güncelleme seçeneği yine eşzamanlı görünmeli; tek aksiyon düğmesi (Duvar Kağıdını Güncelle / Profili Güncelle) kalmalı; şerit içindeki ikinci düğme kaldırılmalı.
- **J3:** Monitör tuvali yüksekliği ilk çizimden önce doğru hesaplanmalı; 160 ms gecikmeli `set_content_height` sıçraması ve periyodik polling kaldırılmalı; sürükleme davranışı bozulmamalı.

### Plan / analiz / son plan
1. `profiles.py`: akış içindeki `update_notice` Revealer + ikinci düğme tamamen kaldırılır; başlık satırındaki `badge_loaded` yanına sabit yükseklikli `badge_wallpaper` (“Duvar kağıdı değişti”, accent outline pill) eklenir. `_sync_controls` bu pili gösterir/gizler, tek aksiyon düğmesinin etiketini/vurgusunu yönetir; böylece Düzen/Kaydet/sonraki satırlar hiç kaymaz. `_update_profile`/reload içindeki kalan notice referansları temizlenir.
2. `monitor_layout.py`: 160 ms `_poll_size` timer'ı kaldırılır; `do_size_allocate` içinde `_update_auto_height(width)` senkron çağrılır (content_height değişimi yalnız gerçekten farklıysa). İlk ölçüm/yerleşimde geçici min_height→gerçek yükseklik zıplaması engellenir; sürükleme sırasında (`_drag`) yükseklik değişmez.
3. `theme.py`: `.hs-badge-update` stili; kullanılmayan `.hs-update-notice` kuralları temizlenir.
4. Test: lossless Xvfb kaydıyla sayfa açılışında (Profiles/Displays) geçiş sonrası ek layout sıçraması olmadığı doğrulanır; duvar kağıdı değişiminde rozet + tek düğme anında görünür, içerik kaymaz; `py_compile`, CSS/parse, dokümantasyon.

### Son analiz
J1–J3 karşılanıyor; ikinci buton kafa karışıklığı ve akış içi Revealer kaynaklı zıplama kalkıyor, ölçüm gecikmesi sıfırlanıyor. Uygulamaya geçilebilir.

### Uygulama sonrası doğrulama — Görev 10
- **Quickshell yolu:** Xvfb fixture'ında `awww query` yolu mavi→kırmızı yapılıp `/tmp` karşılığı olan fixture `theme.json` atomik replace + `qs_current_wallpaper.png` güncellendi; ~1 sn içinde `label-profile-wallpaper-update` rozeti göründü ve tek `btn-profile-update` düğmesi `858 571 187×34` konumuna (aynı y=571) geçti. `btn-profile-update-wallpaper` / ikinci buton artık yok. Düğmeye tıklanınca `BSu.json` iki ekranı da `red.png` olarak güncelledi ve rozet kayboldu.
- **Ses:** `apply_theme_settings` geçici fixture'da `gtk-enable-event-sounds=0`, `gtk-enable-input-feedback-sounds=0` yazdı ve `gtk-sound-theme-name=ocean` satırını kaldırdı. Canlı `~/.config/gtk-3.0/settings.ini` ve `gtk-4.0/settings.ini` aynı şekilde düzeltildi (`gtk-4.0` eksik anahtarları eklendi), `gsettings` olay sesleri false yapıldı, `xdg-desktop-portal-gtk` yenilendi. Uygulamaya `startup` sinyalinde tekrar `_disable_gtk_sounds` bağlandı.

### Uygulama sonrası doğrulama — Görev 11
- **İlk açılış / sayfa geçişi:** Lossless `ffv1` Xvfb kaydında yeni açılışta sadece pencere belirme karesi değişti, sonraki 100+ karede ek layout değişimi yok. Profiller↔Pencereler geçişinde crossfade kareleri dışında geçiş sonrası ek zıplama/ölçüm değişimi yok (`MonitorLayoutCanvas._poll_size` timer'ı kaldırıldı, `do_size_allocate` senkron çalışıyor).
- **Güncelleme rozeti:** Duvar kağıdı drift'inde aynı ekran görüntüsünde `btn-profile-update` y koordinatı 571'de sabit kaldı; yalnız x/width değişti, rozet başlık satırına eklendi; alt içerik kaymadı. Güncelleme sonrası rozet kayboldu ve buton eski düğmeye döndü.
- **Temizlik:** Test fixture'ları/süreçleri/`__pycache__` temizlendi; canlı ekran/ayarlara dokunulmadı (yalnız istenen GTK ses ayar dosyaları düzeltildi).

## Görev 12: Kalan tuş sesini (error bell) kapatma + profil değiştirirken pencere kaybolma araştırması (2026-12-30)

### Gereksinimler
- **S1:** Uygulama hiçbir tuşta (Enter, ok tuşları, geri vb.) ses çıkarmamalı. GTK4'te `gtk-error-bell` (varsayılan true) hata zili/ok tuşu sınır sesini yönetiyor; `gtk-enable-event-sounds`/`gtk-enable-input-feedback-sounds` yanında bu da kapatılmalı; ayar dosyası, `apply_theme_settings`, çalışma zamanı ve dotfiles güncellenmeli.
- **D1:** “Duvar kağıdı değiştirip farklı profile tıklayınca uygulama anlık yok oluyor, arka plandaki duvar kağıdı görünüp geri geliyor” sorununun kök nedeni bulunmalı ve düzeltilmeli; kullanıcıya nedeni açıklanmalı.

### Taslak plan / analiz
1. `gtk-error-bell=0` canlı + dotfiles `gtk-4.0/settings.ini`, `apply_theme_settings` (gtk-4.0 için), `_disable_gtk_sounds` property listesine eklenir; `gsettings` ve portal zaten kapatıldı; test.
2. Pencere kaybolması için izole Xvfb fixture'ında tema CSS yenileme + profil seçimi zaman çizelgesi lossless kaydedilir; aday nedenler: (a) `theme_generate` sonrası ThemeController tam CSS provider reload'unun pencere arka planını bir kare kaybetmesi/transparan kalması, (b) profil seçiminde ağır senkron önizleme/rebuild sırasında XWayland yüzeyinin boşalması, (c) başka bir Hyprland/window reload tetikleyicisi. Sonuca göre minimal düzeltme (ör. statik/dinamik CSS provider ayırma veya profile seçiminde yeniden kurulumu azaltma) yapılır ve lossless kayıtla doğrulanır.

## Görev 13: Monitör önizlemesi ilk açılışta küçük kalıp kaydırınca büyüme düzeltmesi (2026-12-30)

### Gereksinim
- **K1:** Profil sayfası açıldığında monitör önizlemesi ilk karede doğru boyutta görünmeli; sayfa kaydırılınca veya sonradan tetiklenen bir layout ile küçükten büyüğe geçmemeli.
- **K2:** Monitör tuvali yüksekliği genişliğe göre `HEIGHT_FOR_WIDTH` ölçümüyle ölçülmeli; ilk ölçümde gerçek genişlik gelmeden `min_height` ile çizilip sonra büyümesi engellenmeli. `do_size_allocate` içinde `set_content_height` çağırma girişimi (önceki Görev 11) yeterli olmadı; natives `do_measure` kullanılacak.

### Plan / son plan
1. `monitor_layout.py`: `do_get_request_mode` → `Gtk.SizeRequestMode.HEIGHT_FOR_WIDTH`; `do_measure` dikey yönde `_desired_height(for_size)` döndürür (genişlik bilinmiyorsa min_height, biliniyorsa stage oranı + pad, min/max clamp). Yatay ölçümde makul min genişlik; auto_height false ise mevcut base davranış. `do_size_allocate` override ve `set_content_height` kaldırılır; `set_state`/layout değişiminde `queue_resize`.
2. Xvfb fixture: ilk açılış / profil değişimi sonrası monitör çizim boyutu sabit; kaydırma piksel değişimi yalnızca scroll kaynaklı olmalı, tuval yüksekliği değişmemeli; `py_compile`, dokümantasyon.

### Araştırma sonucu ve uygulama sonrası doğrulama — Görev 12/13
- **Ses kök nedeni:** GTK4'te `gtk-enable-event-sounds` + `gtk-enable-input-feedback-sounds` yanında üçüncü bir ayar olan **`gtk-error-bell`** (varsayılan `True`) ok tuşu sınırı/boş Enter gibi durumlarda `gtk_widget_error_bell()` zilini çalıyordu. İzole testte varsayılanlar `(True, True, True)` iken `_disable_gtk_sounds()` sonrası `(False, False, False)` oldu; canlı/dotfiles `gtk-4.0/settings.ini` ve `apply_theme_settings` çıktısı `gtk-error-bell=0` içeriyor. `gsettings event-sounds/input-feedback-sounds=false`, `ocean` satırı kaldırıldı, portal yenilendi.
- **Profil önizleme küçük→büyüme:** `do_size_allocate` içinde `set_content_height` ilk ölçümde etkili olmuyordu; tuval `min_height` ile çizilip ilk relayout/scroll sonrası büyüyordu. `do_get_request_mode=HEIGHT_FOR_WIDTH` + `do_measure` ile yükseklik ilk ölçümde genişlikten hesaplanıyor. Xvfb'de ilk açılış ve kaydırma ekran görüntülerinde monitör çizim boyutu aynı kaldı; kaydırma yalnızca içeriği yukarı taşıdı.
- **Profil tıklamasında pencere kaybolması:** Duvar kağıdı değişince `theme_generate` `/tmp/qs_theme.json`u güncelliyor, `ThemeController` tüm CSS sağlayıcısını (opak pencere arka planı dahil) yeniden yüklüyordu; XWayland/compositor altında bu tam yeniden yükleme profil tıklaması/çizimle çakışınca pencere yüzeyi bir kare boş kalabiliyordu. Artık statik kural provider'ı bir kez yükleniyor, yalnız 3 satırlık accent provider (`@define-color`) değişiyor. Xvfb testinde tema rengi `#e0aeae`→`#4ade80` olunca vurgu pikselleri yeni renge döndü, pencere arka planı/statik provider yeniden yüklenmedi.
- **Temizlik:** Tüm testler yalnız Xvfb sanal ekranında yapıldı; fixture'lar/süreçler/`__pycache__` temizlendi, canlı ekrana müdahale edilmedi.

## Görev 14: hypr-settings özgün logo ve marka entegrasyonu (2026-12-30)

### Gereksinimler
- **L1:** hypr-settings için ayrışan, düzgün, modern bir logo hazırlanmalı; Bento monokrom kimliğiyle uyumlu ama tek bakışta tanınır olmalı. Dişli çark klişesi kullanılmamalı.
- **L2:** Uygulama ikonu (koyu yuvarlatılmış kare + H/slider sembolü) masaüstü/launcher için tam boyut setiyle (SVG + 512/256/128/64/48/32 PNG) hazırlanmalı; masaüstü dosyası `Icon=io.github.hyprsettings` kullanmalı.
- **L3:** Sidebar başlığında metin yanında küçük, koyu zeminde net görünen sembolik logo kullanılmalı; daraltılmış modda bozulmamalı.
- **L4:** Logo dosyaları repo içinde (`hypr-settings/assets/logo/`) tutulmalı, `install.sh` ile `~/.local/share/icons/hicolor/...` altına kurulmalı; canlı kurulu kopya da güncellenmeli.
- **L5:** Mevcut işlevler/tasarım bozulmamalı; Xvfb'de sidebar ve launcher simülasyonu ile logo boyutları/okunabilirliği doğrulanmalı; `py_compile` ve dokümantasyon.

### Plan / analiz / son plan
1. Görsel arama: 1024×1024 raster konsept üretilip incelenir; beğenilen yön SVG geometrisine/vektör sürüme ve PNG setine dönüştürülür. Sembol: iki dikey kapsül + yatay slider/köprü (H monogramı), koyu obsidyen Bento karo, ince ışık kenarı, lavanta-cam vurgu.
2. `hypr-settings/assets/logo/`: `hypr-settings.svg` (tam ikon), `hypr-settings-symbolic.svg` (sidebar/tek renk sembol), PNG 512/256/128/64/48/32.
3. `hypr_settings/app.py`: `MainWindow`/uygulama ikonu ve sidebar marka satırına logo görseli; geri dönüş için repo içi ikon yolu.
4. `hypr-settings.desktop` + `install.sh`: `Icon=io.github.hyprsettings`, hicolor kurulumu (scalable SVG + PNG'ler); canlı `~/.local/share/applications/hypr-settings.desktop` ve ikon dizini güncellenir.
5. Xvfb ekran görüntüsüyle sidebar/ikon kontrolü; `py_compile`; README/INSTALL kaydı.

### Son analiz
L1–L5 kapsanıyor; mevcut pencere düzeni/işlevler değişmiyor, yalnız marka görseli ekleniyor. Uygulamaya geçilebilir.

### Uygulama sonrası doğrulama — Görev 14
- **Logo:** Sade, bütünleşik bir H monogramı: iki beyaz dikey çubuk ve ortada onları birleştiren lavanta gradyanlı dört uçlu parıltı (crossbar), koyu Bento squircle karo üzerinde. Yarım çark/switch tasarımı tamamen kaldırıldı; 16–512 px arasında okunaklı. `assets/logo/hypr-settings.svg` (512 viewBox squircle karo + glow/edge + porcelain/lavanta gradyanlar), `hypr-settings-symbolic.svg` (sidebar için şeffaf zeminli sürüm) ve 512/256/128/64/48/32 px PNG seti üretildi.
- **Sidebar:** `app.py` marka satırına repo içi `hypr-settings-symbolic.svg` (30 px, compact modda 24 px) eklendi; Xvfb 1220×860 ekran görüntüsünde logo + başlık/alt başlık düzgün hizalandı, compact sidebar'da logo + menü düğmesi taşmadan göründü. Pencere varsayılan ikonu `io.github.hyprsettings` yapıldı.
- **Kurulum:** `hypr-settings.desktop` `Icon=io.github.hyprsettings`; `install.sh` hicolor `scalable/apps` + 512/256/128/64/48/32 PNG symlink adımları eklendi (`bash -n` geçti). Canlı `~/.local/share/applications/hypr-settings.desktop` ve `~/.local/share/icons/hicolor/...` güncellendi, ikon cache yenilendi.
- **Super+R görünürlüğü:** `qs-core` `Apps::reload` ikon indeksini önbellekte tutup yalnız ilk açılışta tarıyordu; yeni hicolor ikonu Super+R launcher’ında çözülmüyordu. Artık her reload/`apps_refresh` sırasında ikon indeksi `spawn_blocking` ile yeniden taranır; `io.github.hyprsettings` ikonu SVG/PNG olarak çözülür. `cargo build --release` + `~/.local/bin/qs-core` güncellendi, sistem servisi yenilendi; tam `cargo test --release` 66/66 geçti.
- **Test:** `py_compile` geçti, `check_popup_lock.py` 76/76; Xvfb fixture ve süreçleri temizlendi, canlı ekrana müdahale edilmedi.

### Logo revizyonu (2026-12-30)
- Kullanıcı geri bildirimiyle yarım çark + switch konsepti tamamen bırakıldı; sade ve bütünleşik yeni marka: iki beyaz dikey çubuk (H) ve ortada lavanta gradyanlı yumuşak dört uçlu parıltı (crossbar). Koyu Bento squircle karo, hafif iç ışıma/edge korundu.
- `hypr-settings.svg` ve `hypr-settings-symbolic.svg` ile 512/256/128/64/48/32 PNG'ler yenilendi; sidebar/desktop/launcher aynı dosya yolunu kullandığı için otomatik güncellenir, hicolor cache yenilendi.
