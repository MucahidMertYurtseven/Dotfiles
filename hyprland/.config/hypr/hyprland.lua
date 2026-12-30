-- monitors.lua ortak çekirdektir; opsiyonel modules.monitors_local (saf veri)
-- içeriden pcall(require) ile okunur, ayrıca require edilmez.
require("modules.monitors")
require("modules.binds")
require("modules.autostart")
require("modules.decorations")
require("modules.input")
require("modules.layout")
require("modules.misc")
require("modules.windowrules")

-- Kullanıcı override'ları (qs-core settings.json + aktif profilden üretir).
-- binds/decorations/monitors kendi okumalarını yapar; burada da pcall ile
-- yüklenir; dosya yoksa/bozuksa varsayılanlarla hatasız devam edilir.
local function load_user_overrides()
    local cfg = os.getenv("XDG_CONFIG_HOME")
    if not cfg or cfg == "" then
        cfg = (os.getenv("HOME") or "") .. "/.config"
    end
    pcall(dofile, cfg .. "/hypr/modules/user_overrides.lua")
end
load_user_overrides()


