-- Hyprland configuration (Lua).
-- Migrated from hyprland.conf; see the migration plan in the omarchy-survey notes.
-- https://wiki.hyprland.org/Configuring/

local config_dir = os.getenv("HOME") .. "/.config/hypr"

-- Environment variables (counterpart of the former `env` file)
dofile(config_dir .. "/env.lua")

----------------
--- MONITORS ---
----------------

-- See https://wiki.hyprland.org/Configuring/Monitors/
hl.monitor({
	output = "",
	mode = "preferred",
	position = "auto",
	scale = "auto",
})

-------------------
--- MY PROGRAMS ---
-------------------

local terminal = "ghostty"
local file_manager = "dolphin"
local menu = "rofi -show drun"

-----------------
--- AUTOSTART ---
-----------------

hl.on("hyprland.start", function()
	-- Import the session environment into systemd and start the session target
	hl.exec_cmd(
		[[sh -c 'dbus-update-activation-environment --systemd WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE && systemctl --user start hyprland-session.target']]
	)
	-- Input method (no systemd user service for fcitx5; each compositor starts it)
	hl.exec_cmd("fcitx5")
end)

---------------------
--- LOOK AND FEEL ---
---------------------

hl.config({
	general = {
		gaps_in = 5,
		gaps_out = 5,
		border_size = 2,

		-- Tokyonight colors (https://github.com/folke/tokyonight.nvim)
		col = {
			active_border = { colors = { "rgba(7aa2f7ee)", "rgba(9d7cd8ee)" }, angle = 45 },
			inactive_border = "rgba(565f89aa)",
		},

		-- Set to true to enable resizing windows by clicking and dragging on borders and gaps
		resize_on_border = false,

		-- Please see https://wiki.hyprland.org/Configuring/Tearing/ before you turn this on
		allow_tearing = false,

		layout = "dwindle",
	},

	decoration = {
		rounding = 10,
		rounding_power = 2,

		-- Change transparency of focused and unfocused windows
		active_opacity = 1.0,
		inactive_opacity = 1.0,

		shadow = {
			enabled = true,
			range = 4,
			render_power = 3,
			color = "rgba(16161eee)",
		},

		blur = {
			enabled = true,
			size = 8,
			passes = 3,
			new_optimizations = true,
			ignore_opacity = false,
		},
	},

	animations = {
		enabled = true,
	},

	dwindle = {
		preserve_split = true, -- You probably want this
	},

	master = {
		new_status = "master",
	},

	misc = {
		force_default_wallpaper = -1, -- Set to 0 or 1 to disable the anime mascot wallpapers
		disable_hyprland_logo = false, -- If true disables the random hyprland logo / anime girl background. :(
		allow_session_lock_restore = true, -- Allow restarting the lockscreen app if it crashes
	},

	render = {
		cm_auto_hdr = 0, -- Never auto-switch outputs to HDR; SDR content washes out in HDR mode
	},

	input = {
		kb_layout = "us",
		kb_variant = "",
		kb_model = "",
		kb_options = "",
		kb_rules = "",

		follow_mouse = 1,

		sensitivity = 0, -- -1.0 - 1.0, 0 means no modification.

		touchpad = {
			natural_scroll = true,
		},
	},
})

-- Animation curves
hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1.0 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })

