-- TEK EKRAN ÖRNEĞİ
-- Kullanım: cp docs/monitors-single-edp1.lua ~/.config/hypr/modules/monitors_local.lua
-- (bu dosya repoda tutulmaz; .gitignore'da)

------------------
---- MONITORS ----
------------------
-- Tek ekran: ThinkPad E14 Gen 7 (eDP-1, 1920x1200 @ 60Hz)
-- Olcek 1.25 -> 1536x960 mantiksal alan; island penceresi (1400 px) sigar.
-- Olcek 1.5 (1280x800) secersen island/panel kenardan kirpilir.
hl.monitor({
    output   = "eDP-1",
    mode     = "1920x1200@60",
    position = "0x0",
    scale    = "1.25",
})

-- Harici monitor takilirsa asagidaki blogu ac (adini `hyprctl monitors` ile dogrula):
-- hl.monitor({
--     output   = "HDMI-A-1",
--     mode     = "preferred",
--     position = "1920x0",
--     scale    = "1.0",
-- })

hl.monitor({
    output   = "WAYLAND-1",
    disabled = true,
})

-- Tek monitor: 1-10 ayni cikista
hl.workspace_rule({ workspace = "1", monitor = "eDP-1", default = true, persistent = true })
for i = 2, 10 do
    hl.workspace_rule({ workspace = tostring(i), monitor = "eDP-1", persistent = true })
end
