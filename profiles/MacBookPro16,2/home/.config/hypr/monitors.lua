-- MacBookPro16,2 (Apple MacBook Pro 16-inch, T2): one internal panel, 2560x1600 at 1.6.
-- `hyprctl monitors -j` on this machine, 2026-12-04:
--   name eDP-1, description "Apple Computer Inc Color LCD", 2560x1600@60, scale 1.6
-- The catch-all first: with no dock attached the laptop is the only screen and needs nothing else.
local omarchy_monitor_scale = "auto"
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = omarchy_monitor_scale })

-- The internal panel at 1.6 instead of "auto": auto picked the same scale, but stating it keeps the
-- layout identical when a screen is plugged in. Column/row args stay out of it: Omarchy's
-- internal-monitor toggle (SUPER + CTRL + Delete) decides whether eDP-1 is on while docked.
hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = 1.6 })

-- External screen example, matched by EDID description rather than connector name (a dock or a
-- USB-C hub renumbers DP-1/DP-2 between plugs: swap in the values from `hyprctl monitors`):
-- hl.monitor({ output = "desc:Dell Inc. DELL U2720Q 1ABC2D3", mode = "2560x1440@60", position = "2560x0", scale = 1 })

-- 1.6 → GDK_SCALE 2: GTK only honours whole numbers, so it draws at the nearest integer. Omarchy
-- uses GDK_SCALE to size X11/XWayland windows; Wayland-native apps follow `scale` above.
local omarchy_gdk_scale = 2
hl.env("GDK_SCALE", tostring(omarchy_gdk_scale))
