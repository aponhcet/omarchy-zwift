-- Other personal configuration stays.
hl.env("LIBVA_DRIVER_NAME", "iHD")

o.window("[bB]rave(-browser|-origin)?", { tag = "+chromium-based-browser" })

-- Zwift (Wine/XWayland). The default 0.985 opacity blends every frame.
-- Keep the game tiled so Super shortcuts still reach Hyprland.
o.window("(?i)^zwiftapp\\.exe$", {
  tag = "-default-opacity",
  opacity = "1 override 1 override 1 override",
  tile = true,
})

-- Another game stays.
o.window("(?i)totalwarhammer3", {
  opaque = true,
})
