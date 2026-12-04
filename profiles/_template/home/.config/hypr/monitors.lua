-- Monitor layout for this machine (layer 04 copies this file into ~/.config/hypr/).
-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- Names, EDID descriptions and supported modes: `hyprctl monitors all`, or `hyprctl monitors -j`.
--
-- Start from the catch-all: any screen, its preferred mode, placed automatically. It is what makes
-- the laptop work undocked, and what keeps an unknown projector or borrowed screen usable.
local omarchy_monitor_scale = "auto"
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = omarchy_monitor_scale })

-- Then add explicit rules only for the screens that need them. Two habits worth keeping:
--
--   * prefer `desc:<make> <model> <serial>` over connector names (DP-1, HDMI-A-1) when the screen
--     sits behind a dock that renumbers its outputs between plugs;
--   * name the internal panel explicitly (eDP-1 or DP-1, whichever `hyprctl monitors` reports) when
--     its scale differs from "auto".
--
-- hl.monitor({ output = "eDP-1", mode = "preferred", position = "auto", scale = 1.6 })
-- hl.monitor({ output = "desc:Dell Inc. DELL U2720Q 1ABC2D3", mode = "2560x1440@60", position = "1920x0", scale = 1 })

-- GDK_SCALE is what GTK draws its own UI at (X11/XWayland windows). GTK only honours whole numbers,
-- so use the nearest integer to the monitor scale; a change needs an app restart to reach it.
local omarchy_gdk_scale = 1
hl.env("GDK_SCALE", tostring(omarchy_gdk_scale))
