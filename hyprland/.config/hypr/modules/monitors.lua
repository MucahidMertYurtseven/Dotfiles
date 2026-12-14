------------------
---- MONITORS ----
------------------
---
-- ThinkPad E14 Gen 7: 14" 1920x1200 16:10 panel
hl.monitor({
    output   = "HDMI-A-1",
    mode     = "preferred",
    position = "1920x0",
    scale    = "1.0",
})

hl.monitor({
    output   = "eDP-1",
    mode     = "1920x1200@60",
    position = "0x0",
    scale    = "1.25",
})

-- Harici monitör fallback: bilinen isimler (HDMI-A-1 vb.) dışındaki herhangi
-- bir monitör takıldığında "preferred, auto, 1" ile yerleştirilir. HDMI-A-1
-- için yukarıdaki özel kural; diğer bağlantılar (DP-1, USB-C dock vb.) bu
-- kurala düşer ve monitör adı bilinmeden de düzgün ayağa kalkar.
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "1.0",
})

hl.monitor({
     output = "WAYLAND-1",
     disabled = true
})

--Workspace assignments
-- External (HDMI-A-1): 1-5, Internal (eDP-1): 6-10
hl.workspace_rule({ workspace = "1", monitor = "HDMI-A-1", default = true, persistent = true })
hl.workspace_rule({ workspace = "2", monitor = "HDMI-A-1", persistent = true })
hl.workspace_rule({ workspace = "3", monitor = "HDMI-A-1", persistent = true })
hl.workspace_rule({ workspace = "4", monitor = "HDMI-A-1", persistent = true })
hl.workspace_rule({ workspace = "5", monitor = "HDMI-A-1", persistent = true })

hl.workspace_rule({ workspace = "6", monitor = "eDP-1", default = true, persistent = true })
hl.workspace_rule({ workspace = "7", monitor = "eDP-1", persistent = true })
hl.workspace_rule({ workspace = "8", monitor = "eDP-1", persistent = true })
hl.workspace_rule({ workspace = "9", monitor = "eDP-1", persistent = true })
hl.workspace_rule({ workspace = "10", monitor = "eDP-1", persistent = true })
