-- Input overrides for this machine (layer 04 copies this file into ~/.config/hypr/).
-- Only what differs from Omarchy's defaults: everything not set here keeps working upstream.
-- Variable reference: https://wiki.hypr.land/Configuring/Basics/Variables/#input

hl.config({
  input = {
    touchpad = {
      -- Content follows the fingers, as on macOS. Set false for "classic" scrolling.
      natural_scroll = true,
      -- Do not ignore the touchpad while typing.
      disable_while_typing = true,
      -- Two-finger clicks for right click instead of the lower-right corner.
      -- clickfinger_behavior = true,
    },
  },
})

-- Three-finger horizontal swipes move through the workspace carousel (the same helper Omarchy's
-- thumb-wheel bindings use). Delete the block if the machine has no touchpad.
hl.gesture({ fingers = 3, direction = "left", action = function() hl.exec_cmd("omarchy-hyprland-workspace-carousel right") end })
hl.gesture({ fingers = 3, direction = "right", action = function() hl.exec_cmd("omarchy-hyprland-workspace-carousel left") end })
