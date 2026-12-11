---------------
---- INPUT ----
---------------
hl.config({
    input = {
        kb_layout = "tr,us",
        
        natural_scroll = false, 
        
        touchpad = {
            natural_scroll = true,
            disable_while_typing = true,
            tap_to_click = true
        }
    }
})


hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace"
})