-- Animations
hl.animation({ leaf = "global", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 4.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.1, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "linear", style = "popin 87%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers", enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 4, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.5, bezier = "linear", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesIn", enabled = true, speed = 1.21, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })

-- Gestures
-- 4-finger horizontal swipe for workspace switching
hl.gesture({
	fingers = 4,
	direction = "horizontal",
	action = "workspace",
})
-- 3-finger swipe for browser back/forward
hl.gesture({
	fingers = 3,
	direction = "left",
	action = function()
		hl.exec_cmd("wtype -M alt -k Right -m alt")
	end,
})
hl.gesture({
	fingers = 3,
	direction = "right",
	action = function()
		hl.exec_cmd("wtype -M alt -k Left -m alt")
	end,
})

-- Per-device input config
-- See https://wiki.hyprland.org/Configuring/Keywords/#per-device-input-configs
hl.device({
	name = "epic-mouse-v1",
	sensitivity = -0.5,
})

-------------------
--- KEYBINDINGS ---
-------------------

-- Sets "Super_L" as the main modifier. xremap remaps Alt_L to Super_L (one-way).
local mod = "SUPER"

-- Keybinds with descriptions - use 'hyprctl binds' to list all
hl.bind(
	mod .. " + slash",
	hl.dsp.exec_cmd("~/.config/hypr/script/keybind-cheatsheet.sh"),
	{ description = "Show keybind cheatsheet" }
)
hl.bind(mod .. " + S", hl.dsp.exec_cmd("nix-search"), { description = "Search launcher" })
hl.bind(
	mod .. " + SHIFT + X",
	hl.dsp.exec_cmd("~/.config/hypr/script/close-window-confirm.sh"),
	{ description = "Close window (with confirm)" }
)
hl.bind(
	mod .. " + M",
	hl.dsp.exec_cmd("~/.config/hypr/script/exit-hyprland-confirm.sh"),
	{ description = "Exit Hyprland (with confirm)" }
)
hl.bind(
	mod .. " + SHIFT + Return",
	hl.dsp.window.fullscreen({ mode = "fullscreen" }),
	{ description = "Toggle fullscreen" }
)
hl.bind(
	mod .. " + W",
	hl.dsp.exec_cmd("~/.config/hypr/script/window-actions.sh"),
	{ description = "Window actions menu" }
)
hl.bind(mod .. " + P", hl.dsp.exec_cmd(menu), { description = "Application menu" })
hl.bind(mod .. " + SHIFT + L", hl.dsp.exec_cmd("hyprlock"), { description = "Lock screen" })
hl.bind(mod .. " + J", hl.dsp.layout("togglesplit"), { description = "Toggle split (dwindle)" })

-- Move focus with mod + arrow keys
hl.bind(mod .. " + left", hl.dsp.focus({ direction = "left" }), { description = "Focus left" })
hl.bind(mod .. " + right", hl.dsp.focus({ direction = "right" }), { description = "Focus right" })
hl.bind(mod .. " + up", hl.dsp.focus({ direction = "up" }), { description = "Focus up" })
hl.bind(mod .. " + down", hl.dsp.focus({ direction = "down" }), { description = "Focus down" })

-- Cycle through windows (Alt+Tab style) and bring to front
hl.bind("ALT + Tab", hl.dsp.window.cycle_next())
hl.bind("ALT + Tab", hl.dsp.window.bring_to_top())
hl.bind("ALT + SHIFT + Tab", hl.dsp.window.cycle_next({ next = false }))
hl.bind("ALT + SHIFT + Tab", hl.dsp.window.bring_to_top())

-- Switch workspaces (cycle through windows-occupied workspaces only)
hl.bind(mod .. " + L", hl.dsp.focus({ workspace = "e+1" }), { description = "Next workspace" })
hl.bind(mod .. " + H", hl.dsp.focus({ workspace = "e-1" }), { description = "Previous workspace" })
hl.bind(mod .. " + N", hl.dsp.focus({ workspace = "empty" }), { description = "New workspace" })

-- Switch workspaces with mod + [0-9], and move windows with mod + SHIFT + [0-9]
local workspace_keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" }
for i, key in ipairs(workspace_keys) do
	hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = i }), { description = "Workspace " .. i })
	hl.bind(
		mod .. " + SHIFT + " .. key,
		hl.dsp.window.move({ workspace = i }),
		{ description = "Move to workspace " .. i }
	)
end

-- Scroll through existing workspaces with mod + scroll
hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

-- Move/resize windows with mod + LMB/RMB and dragging
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag())
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize())

-- Laptop multimedia keys for volume and LCD brightness
hl.bind(
	"XF86AudioRaiseVolume",
	hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86AudioLowerVolume",
	hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86AudioMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86AudioMicMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
	{ locked = true, repeating = true }
)
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightness up"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightness down"), { locked = true, repeating = true })

