{ pkgs, ... }:

{
  # GTK im-module settings are set by the i18n.inputMethod module
  # (with waylandFrontend below, gtk-im-module="fcitx" applies to
  # X11 apps; Wayland apps use the text-input-v3 route instead).

  # With waylandFrontend the i18n module leaves QT_IM_MODULE
  # unset; set it here so Qt apps use the fcitx5-qt plugin.
  home.sessionVariables.QT_IM_MODULE = "fcitx";

  # Use home-manager's i18n.inputMethod module for fcitx5
  # Reference: https://wiki.nixos.org/wiki/Fcitx5
  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5 = {
      # On Plasma, fcitx5 must be launched by KWin itself (as its virtual
      # keyboard), or the Wayland input method protocol never engages;
      # Hyprland and Niri start it from their own session config instead
      # (verified 2026-11-28).
      systemd.enable = false;
      # Wayland input method frontend: the module then leaves
      # GTK_IM_MODULE and QT_IM_MODULE unset.
      waylandFrontend = true;
      addons = with pkgs; [
        fcitx5-mozc
        fcitx5-gtk
        # Qt 6 platform input context plugin. Required for KWin/Plasma 6 to
        # translate Wayland key events into fcitx5 keysyms (otherwise
        # "fcitx_key_event_handler.cc: Translate failed" and IME hotkeys
        # such as Zenkaku_Hankaku do nothing in KDE sessions).
        kdePackages.fcitx5-qt
      ];
      settings = {
        # Input method configuration
        inputMethod = {
          "Groups/0" = {
            Name = "Default";
            "Default Layout" = "us";
            DefaultIM = "mozc";
          };
          "Groups/0/Items/0" = {
            Name = "keyboard-us";
            Layout = "";
          };
          "Groups/0/Items/1" = {
            Name = "mozc";
            Layout = "";
          };
          GroupOrder = {
            "0" = "Default";
          };
        };
        # Global config (hotkeys, behavior)
        globalOptions = {
          Hotkey = {
            EnumerateWithTriggerKeys = "True";
            EnumerateSkipFirst = "False";
          };
          "Hotkey/TriggerKeys" = {
            "0" = "Zenkaku_Hankaku";
          };
          "Hotkey/AltTriggerKeys" = {
            "0" = "Shift_L";
          };
          "Hotkey/EnumerateGroupForwardKeys" = {
            "0" = "Super+space";
          };
          "Hotkey/EnumerateGroupBackwardKeys" = {
            "0" = "Shift+Super+space";
          };
          Behavior = {
            ActiveByDefault = "False";
            PreeditEnabledByDefault = "True";
            ShowInputMethodInformation = "True";
            DefaultPageSize = 5;
          };
        };
        # ClassicUI addon settings (tray icon)
        # Reference: https://github.com/NixOS/nixpkgs/issues/295398
        addons = {
          classicui.globalSection = {
            # Use text icon to show IME state clearly ("A" / "あ")
            PreferTextIcon = "True";
          };
        };
      };
    };
  };
}
