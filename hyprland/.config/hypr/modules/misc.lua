----------------
----  MISC  ----
----------------

-- Uygulamalar Wayland'i ve Intel Arc VA-API'yi mümkün olduğunca yerel kullansın.
-- (UWSM env dosyasına dokunmadan, Hyprland'in başlattığı süreçlere uygulanır.)
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
-- Native Wayland keskin çizim: XWayland ölçeklemesi yerine Qt/Electron kendi
-- Wayland fractional scale'ini kullansın (eDP-1 1.25 -> 1536x960).
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("GDK_BACKEND", "wayland,x11")
hl.env("LIBVA_DRIVER_NAME", "iHD")
hl.env("MOZ_ENABLE_WAYLAND", "1")

hl.config({
    misc = {
        force_default_wallpaper = 0,    -- Set to 0 or 1 to disable the anime mascot wallpapers
        disable_hyprland_logo   =  true, -- If true disables the random hyprland logo / anime girl background. :(
        animate_manual_resizes = false, -- true: resize sırasında her frame GPU yükü, kapatıldı
        vrr = 0,                        -- HDMI tak-çıkar sırasında VRR kaynaklı titremeleri önle
    },
    -- Hyprland 0.57.2'de VFR anahtarı debug.vfr (varsayılan zaten true).
    debug = {
        vfr = true,
    },
})