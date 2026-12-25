---------------------
---- MY PROGRAMS ----
---------------------

local terminal    = "kitty"
local fileManager = "thunar"
local browser = "zen-browser"


---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER"

-- ==========================================
-- APP KEYBINDINGS
-- ==========================================
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd(browser))
hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + C", hl.dsp.window.close())
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("qs ipc call shell popup power"))
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd("qs ipc call shell toggleLauncher"))
hl.bind(mainMod .. " + W", hl.dsp.exec_cmd("qs ipc call shell toggleWallpaper"))
hl.bind(mainMod .. " + P", hl.dsp.exec_cmd("qs ipc call shell toggleClipboard"))
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("qs ipc call shell toggleIsland"))
hl.bind(mainMod .. " + X", hl.dsp.exec_cmd("qs ipc call shell toggleControlCenter"))
hl.bind(mainMod .. " + N", hl.dsp.exec_cmd("qs ipc call shell toggleNotifications"))
hl.bind(mainMod .. " + Escape", hl.dsp.exec_cmd("/home/mert/.config/quickshell/lockscreen/lock.sh"))
-- ==========================================
-- EKRAN GÖRÜNTÜSÜ (grim + slurp + satty)
-- ==========================================
hl.bind("Print",               hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/screenshot.sh region"))
hl.bind(mainMod .. " + Print", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/screenshot.sh full"))
hl.bind("SHIFT + Print",       hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/screenshot.sh window"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("PATH=$HOME/.local/bin:$PATH quickshell -p $HOME/.config/quickshell/HyprQuickFrame/shell.qml"))
-- ==========================================
-- PENCERE ODAĞI (FOCUS) DEĞİŞTİRME
-- ==========================================

-- Yön Tuşları ile Odaklanma
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Vim yön tuşları ile Odaklanma (H/J/K/L)
hl.bind(mainMod .. " + H", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + J", hl.dsp.focus({ direction = "down" }))
hl.bind(mainMod .. " + K", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + L", hl.dsp.focus({ direction = "right" }))

-- ==========================================
-- PENCERELERİ TAŞIMA (MOVE)
-- ==========================================

-- Yön Tuşları ile Taşıma
hl.bind(mainMod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
hl.bind(mainMod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }))
hl.bind(mainMod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }))

-- Vim yön tuşları ile Taşıma (SHIFT + H/J/K/L)
hl.bind(mainMod .. " + SHIFT + H", hl.dsp.window.move({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + J", hl.dsp.window.move({ direction = "down" }))
hl.bind(mainMod .. " + SHIFT + K", hl.dsp.window.move({ direction = "up" }))
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.window.move({ direction = "right" }))



-- ==========================================
-- PENCERELERİ BOYUTLANDIRMA (RESIZE)
-- ==========================================

-- Klavye ile Boyutlandırma (SUPER + ALT + HJKL)
hl.bind(mainMod .. " + ALT + L", hl.dsp.window.resize({ x = 30, y = 0, relative = true }),  { repeating = true })
hl.bind(mainMod .. " + ALT + H", hl.dsp.window.resize({ x = -30, y = 0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + ALT + K", hl.dsp.window.resize({ x = 0, y = -30, relative = true }), { repeating = true })
hl.bind(mainMod .. " + ALT + J", hl.dsp.window.resize({ x = 0, y = 30, relative = true }),  { repeating = true })
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({"0"}))

-- ==========================================
-- FARE İLE PENCERE YÖNETİMİ
-- ==========================================

-- SUPER + Sol Tık ile Taşıma (Drag)
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
-- Orijinal dosyandaki SUPER + SHIFT + Sağ Tık ile Boyutlandırma (Resize)
hl.bind(mainMod .. " + SHIFT + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- ==========================================
-- FONKSİYON, SES VE MEDYA TUŞLARI
-- ==========================================

-- PipeWire (wpctl) ile Ses Kontrolleri
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"),    { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),    { locked = true, repeating = true })
-- F1: PipeWire mute + ThinkPad ALSA Master/LED senkronu (tek sefer)
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("$HOME/.local/bin/qs-core ctl audio_mute_toggle"), { locked = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true, repeating = true })

-- Medya tuşları (Bluetooth AVRCP / klavye)
-- media-ctl: çalan oynatıcıyı seçer; arka plandaki duraklatılmış YouTube
-- sekmesi yerine o an çalan uygulamayı (öncelikle ytm_rs) hedefler.
hl.bind("XF86AudioPlay",        hl.dsp.exec_cmd("$HOME/.local/bin/media-ctl play-pause"), { locked = true })
hl.bind("XF86AudioPause",       hl.dsp.exec_cmd("$HOME/.local/bin/media-ctl play-pause"), { locked = true })
hl.bind("XF86AudioNext",        hl.dsp.exec_cmd("$HOME/.local/bin/media-ctl next"),       { locked = true })
hl.bind("XF86AudioPrev",        hl.dsp.exec_cmd("$HOME/.local/bin/media-ctl previous"),   { locked = true })
hl.bind("XF86AudioStop",        hl.dsp.exec_cmd("$HOME/.local/bin/media-ctl stop"),       { locked = true })
hl.bind("XF86AudioForward",     hl.dsp.exec_cmd("$HOME/.local/bin/media-ctl position 5+"), { locked = true, repeating = true })
hl.bind("XF86AudioRewind",      hl.dsp.exec_cmd("$HOME/.local/bin/media-ctl position 5-"), { locked = true, repeating = true })

--Parlaklık Kontrolü
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("$HOME/.local/bin/qs-core ctl brightness_step 5"),  { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("$HOME/.local/bin/qs-core ctl brightness_step -5"), { locked = true, repeating = true })

-- MSI Harici Monitör Parlaklık Kontrolü
hl.bind(mainMod .. " + F6", hl.dsp.exec_cmd("ddcutil setvcp 10 + 5"), { locked = true, repeating = true })
hl.bind(mainMod .. " + F5", hl.dsp.exec_cmd("ddcutil setvcp 10 - 5"), { locked = true, repeating = true })


-- ==========================================
-- ÇALIŞMA ALANLARI (WORKSPACES)
-- ==========================================

-- SUPER + CTRL + Sağ/Sol ok ile çalışma alanlarında gezinme (Yeni alan oluşturur/geçiş yapar)
hl.bind(mainMod .. " + CTRL + right", hl.dsp.focus({ workspace = "r+1" }))
hl.bind(mainMod .. " + CTRL + left",  hl.dsp.focus({ workspace = "r-1" }))

-- Ekstra: SUPER + 1,2,3.. ile direkt numaralı çalışma alanına gitme (Sıfırdan yaratmak için çok kullanışlıdır)
for i = 1, 10 do
    local key = i % 10 -- 10. alanı '0' tuşuna atar
    -- O alana git
    hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i}))
    -- Aktif pencereyi o alana fırlat (SUPER + SHIFT + 1,2,3..)
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

-- UYKU MODU
-- Kilit ekranındayken ESC'ye basınca monitörleri kapat
-- Laptop kapağını kapatınca uyku moduna geç
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd("qs ipc call layout next"))
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("systemctl suspend"))
