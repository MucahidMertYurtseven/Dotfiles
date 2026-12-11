-------------------
---- AUTOSTART ----
-------------------
hl.on("hyprland.start", function ()
    -- DBus session bus'un calistigindan emin ol (MPRIS icin sart)
    hl.exec_cmd("bash -c 'if [ ! -S /run/user/1000/bus ]; then dbus-daemon --session --address=unix:path=/run/user/1000/bus --fork; fi'")



    -- Live tema JSON'unu boot'ta hazir et (poller ilk saniyede renkleri alir)
    hl.exec_cmd("python3 ~/.config/quickshell/scripts/generate_theme.py --auto --live 2>/dev/null")

    -- DBus env'ini quickshell'den once guncelle ki MPRIS calissin
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP DBUS_SESSION_BUS_ADDRESS")

    -- Polkit ajani: noctalia kaldirildiginda GUI yetki pencereleri (paket kurma vb.) icin sart
    hl.exec_cmd("bash -c 'pgrep -f polkit-gnome-authentication-agent-1 >/dev/null || /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 >/dev/null 2>&1 &'")

    -- Theme.qml.next varsa kopyala, quickshell'i baslat
    hl.exec_cmd("cp ~/.config/quickshell/bar/Theme.qml.next ~/.config/quickshell/bar/Theme.qml 2>/dev/null; QT_QPA_PLATFORMTHEME= quickshell")

    -- Popup dışına tıklamayı dinleyen küçük yardımcı (gerçek tıklamayı yutmaz)
    hl.exec_cmd("systemctl --user stop quickshell-clickwatch 2>/dev/null; systemd-run --user --unit=quickshell-clickwatch --collect --service-type=simple --property=Restart=on-failure /usr/bin/python3 \"$HOME/.config/quickshell/scripts/click_outside.py\" >/dev/null 2>&1")

    -- USB bellekleri otomatik bagla (udiskie kuruluysa)
    hl.exec_cmd("bash -c 'command -v udiskie >/dev/null && (pgrep -x udiskie >/dev/null || udiskie --automount --notify >/dev/null 2>&1 &)'")

    hl.exec_cmd("awww-daemon")
    hl.exec_cmd("wl-paste --type text --watch cliphist store &")
    hl.exec_cmd("wl-paste --type image --watch cliphist store &")

    -- Mouse aktifken touchpadi devre disi birak (dongle takili ama mouse kapaliyken touchpad calissin)
    -- Sürekli 2 sn döngüsü kaldırıldı; udev kuralı (99-touchpad-mouse.rules)
    -- fare takılınca/çıkınca tetikler. Başlangıçta bir kez senkronize et.
    hl.exec_cmd("bash -c '~/.config/hypr/scripts/toggle-touchpad.sh'")
end)
