------------------
---- MONITORS ----
------------------
-- Tek kaynak: monitör yerleşimi, workspace atamaları ve (opsiyonel) priz/batarya
-- yenileme hızı kuralı burada uygulanır. Makineye özel farklar yalnızca saf VERİ
-- olarak `modules.monitors_local` dosyasından (return { ... }) okunur; o dosya
-- da hl.* çağırmaz, yalnızca bu tabloyu override eder -> çift yazma yarışı yok.

local defaults = {
    internal = {
        output = "eDP-1",
        mode   = "1920x1200@60",
        scale  = "1.25",
        orientation = "horizontal",
    },
    external = {
        output    = "HDMI-A-1",
        mode      = "preferred", -- güç kuralı kapalıysa/varsayılan
        scale     = "1.0",
        orientation = "horizontal",
        power_hz  = false,       -- true ise prizde ac_mode, bataryada battery_mode
        ac_mode   = nil,
        battery_mode = nil,
    },
    layout = {
        dual = {
            external_pos = "0x0",
            internal_pos = "1920x0",
            external_ws  = { first = 1, last = 5, default = 1 },
            internal_ws  = { first = 6, last = 10, default = 6 },
        },
        single = {
            internal_pos = "0x0",
            internal_ws  = { first = 1, last = 10, default = 1 },
        },
    },
    disabled = { "WAYLAND-1" },
    fallback = { output = "", mode = "preferred", position = "auto", scale = "1.0", orientation = "horizontal" },
}

local function deepcopy(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = type(v) == "table" and deepcopy(v) or v
    end
    return out
end

local function merge(dst, src)
    for k, v in pairs(src or {}) do
        if type(v) == "table" and type(dst[k]) == "table" then
            merge(dst[k], v)
        else
            dst[k] = v
        end
    end
    return dst
end

local cfg = deepcopy(defaults)
-- Opsiyonel makineye özel veri (yoksa/bozuksa varsayılanlarla devam)
local ok, local_cfg = pcall(require, "modules.monitors_local")
if ok and type(local_cfg) == "table" then
    merge(cfg, local_cfg)
end

-- AC (priz) durumu: sysfs'ten okunur; test için HYPR_POWER_AC_FILE ile ezilebilir.
local function ac_online()
    local path = os.getenv("HYPR_POWER_AC_FILE")
    local candidates = path and { path } or {
        "/sys/class/power_supply/AC/online",
        "/sys/class/power_supply/ACAD/online",
        "/sys/class/power_supply/ADP1/online",
    }
    for _, p in ipairs(candidates) do
        local f = io.open(p, "r")
        if f then
            local v = f:read("*l")
            f:close()
            if v == "1" then return true end
            if v == "0" then return false end
        end
    end
    return nil -- bilinmiyor: özel mod uygulanmaz, 'preferred' kalır
end

local function mode_available(mon, wanted)
    -- available_modes tablosu varsa (dizgi ya da tablo öğeleri) aranır;
    -- yoksa tablo sağlayıcısı tarafından bilinmiyor kabul edilir.
    local modes = mon and mon.available_modes
    if type(modes) ~= "table" then return true end
    if #modes == 0 then return true end
    local w, h, hz = tostring(wanted):match("^(%d+)x(%d+)@([%d%.]+)")
    if not w then return true end
    for _, m in ipairs(modes) do
        local s = type(m) == "string" and m or nil
        if not s and type(m) == "table" then
            local mw = m.width or m.w
            local mh = m.height or m.h
            local mr = m.refresh or m.refreshRate or m.hz or m.rate
            if mw and mh and mr then
                s = string.format("%sx%s@%s", tostring(mw), tostring(mh), tostring(mr))
            end
        end
        if s then
            local mw, mh, mhz = s:match("^(%d+)x(%d+)@([%d%.]+)")
            if mw and tonumber(mw) == tonumber(w) and tonumber(mh) == tonumber(h)
                and math.abs((tonumber(mhz) or 0) - (tonumber(hz) or 0)) < 0.6 then
                return true
            end
        end
    end
    return false
end

local function pick_external_mode(mon)
    local ext = cfg.external
    if not ext.power_hz then
        return ext.mode or "preferred"
    end
    local ac = ac_online()
    local wanted = nil
    if ac == true then wanted = ext.ac_mode
    elseif ac == false then wanted = ext.battery_mode end
    if wanted and mode_available(mon, wanted) then
        return wanted
    end
    return ext.mode or "preferred"
end

local function add_workspace_rules(ws, monitor)
    if not ws or not ws.first then return end
    for i = ws.first, ws.last do
        hl.workspace_rule({
            workspace  = tostring(i),
            monitor    = monitor,
            persistent = true,
            default    = (i == ws.default) or nil,
        })
    end
end

local function lookup_monitor(name)
    if type(hl.get_monitors) ~= "function" then return nil end
    local okm, mons = pcall(hl.get_monitors)
    if not okm or type(mons) ~= "table" then return nil end
    for _, m in ipairs(mons) do
        if m.name == name then return m end
    end
    return nil
end

local function transform_for(orientation)
    if orientation == "vertical" then return 1 end
    return 0
end

local function apply()
    local ext_out = cfg.external.output
    local int_out = cfg.internal.output
    local ext_mon = lookup_monitor(ext_out)
    local has_ext = ext_mon ~= nil

    for _, name in ipairs(cfg.disabled or {}) do
        if name ~= ext_out and name ~= int_out then
            hl.monitor({ output = name, disabled = true })
        end
    end

    if has_ext then
        local dual = cfg.layout.dual
        hl.monitor({
            output   = ext_out,
            mode     = pick_external_mode(ext_mon),
            position = dual.external_pos,
            scale    = cfg.external.scale,
            transform = transform_for(cfg.external.orientation),
        })
        hl.monitor({
            output   = int_out,
            mode     = cfg.internal.mode,
            position = dual.internal_pos,
            scale    = cfg.internal.scale,
            transform = transform_for(cfg.internal.orientation),
        })
        add_workspace_rules(dual.external_ws, ext_out)
        add_workspace_rules(dual.internal_ws, int_out)
    else
        local single = cfg.layout.single
        hl.monitor({
            output   = int_out,
            mode     = cfg.internal.mode,
            position = single.internal_pos,
            scale    = cfg.internal.scale,
            transform = transform_for(cfg.internal.orientation),
        })
        add_workspace_rules(single.internal_ws, int_out)
    end

    -- Bilinmeyen harici bağlantılar (DP-1, USB-C dock vb.) için güvenli fallback
    hl.monitor({
        output   = cfg.fallback.output,
        mode     = cfg.fallback.mode,
        position = cfg.fallback.position,
        scale    = cfg.fallback.scale,
        transform = transform_for(cfg.fallback.orientation),
    })
end

-- İlk uygulama + hotplug tepkisi
apply()
hl.on("monitor.added", apply)
hl.on("monitor.removed", apply)

-- Priz/batarya geçişinde HDMI yenileme hızı artık qs-core power.rs'in
-- dinlediği UPower OnBattery sinyaliyle uygulanır (hyprctl keyword monitor;
-- konum/scale çalışan monitörden korunur). Burada timer/polling YOKTUR;
-- ilk açılışta yalnızca tek seferlik sysfs okuması apply() içinde yapılır.
