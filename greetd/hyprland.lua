-- ============================================================
-- Greetd greeter Hyprland yapılandırması
-- Klasik .conf karşılığı:
--   monitor = eDP-1, 1920x1200@60, 0x0, 1.25
--   monitor = , preferred, auto, 1
-- ============================================================

hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

hl.monitor({
    output   = "eDP-1",
    mode     = "1920x1200@60",
    position = "0x0",
    scale    = "1.25",
})

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "1.0",
})

hl.config({
    general = {
        gaps_in = 0,
        gaps_out = 0,
        border_size = 0,
    },
    decoration = {
        rounding = 0,
        blur = { enabled = false },
        shadow = { enabled = false },
    },
    xwayland = {
        force_zero_scaling = true,
    },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        vrr = 0,
    },
    debug = {
        vfr = true,
    },
})

hl.on("hyprland.start", function()
    hl.exec_cmd("/usr/bin/quickshell -p /etc/greetd/greeter/shell.qml")
end)