-- Requires playerctl
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })

-- Screenshots (grim + slurp + satty) - macOS style
local screenshot_full =
	[[mkdir -p ~/Pictures/Screenshots && grim ~/Pictures/Screenshots/$(date +'%Y%m%d_%H%M%S').png && notify-send "Screenshot saved"]]
local screenshot_region_edit = [[grim -g "$(slurp)" - | satty --filename -]]
local screenshot_window_edit =
	[[grim -g "$(hyprctl activewindow -j | jq -r '"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')" - | satty --filename -]]
local screenshot_region_save =
	[[mkdir -p ~/Pictures/Screenshots && grim -g "$(slurp)" ~/Pictures/Screenshots/$(date +'%Y%m%d_%H%M%S').png && notify-send "Screenshot saved"]]

hl.bind(mod .. " + CTRL + 3", hl.dsp.exec_cmd(screenshot_full), { description = "Screenshot (full screen)" })
hl.bind(mod .. " + CTRL + 4", hl.dsp.exec_cmd(screenshot_region_edit), { description = "Screenshot (region)" })
hl.bind(mod .. " + CTRL + 5", hl.dsp.exec_cmd(screenshot_window_edit), { description = "Screenshot (window)" })
hl.bind(
	mod .. " + CTRL + 6",
	hl.dsp.exec_cmd("~/.config/hypr/script/capture-text.sh"),
	{ description = "Capture text (OCR)" }
)
hl.bind(
	mod .. " + CTRL + 7",
	hl.dsp.exec_cmd("~/.config/hypr/script/capture-qr.sh"),
	{ description = "Capture QR code" }
)
hl.bind("Print", hl.dsp.exec_cmd(screenshot_full), { description = "Screenshot (full screen)" })
hl.bind("SHIFT + Print", hl.dsp.exec_cmd(screenshot_region_edit), { description = "Screenshot (region → edit)" })
hl.bind(mod .. " + Print", hl.dsp.exec_cmd(screenshot_window_edit), { description = "Screenshot (window → edit)" })
hl.bind(
	mod .. " + SHIFT + Print",
	hl.dsp.exec_cmd(screenshot_region_save),
	{ description = "Screenshot (region → save)" }
)

-- Screen recording (wf-recorder): toggle recording (saves to ~/Videos/)
hl.bind(
	mod .. " + SHIFT + R",
	hl.dsp.exec_cmd(
		[[pkill wf-recorder || wf-recorder -f ~/Videos/recording_$(date +'%Y%m%d_%H%M%S').mp4 && notify-send "Recording stopped"]]
	),
	{ description = "Toggle screen recording" }
)

-- Clipboard history (cliphist)
hl.bind(
	mod .. " + SHIFT + C",
	hl.dsp.exec_cmd([[cliphist list | rofi -dmenu -p "Clipboard History" | cliphist decode | wl-copy]]),
	{ description = "Clipboard history" }
)

------------------------------
--- WINDOWS AND WORKSPACES ---
------------------------------

-- Float rules: match field ("class" or "title") -> pattern
local float_rules = {
	{ match = "class", pattern = "^(org.kde.dolphin)$" },
	{ match = "class", pattern = "^(org.kde.gwenview)$" },
	{ match = "class", pattern = "^(org.kde.haruna)$" },
	{ match = "class", pattern = "^(mpv)$" },
	{ match = "class", pattern = "^(gimgv)$" },
	-- Steam (many popups and dialogs)
	{ match = "class", pattern = "^(steam)$" },
	{ match = "class", pattern = "^(Steam)$" },
	{ match = "title", pattern = "^(Friends List)$" },
	{ match = "title", pattern = "^(Steam Settings)$" },
	-- Discord / Vesktop
	{ match = "class", pattern = "^(discord)$" },
	{ match = "class", pattern = "^(vesktop)$" },
	-- Unity (complex multi-panel layout)
	{ match = "class", pattern = "^(Unity)$" },
	{ match = "class", pattern = "^(unityhub)$" },
}

-- Rule names must be unique: Hyprland reuses (and overwrites) rules with the
-- same name, so the name includes the match field and preserves pattern case
-- (e.g. class "^(steam)$" and "^(Steam)$" are different rules).
local function rule_name(prefix, match_field, pattern)
	local slug = pattern:gsub("^%^%(", ""):gsub("%)%$", ""):gsub("[^A-Za-z0-9]+", "-")
	return prefix .. "-" .. match_field .. "-" .. slug
end

for _, rule in ipairs(float_rules) do
	local match = {}
	match[rule.match] = rule.pattern
	hl.window_rule({
		name = rule_name("float", rule.match, rule.pattern),
		match = match,
		float = true,
	})
end

-- Dialog windows get one shared float treatment (centered, standard size),
-- assigned via a tag. Portal windows are always dialogs (file pickers,
-- screen-share and permission prompts), whatever title the requesting app
-- gave them.
local dialog_classes = {
	"xdg-desktop-portal-gtk",
	"xdg-desktop-portal-kde",
}

for _, class in ipairs(dialog_classes) do
	hl.window_rule({
		name = rule_name("tag-dialog", "class", class),
		match = { class = "^(" .. class .. ")$" },
		tag = "+dialog",
	})
end

hl.window_rule({
	name = "dialog-float",
	match = { tag = "dialog" },
	float = true,
	center = true,
	size = { 875, 600 },
})

-- Picture-in-picture overlays: small, borderless, pinned at the top-right.
-- The move expression inlines the width instead of using window_w: in
-- 0.55.4 the position expression is evaluated against the window's
-- pre-rule size, so window_w would not be the ruled 600 and the overlay
-- could hang off the right edge of the monitor.
local pip_size = { 600, 338 }

hl.window_rule({
	name = "pip-overlay",
	match = { title = "^(Picture.?in.?[Pp]icture)$" },
	float = true,
	pin = true,
	size = pip_size,
	keep_aspect_ratio = true,
	border_size = 0,
	move = { "(monitor_w-" .. pip_size[1] .. "-40)", "(monitor_h*0.04)" },
})

-- Password manager windows must never appear in screen shares.
hl.window_rule({
	name = "enpass-no-screen-share",
	match = { class = "^([Ee]npass)$" },
	no_screen_share = true,
})

-- Note: To prevent audio stuttering in Steam games when switching to background
-- workspaces, add rules like the following to ~/.config/hypr/hyprland.local.lua:
--   hl.window_rule({ name = "steam-game-render-unfocused", match = { class = "^(steam_app_APPID)$" }, render_unfocused = true })
-- Most Steam games use the steam_app_{AppID} pattern; some use custom class names.
-- Use 'hyprctl clients' to check the actual class name of your game window.
-- References:
--   - https://github.com/hyprwm/Hyprland/discussions/12339 (Background rendering issue)
--   - https://wiki.hypr.land/Configuring/Window-Rules/ (renderunfocused rule)

-- Dunst notifications - blur effect for depth
hl.layer_rule({
	name = "notifications-blur",
	match = { namespace = "notifications" },
	blur = true,
	ignore_alpha = 0,
})

-- Ignore maximize requests from apps. You'll probably like this.
hl.window_rule({
	name = "suppress-maximize-events",
	match = { class = ".*" },
	suppress_event = "maximize",
})

-- Fix some dragging issues with XWayland
hl.window_rule({
	name = "fix-xwayland-drags",
	match = {
		class = "^$",
		title = "^$",
		xwayland = true,
		float = true,
		fullscreen = false,
		pin = false,
	},
	no_focus = true,
})

-- Host-specific overrides, if present (counterpart of the former *.local.conf glob).
-- Loaded last so that they win over the shared settings above.
local local_cfg = config_dir .. "/hyprland.local.lua"
local f = io.open(local_cfg, "r")
if f then
	f:close()
	dofile(local_cfg)
end
