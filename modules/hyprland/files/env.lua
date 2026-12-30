-- Environment variables (Lua counterpart of the former `env` file).
-- Loaded from hyprland.lua via dofile.

hl.env("XCURSOR_THEME", "breeze_cursors")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_STYLE_OVERRIDE", "Fusion")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "x11")

-- Default browser
hl.env("BROWSER", "google-chrome-stable")

-- fcitx5 input method settings
-- ref: https://fcitx-im.org/wiki/Using_Fcitx_5_on_Wayland

-- Required for X11/XWayland applications
hl.env("XMODIFIERS", "@im=fcitx")

-- Required for Qt5 apps (Qt6.8.2+ can use QT_IM_MODULES="wayland;fcitx" instead)
hl.env("QT_IM_MODULE", "fcitx")

-- GTK_IM_MODULE is NOT set globally because:
-- - Wayland native GTK apps use text-input-v3 protocol automatically
-- - Setting it globally can cause candidate window blinking issues
-- - For XWayland GTK apps, configure via ~/.config/gtk-{3,4}.0/settings.ini instead
