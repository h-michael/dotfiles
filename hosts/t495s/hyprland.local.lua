-- t495s host-specific overrides (Lua counterpart of hyprland.local.conf).
-- Lenovo 0x40A3 internal panel (eDP-1): 1920x1080 at 60 Hz, 1.0x scaling.
hl.monitor({
	output = "eDP-1",
	mode = "1920x1080@60",
	position = "0x0",
	scale = 1.0,
})
