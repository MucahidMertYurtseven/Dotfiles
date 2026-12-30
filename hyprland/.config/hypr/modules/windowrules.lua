hl.window_rule({
    -- Ignore maximize requests from all apps. You'll probably like this.
    name  = "suppress-maximize-events",
    match = { class = ".*" },

    suppress_event = "maximize",
})

hl.window_rule({
    match = { class = "zen" },
    opacity = "0.99999 override",
})

hl.window_rule({
    -- Fix some dragging issues with XWayland
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },


    no_focus = true,
})

-- Thunar: pasifken de tamamen opak kalsın (inactive_opacity sızmasın)
hl.window_rule({
    name  = "thunar-opaque",
    match = { class = "thunar" },
    opacity = "1.0 override",
    opaque = true,
})

-- qs-core settings.json -> user_overrides.lua içindeki ek pencere kuralları.
-- (Temel 4 kural yukarıda sabittir; kullanıcı kuralları veri olarak eklenir.)
local function load_window_rule_overrides()
    local cfg = os.getenv("XDG_CONFIG_HOME")
    if not cfg or cfg == "" then
        cfg = (os.getenv("HOME") or "") .. "/.config"
    end
    local ok, res = pcall(dofile, cfg .. "/hypr/modules/user_overrides.lua")
    if ok and type(res) == "table" and type(res.window_rules) == "table" then
        for _, rule in ipairs(res.window_rules) do
            if type(rule) == "table" and type(rule.match) == "table" then
                pcall(hl.window_rule, rule)
            end
        end
    end
end
load_window_rule_overrides()
