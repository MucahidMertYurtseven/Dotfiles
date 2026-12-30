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

-- qs-core user_overrides.lua -> theme.cursor_theme / cursor_size (yeni oturumlar için env)
local function load_theme_overrides()
    local cfg = os.getenv("XDG_CONFIG_HOME")
    if not cfg or cfg == "" then
        cfg = (os.getenv("HOME") or "") .. "/.config"
    end
    local ok, res = pcall(dofile, cfg .. "/hypr/modules/user_overrides.lua")
    if ok and type(res) == "table" and type(res.theme) == "table" then return res.theme end
    return {}
end
local tov = load_theme_overrides()
if type(tov.cursor_theme) == "string" and tov.cursor_theme ~= "" then
    hl.env("XCURSOR_THEME", tov.cursor_theme)
    hl.env("HYPRCURSOR_THEME", tov.cursor_theme)
end
if type(tov.cursor_size) == "number" then
    hl.env("XCURSOR_SIZE", tostring(tov.cursor_size))
    hl.env("HYPRCURSOR_SIZE", tostring(tov.cursor_size))
end

-- qs-core user_overrides.lua -> display.vrr (yoksa güvenli varsayılan 0)
local function load_display_vrr()
    local cfg = os.getenv("XDG_CONFIG_HOME")
    if not cfg or cfg == "" then
        cfg = (os.getenv("HOME") or "") .. "/.config"
    end
    local ok, res = pcall(dofile, cfg .. "/hypr/modules/user_overrides.lua")
    if ok and type(res) == "table" and type(res.display) == "table" then
        local v = res.display.vrr
        if type(v) == "number" then return v end
    end
    return 0
end

hl.config({
    misc = {
        force_default_wallpaper = 0,    -- Set to 0 or 1 to disable the anime mascot wallpapers
        disable_hyprland_logo   =  true, -- If true disables the random hyprland logo / anime girl background. :(
        animate_manual_resizes = false, -- true: resize sırasında her frame GPU yükü, kapatıldı
        vrr = load_display_vrr(),       -- Ekranlar sekmesinden yönetilir (varsayılan 0: titreme koruması)
    },
    -- Hyprland 0.57.2'de VFR anahtarı debug.vfr (varsayılan zaten true).
    debug = {
        vfr = true,
    },
})