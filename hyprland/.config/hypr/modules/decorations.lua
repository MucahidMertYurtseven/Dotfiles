local function load_overrides()
    local cfg = os.getenv("XDG_CONFIG_HOME")
    if not cfg or cfg == "" then
        cfg = (os.getenv("HOME") or "") .. "/.config"
    end
    local ok, res = pcall(dofile, cfg .. "/hypr/modules/user_overrides.lua")
    if ok and type(res) == "table" then return res end
    return {}
end

local function hex_to_rgba(hex, default)
    local h = tostring(hex or "")
    if h:sub(1, 1) == "#" then h = h:sub(2) end
    if #h ~= 6 or not h:match("^[0-9a-fA-F]+$") then return default end
    local r = tonumber(h:sub(1, 2), 16)
    local g = tonumber(h:sub(3, 4), 16)
    local b = tonumber(h:sub(5, 6), 16)
    return string.format("rgba(%d,%d,%d,1.0)", r, g, b)
end

-- Palet aktif kenarlık: önce kullanıcı override'ı (auto/özel hex), sonra
-- qs-core'un ürettiği /tmp/qs_theme.json, en son varsayılan.
local function get_active_border(ov)
    local default_color = "rgba(176,166,221,1.0)"
    local custom = ov.theme and ov.theme.active_border or "auto"
    if type(custom) == "string" and custom:match("^#[0-9a-fA-F][0-9a-fA-F]+$") then
        return hex_to_rgba(custom, default_color)
    end
    local f = io.open("/tmp/qs_theme.json", "r")
    if not f then return default_color end
    local content = f:read("*all")
    f:close()
    local active_hex = content:match('"active"%s*:%s*"#([0-9a-fA-F]+)"')
    if active_hex and #active_hex == 6 then
        return hex_to_rgba(active_hex, default_color)
    end
    return default_color
end

local ov = load_overrides()
local w = ov.window or {}
local blur = w.blur or {}
local shadow = w.shadow or {}

-- Dikkat: `x and x or default` boolean false'u yutar; nil kontrolü ayrı yapılır.
local function pick(t, key, default)
    local x = t[key]
    if x == nil then return default end
    return x
end
local function v(key, default) return pick(w, key, default) end
local function bv(key, default) return pick(blur, key, default) end
local function sv(key, default) return pick(shadow, key, default) end

hl.config({
    xwayland = {
        force_zero_scaling = true,
    },
    -- BORDER --
    general = {
        gaps_in = v("gaps_in", 2),
        gaps_out = v("gaps_out", 4),
        border_size = v("border_size", 2),
        col = {
            active_border = get_active_border(ov),
            inactive_border = "rgba(0,0,0,0)"
        }
    },

    -- WINDOW --
    decoration = {
        rounding = v("rounding", 8),
        rounding_power = v("rounding_power", 6),
        active_opacity = v("active_opacity", 1),
        inactive_opacity = v("inactive_opacity", 0.9),

        blur = {
            enabled = bv("enabled", true),
            size = bv("size", 5),
            ignore_opacity = bv("ignore_opacity", true),
            passes = bv("passes", 2),
        },

        shadow = {
            enabled = sv("enabled", true),
            range = sv("range", 7),
            color = sv("color", "0xee0a0a0a"),
        },
    }
})

-- Quickshell yüzeyleri opak (#0A0A0C) çiziliyor; arkalarında blur gerekmiyor.
-- (bar/osd/toast/popup layer blur kuralları kaldırıldı: boşuna GPU/kompozitör yükü)

-- Bezier eğrileri
-- directional_jiggle kaldırıldı (hiçbir yerde kullanılmıyordu)
hl.curve("clean_popin",  { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.0}  } })
hl.curve("easeOutCubic", { type = "bezier", points = { {0.215, 0.61}, {0.355, 1.0} } })
hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1}, {0.32, 1}    } })
hl.curve("almostLinear", { type = "bezier", points = { {0.5, 0.5}, {0.75, 1}   } })
hl.curve("quick",        { type = "bezier", points = { {0.15, 0}, {0.1, 1}     } })

-- Animasyonlar
-- global → tüm alt animasyonlar için temel
hl.animation({ leaf = "global",      enabled = true, speed = 10,  bezier = "default" })
-- border: focus değişiminde tetiklenir, hızlı olsun (5→8)
hl.animation({ leaf = "border",      enabled = true, speed = 8,   bezier = "easeOutCubic" })
-- pencere açma/kapama/taşıma
hl.animation({ leaf = "windows",     enabled = true, speed = 3,   bezier = "easeOutCubic" })
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 3,   bezier = "easeOutCubic", style = "slide" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 3,   bezier = "easeOutCubic", style = "popin 80%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3, bezier = "easeOutCubic" })
-- fade: normalize edildi (1.73/1.46 → 3.0, çok yavaş hissettiriyordu)
hl.animation({ leaf = "fadeIn",      enabled = true, speed = 3.0, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",     enabled = true, speed = 3.0, bezier = "almostLinear" })
hl.animation({ leaf = "fade",        enabled = true, speed = 3,   bezier = "clean_popin" })
-- layer (quickshell bar/popup): layersOut 1.5→3.0 (kapanma lag'ı giderildi)
hl.animation({ leaf = "layers",      enabled = true, speed = 4,   bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",    enabled = true, speed = 4,   bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",   enabled = true, speed = 4,   bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.39, bezier = "almostLinear" })
-- workspace: workspacesIn/Out kaldırıldı (parent ile birebir aynı değerdi, override yapmıyordu)
hl.animation({ leaf = "workspaces",  enabled = true, speed = 3.5, bezier = "easeOutCubic" })
-- zoomFactor: quick→easeOutCubic (quick eğrisi negatif overshoot yapıyordu)
hl.animation({ leaf = "zoomFactor",  enabled = true, speed = 7,   bezier = "easeOutCubic" })
