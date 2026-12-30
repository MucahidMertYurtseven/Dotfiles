hl.config({
    general = {
        layout = "dwindle",
    },
    dwindle = {
        preserve_split = true, -- You probably want this
    },
    -- master ve scrolling blokları kaldırıldı: layout = "dwindle" sabit.
    -- Başka bir layout'a geçmek istersen buraya master/scrolling bloklarını ekle.
    -- Bkz: https://wiki.hypr.land/Configuring/Layouts/
})

-- qs-core user_overrides.lua -> window.preserve_split (yoksa varsayılan true)
local function load_override()
    local cfg = os.getenv("XDG_CONFIG_HOME")
    if not cfg or cfg == "" then
        cfg = (os.getenv("HOME") or "") .. "/.config"
    end
    local ok, res = pcall(dofile, cfg .. "/hypr/modules/user_overrides.lua")
    if ok and type(res) == "table" then return res end
    return {}
end

local ov = load_override()
local ps = ov.window and ov.window.preserve_split
if type(ps) == "boolean" then
    hl.config({ dwindle = { preserve_split = ps } })
end
