{ pkgs, ... }:

let
  herdrSwitch = pkgs.writeShellApplication {
    name = "herdr-switch";
    runtimeInputs = [
      pkgs.fzf
      pkgs.jq
    ];
    text = builtins.readFile ./files/herdr-switch.sh;
  };
  herdrBattery = pkgs.writeShellApplication {
    name = "herdr-battery";
    runtimeInputs = [ pkgs.gnugrep ];
    text = builtins.readFile ./files/herdr-battery.sh;
  };
in
{
  home.packages = [
    herdrSwitch
    herdrBattery
  ];

  xdg.configFile."herdr/config.toml".source = ./files/config.toml;
}
