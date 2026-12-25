{
  config,
  pkgs,
  lib,
  hostName ? "darwin",
  ...
}:

let
  baseConfig = builtins.readFile ./files/config;
  # Use nix store path for fish - works on all platforms
  fishPath = "${pkgs.fish}/bin/fish";

  # Font and window settings per display: t495s uses its built-in
  # 1920x1080 panel at close range, ms-s1-max a larger 4K display
  # farther away, and darwin a Retina display.
  displayProfiles = {
    darwin = {
      fontSize = 14;
      fallbackFont = "PlemolJP Console NF Light";
      fullscreen = true;
      freetypeLoadFlags = null;
    };
    t495s = {
      fontSize = 14;
      fallbackFont = "PlemolJP Console NF";
      fullscreen = false;
      # No autohint: at this panel's pixel density it deforms
      # outlines and makes dense glyphs look crushed.
      freetypeLoadFlags = "hinting";
    };
    ms-s1-max = {
      fontSize = 16;
      fallbackFont = "PlemolJP Console NF Light";
      fullscreen = false;
      freetypeLoadFlags = "hinting,autohint";
    };
  };

  # Any other Linux host keeps the previous Linux-wide settings.
  defaultLinuxProfile = {
    fontSize = 16;
    fallbackFont = "PlemolJP Console NF Light";
    fullscreen = false;
    freetypeLoadFlags = "hinting,autohint";
  };

  profile =
    if pkgs.stdenv.hostPlatform.isDarwin then
      displayProfiles.darwin
    else
      displayProfiles.${hostName} or defaultLinuxProfile;
in
{
  xdg.configFile."ghostty/config" = {
    text = ''
      ${baseConfig}
      # Fish shell (path resolved by Nix, works on macOS and Linux)
      command = ${fishPath} --login --interactive

      # Display-specific settings
      font-family = ${profile.fallbackFont}
      font-size = ${toString profile.fontSize}
      fullscreen = ${lib.boolToString profile.fullscreen}
      ${lib.optionalString (profile.freetypeLoadFlags != null) ''
        # Font rendering (Linux/FreeType only)
        freetype-load-flags = ${profile.freetypeLoadFlags}
      ''}
    '';
  };
}
