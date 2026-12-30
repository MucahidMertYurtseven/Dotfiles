---------------------
---- MY PROGRAMS ----
---------------------

local terminal    = "kitty"
local fileManager = "thunar"
local browser     = "zen-browser"

---------------------
---- KEYBINDINGS ----
---------------------
-- Temel kısayollar saf VERİ tablosudur; qs-core'un ürettiği
-- `user_overrides.lua` içindeki binds.add / binds.override / binds.disable
-- kayıtları bu tabloyla birleştirilip uygulanır. Dosyaya regex ile yazılmaz.

local mainMod = "SUPER"

local base = {
    -- ==========================================
    -- APP KEYBINDINGS
    -- ==========================================
    { keys = mainMod .. " + B", type = "exec", cmd = browser },
    { keys = mainMod .. " + Q", type = "exec", cmd = terminal },
    { keys = mainMod .. " + C", type = "close" },
    { keys = mainMod .. " + M", type = "exec", cmd = "qs ipc call shell popup power" },
    { keys = mainMod .. " + E", type = "exec", cmd = fileManager },
    { keys = mainMod .. " + V", type = "float", args = { action = "toggle" } },
    { keys = mainMod .. " + R", type = "exec", cmd = "qs ipc call shell toggleLauncher" },
    { keys = mainMod .. " + A", type = "exec", cmd = "qs ipc call shell toggleAppSwitcher" },
    { keys = "ALT + TAB", type = "exec", cmd = "qs ipc call shell focusPreviousApp" },
    { keys = mainMod .. " + W", type = "exec", cmd = "qs ipc call shell toggleWallpaper" },
    { keys = mainMod .. " + P", type = "exec", cmd = "qs ipc call shell toggleClipboard" },
    { keys = mainMod .. " + D", type = "exec", cmd = "qs ipc call shell toggleIsland" },
    { keys = mainMod .. " + X", type = "exec", cmd = "qs ipc call shell toggleControlCenter" },
    { keys = mainMod .. " + N", type = "exec", cmd = "qs ipc call shell toggleNotifications" },
    { keys = mainMod .. " + Escape", type = "exec", cmd = "$HOME/.config/quickshell/lockscreen/lock.sh" },

    -- ==========================================
    -- EKRAN GÖRÜNTÜSÜ (grim + slurp + satty)
    -- ==========================================
    { keys = "Print",               type = "exec", cmd = "$HOME/.config/hypr/scripts/screenshot.sh region" },
    { keys = mainMod .. " + Print", type = "exec", cmd = "$HOME/.config/hypr/scripts/screenshot.sh full" },
    { keys = "SHIFT + Print",       type = "exec", cmd = "$HOME/.config/hypr/scripts/screenshot.sh window" },
    { keys = mainMod .. " + SHIFT + S", type = "exec", cmd = "PATH=$HOME/.local/bin:$PATH quickshell -p $HOME/.config/quickshell/HyprQuickFrame/shell.qml" },

    -- ==========================================
    -- PENCERE ODAĞI (FOCUS)
    -- ==========================================
    { keys = mainMod .. " + left",  type = "focus", args = { direction = "left" } },
    { keys = mainMod .. " + right", type = "focus", args = { direction = "right" } },
    { keys = mainMod .. " + up",    type = "focus", args = { direction = "up" } },
    { keys = mainMod .. " + down",  type = "focus", args = { direction = "down" } },
    { keys = mainMod .. " + H", type = "focus", args = { direction = "left" } },
    { keys = mainMod .. " + J", type = "focus", args = { direction = "down" } },
    { keys = mainMod .. " + K", type = "focus", args = { direction = "up" } },
    { keys = mainMod .. " + L", type = "focus", args = { direction = "right" } },

    -- ==========================================
    -- PENCERELERİ TAŞIMA (MOVE)
    -- ==========================================
    { keys = mainMod .. " + SHIFT + left",  type = "move", args = { direction = "left" } },
    { keys = mainMod .. " + SHIFT + right", type = "move", args = { direction = "right" } },
    { keys = mainMod .. " + SHIFT + up",    type = "move", args = { direction = "up" } },
    { keys = mainMod .. " + SHIFT + down",  type = "move", args = { direction = "down" } },
    { keys = mainMod .. " + SHIFT + H", type = "move", args = { direction = "left" } },
    { keys = mainMod .. " + SHIFT + J", type = "move", args = { direction = "down" } },
    { keys = mainMod .. " + SHIFT + K", type = "move", args = { direction = "up" } },
    { keys = mainMod .. " + SHIFT + L", type = "move", args = { direction = "right" } },

    -- ==========================================
    -- PENCERELERİ BOYUTLANDIRMA (RESIZE)
    -- ==========================================
    { keys = mainMod .. " + ALT + L", type = "resize", args = { x = 30, y = 0, relative = true },  opts = { repeating = true } },
    { keys = mainMod .. " + ALT + H", type = "resize", args = { x = -30, y = 0, relative = true }, opts = { repeating = true } },
    { keys = mainMod .. " + ALT + K", type = "resize", args = { x = 0, y = -30, relative = true }, opts = { repeating = true } },
    { keys = mainMod .. " + ALT + J", type = "resize", args = { x = 0, y = 30, relative = true },  opts = { repeating = true } },
    { keys = mainMod .. " + F", type = "fullscreen", args = { "0" } },

    -- ==========================================
    -- FARE İLE PENCERE YÖNETİMİ
    -- ==========================================
    { keys = mainMod .. " + mouse:272", type = "drag", opts = { mouse = true } },
    { keys = mainMod .. " + SHIFT + mouse:273", type = "resize_mouse", opts = { mouse = true } },

    -- ==========================================
    -- FONKSİYON, SES VE MEDYA TUŞLARI
    -- ==========================================
    { keys = "XF86AudioRaiseVolume", type = "exec", cmd = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+", opts = { locked = true, repeating = true } },
    { keys = "XF86AudioLowerVolume", type = "exec", cmd = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", opts = { locked = true, repeating = true } },
    { keys = "XF86AudioMute",        type = "exec", cmd = "$HOME/.local/bin/qs-core ctl audio_mute_toggle", opts = { locked = true } },
    { keys = "XF86AudioMicMute",     type = "exec", cmd = "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", opts = { locked = true, repeating = true } },
    { keys = "XF86AudioPlay",        type = "exec", cmd = "$HOME/.config/hypr/scripts/media-key.sh play-pause", opts = { locked = true } },
    { keys = "XF86AudioPause",       type = "exec", cmd = "$HOME/.config/hypr/scripts/media-key.sh play-pause", opts = { locked = true } },
    { keys = "XF86AudioNext",        type = "exec", cmd = "$HOME/.config/hypr/scripts/media-key.sh next", opts = { locked = true } },
    { keys = "XF86AudioPrev",        type = "exec", cmd = "$HOME/.config/hypr/scripts/media-key.sh previous", opts = { locked = true } },
    { keys = "XF86AudioStop",        type = "exec", cmd = "$HOME/.config/hypr/scripts/media-key.sh stop", opts = { locked = true } },
    { keys = "XF86AudioForward",     type = "exec", cmd = "$HOME/.config/hypr/scripts/media-key.sh position 5+", opts = { locked = true, repeating = true } },
    { keys = "XF86AudioRewind",      type = "exec", cmd = "$HOME/.config/hypr/scripts/media-key.sh position 5-", opts = { locked = true, repeating = true } },
    { keys = "XF86MonBrightnessUp",   type = "exec", cmd = "$HOME/.local/bin/qs-core ctl brightness_step 5", opts = { locked = true, repeating = true } },
    { keys = "XF86MonBrightnessDown", type = "exec", cmd = "$HOME/.local/bin/qs-core ctl brightness_step -5", opts = { locked = true, repeating = true } },
    { keys = mainMod .. " + F6", type = "exec", cmd = "ddcutil setvcp 10 + 5", opts = { locked = true, repeating = true } },
    { keys = mainMod .. " + F5", type = "exec", cmd = "ddcutil setvcp 10 - 5", opts = { locked = true, repeating = true } },

    -- ==========================================
    -- ÇALIŞMA ALANLARI (WORKSPACES)
    -- ==========================================
    { keys = mainMod .. " + CTRL + right", type = "focus", args = { workspace = "r+1" } },
    { keys = mainMod .. " + CTRL + left",  type = "focus", args = { workspace = "r-1" } },

    -- UYKU MODU
    { keys = mainMod .. " + SPACE", type = "exec", cmd = "qs ipc call layout next" },
    { keys = "switch:on:Lid Switch", type = "exec", cmd = "systemctl suspend" },
}

for i = 1, 10 do
    local key = i % 10 -- 10. alanı '0' tuşuna atar
    base[#base + 1] = { keys = mainMod .. " + " .. key, type = "focus", args = { workspace = i } }
    base[#base + 1] = { keys = mainMod .. " + SHIFT + " .. key, type = "move", args = { workspace = i } }
end

-- Opsiyonel kullanıcı override'larını yükle (qs-core üretir; yoksa/bozuksa sessizce boş)
local function load_overrides()
    local cfg = os.getenv("XDG_CONFIG_HOME")
    if not cfg or cfg == "" then
        cfg = (os.getenv("HOME") or "") .. "/.config"
    end
    local ok, res = pcall(dofile, cfg .. "/hypr/modules/user_overrides.lua")
    if ok and type(res) == "table" then return res end
    return {}
end

local function norm(k)
    return (tostring(k):gsub("%s+", ""):lower())
end

local function apply(b)
    if type(b) ~= "table" or type(b.keys) ~= "string" or b.keys == "" then return end
    local dsp = nil
    local t = b.type
    if t == "exec" then
        if type(b.cmd) ~= "string" or b.cmd == "" then return end
        dsp = hl.dsp.exec_cmd(b.cmd)
    elseif t == "close" then dsp = hl.dsp.window.close()
    elseif t == "float" then dsp = hl.dsp.window.float(b.args or { action = "toggle" })
    elseif t == "fullscreen" then dsp = hl.dsp.window.fullscreen(b.args or { "0" })
    elseif t == "focus" then dsp = hl.dsp.focus(b.args or {})
    elseif t == "move" then dsp = hl.dsp.window.move(b.args or {})
    elseif t == "resize" then dsp = hl.dsp.window.resize(b.args or {})
    elseif t == "drag" then dsp = hl.dsp.window.drag()
    elseif t == "resize_mouse" then dsp = hl.dsp.window.resize()
    end
    if dsp == nil then return end
    hl.bind(b.keys, dsp, b.opts)
end

local ov = load_overrides()
local binds_ov = type(ov.binds) == "table" and ov.binds or {}

local merged = {}
local order = {}
local in_base = {}
for _, b in ipairs(base) do
    local k = norm(b.keys)
    if not in_base[k] then order[#order + 1] = k end
    in_base[k] = true
    merged[k] = b
end

-- 1) kapat
for _, k in ipairs(binds_ov.disable or {}) do
    merged[norm(k)] = nil
end
-- Var olan bir anahtarı ezerken temel kaydın kanonik tuş yazımını koru
-- ("SUPER+Q" yerine "SUPER + Q"); eklenenlerin kendi yazımı kullanılır.
local function with_canonical_keys(k, b)
    if merged[k] and in_base[k] then
        local copy = {}
        for kk, vv in pairs(b) do copy[kk] = vv end
        copy.keys = merged[k].keys
        return copy
    end
    return b
end
-- 2) ez (yoksa ekler)
for _, b in ipairs(binds_ov.override or {}) do
    if type(b) == "table" and type(b.keys) == "string" and b.keys ~= "" then
        local k = norm(b.keys)
        merged[k] = with_canonical_keys(k, b)
    end
end
-- 3) ekle
local extra = {}
for _, b in ipairs(binds_ov.add or {}) do
    if type(b) == "table" and type(b.keys) == "string" and b.keys ~= "" then
        local k = norm(b.keys)
        if not merged[k] then extra[#extra + 1] = k end
        merged[k] = with_canonical_keys(k, b)
    end
end

for _, k in ipairs(order) do
    if merged[k] then apply(merged[k]) end
end
table.sort(extra)
for _, k in ipairs(extra) do
    if merged[k] then apply(merged[k]) end
end
