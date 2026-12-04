-- MacBookPro16,2: the large T2 trackpad, treated like a Mac's.
-- This is what the machine ran on 2026-12-04 (deployed by layer 04, kept here so a reinstall
-- reproduces it). Delete a block if a future Omarchy default already matches it.

hl.config({
  input = {
    touchpad = {
      -- Content follows the fingers, as on macOS.
      natural_scroll = true,
      -- The pad is wide enough to rest thumbs on while typing.
      disable_while_typing = true,
      -- Two-finger click for right click instead of the lower-right corner (macOS habit).
      clickfinger_behavior = true,
    },
  },
})

-- Three-finger horizontal swipes move through the workspace carousel — the same helper the MX
-- thumb-wheel bindings use. Reversed on purpose: the content follows the fingers.
hl.gesture({ fingers = 3, direction = "left", action = function() hl.exec_cmd("omarchy-hyprland-workspace-carousel right") end })
hl.gesture({ fingers = 3, direction = "right", action = function() hl.exec_cmd("omarchy-hyprland-workspace-carousel left") end })
