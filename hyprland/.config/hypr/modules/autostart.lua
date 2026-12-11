-------------------
---- AUTOSTART ----
-------------------
hl.on("hyprland.start", function ()
    -- DBus session bus'un calistigindan emin ol (MPRIS icin sart)
    hl.exec_cmd("bash -c 'if [ ! -S /run/user/1000/bus ]; then dbus-daemon --session --address=unix:path=/run/user/1000/bus --fork; fi'")



    -- DBus/portal ve uygulamalar aynı Wayland/VA-API ortamını görsün
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP DBUS_SESSION_BUS_ADDRESS ELECTRON_OZONE_PLATFORM_HINT QT_QPA_PLATFORM QT_QPA_PLATFORMTHEME GDK_BACKEND LIBVA_DRIVER_NAME MOZ_ENABLE_WAYLAND")

    -- Polkit ajani: noctalia kaldirildiginda GUI yetki pencereleri (paket kurma vb.) icin sart
    hl.exec_cmd("bash -c 'pgrep -f polkit-gnome-authentication-agent-1 >/dev/null || /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 >/dev/null 2>&1 &'")

    -- qs-core'u quickshell'den once baslat; soket hazir olunca quickshell'i ac
    hl.exec_cmd("systemctl --user start qs-core")
    hl.exec_cmd("bash -c 'for i in $(seq 1 40); do [ -S \"$XDG_RUNTIME_DIR/qs-core.sock\" ] && break; sleep 0.1; done; cp ~/.config/quickshell/bar/Theme.qml.next ~/.config/quickshell/bar/Theme.qml 2>/dev/null; QT_QPA_PLATFORMTHEME= quickshell'")

    -- USB bellekleri otomatik bagla (udiskie kuruluysa)
    hl.exec_cmd("bash -c 'command -v udiskie >/dev/null && (pgrep -x udiskie >/dev/null || udiskie --automount --notify >/dev/null 2>&1 &)'")

    hl.exec_cmd("awww-daemon")
    hl.exec_cmd("wl-paste --type text --watch cliphist store &")
    hl.exec_cmd("wl-paste --type image --watch cliphist store &")

end)
