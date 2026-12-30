-------------------
---- AUTOSTART ----
-------------------
hl.on("hyprland.start", function ()
    -- DBus session bus'un calistigindan emin ol (MPRIS icin sart)
    hl.exec_cmd("bash -c 'if [ ! -S \"$XDG_RUNTIME_DIR/bus\" ]; then dbus-daemon --session --address=unix:path=\"$XDG_RUNTIME_DIR/bus\" --fork; fi'")



    -- DBus/portal ve uygulamalar aynı Wayland/VA-API ortamını görsün
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP DBUS_SESSION_BUS_ADDRESS ELECTRON_OZONE_PLATFORM_HINT QT_QPA_PLATFORM QT_QPA_PLATFORMTHEME QT_AUTO_SCREEN_SCALE_FACTOR QT_WAYLAND_DISABLE_WINDOWDECORATION GDK_BACKEND LIBVA_DRIVER_NAME MOZ_ENABLE_WAYLAND")

    -- XWayland uygulamaları 1.25 ölçekli eDP-1'de bulanıklaşmasın:
    -- force_zero_scaling + Xft.dpi: 120 (96 * 1.25).
    hl.exec_cmd("bash -c 'command -v xrdb >/dev/null 2>&1 && xrdb -merge <<< \"Xft.dpi: 120\" || true'")

    -- Polkit ajani: noctalia kaldirildiginda GUI yetki pencereleri (paket kurma vb.) icin sart.
    -- Not: pgrep -f eski haliyle kendi `bash -c ...polkit-gnome-authentication-agent-1`
    -- komut satirini eslestiriyordu (self-match); desen cmdline basina sabitlendi.
    hl.exec_cmd("bash -c 'P=/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1; if ! pgrep -f \"^$P\" >/dev/null 2>&1 && [ -x \"$P\" ]; then \"$P\" >/dev/null 2>&1 & fi'")

    -- qs-core ve quickshell'i systemd user servisleri üzerinden başlat.
    -- Her ikisi de Restart=on-failure ile tanımlıdır; çökme/hotplug sonrası
    -- systemd otomatik ayağa kaldırır. (Eski çift başlatma bash komutu kaldırıldı.)
    hl.exec_cmd("systemctl --user start qs-core")
    hl.exec_cmd("systemctl --user start quickshell")

    -- USB bellekleri otomatik bagla (udiskie kuruluysa)
    hl.exec_cmd("bash -c 'command -v udiskie >/dev/null && (pgrep -x udiskie >/dev/null || udiskie --automount --notify >/dev/null 2>&1 &)'")

    -- Duvar kağıdı ve pano watcher'ları: yeniden başlatmada çift süreç açma.
    -- Not: pgrep -f kullanmak yerine yalnızca wl-paste süreçlerinin komut
    -- satırına bak (-x wl-paste); aksi halde başlatan shell'in komut satırı
    -- da eşleşip watcher hiç başlamaz.
    hl.exec_cmd("bash -c 'pgrep -x awww-daemon >/dev/null || awww-daemon >/dev/null 2>&1 &'")
    hl.exec_cmd("bash -c 'pgrep -a -x wl-paste 2>/dev/null | grep -q -- \"--type text --watch cliphist\" || (wl-paste --type text --watch cliphist store >/dev/null 2>&1 &)'")
    hl.exec_cmd("bash -c 'pgrep -a -x wl-paste 2>/dev/null | grep -q -- \"--type image --watch cliphist\" || (wl-paste --type image --watch cliphist store >/dev/null 2>&1 &)'")

end)
