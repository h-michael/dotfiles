{
  config,
  pkgs,
  lib,
  ...
}:

{
  xdg.configFile."atuin/config.toml" = {
    source = ./files/config.toml;
  };
}
