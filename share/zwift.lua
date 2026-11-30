-- Zwift (Wine/XWayland). Omarchy's default 0.985 opacity blends every frame.
-- Keep the game tiled so Super shortcuts still reach Hyprland.
o.window("(?i)^zwiftapp\\.exe$", {
  tag = "-default-opacity",
  opacity = "1 override 1 override 1 override",
  opaque = true,
  force_rgbx = true,
  no_blur = true,
  no_shadow = true,
  no_anim = true,
  rounding = 0,
  tile = true,
  suppress_event = "fullscreen maximize",
  no_shortcuts_inhibit = true,
  idle_inhibit = "focus",
})
