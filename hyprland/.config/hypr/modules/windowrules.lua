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
