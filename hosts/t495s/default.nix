{
  inputs,
  lib,
  pkgs,
  username,
  ...
}:

let
  # Idle suspend gate used by the idle daemons below: suspend only
  # on battery. On AC the machine never falls asleep on its own;
  # explicit manual suspends do not pass through here.
  suspendOnBattery = pkgs.writeShellScriptBin "suspend-on-battery" ''
    if [ "$(cat /sys/class/power_supply/AC/online)" != 1 ]; then
      exec ${pkgs.systemd}/bin/systemctl suspend-then-hibernate
    fi
  '';

  # Display-off gates for battery: turn monitors off only on battery.
  dpmsOffOnBatteryHyprland = pkgs.writeShellScriptBin "dpms-off-on-battery-hyprland" ''
    if [ "$(cat /sys/class/power_supply/AC/online)" != 1 ]; then
      exec hyprctl dispatch 'hl.dsp.dpms({ action = "off" })'
    fi
  '';

  dpmsOffOnBatteryNiri = pkgs.writeShellScriptBin "dpms-off-on-battery-niri" ''
    if [ "$(cat /sys/class/power_supply/AC/online)" != 1 ]; then
      exec ${pkgs.niri}/bin/niri msg action power-off-monitors
    fi
  '';

  # Opens the ms-s1-max Plasma desktop in a window here, for the
  # duration of one connection. See hosts/t495s/ms-desktop.ts.
  msDesktop = pkgs.writeTextFile {
    name = "ms-desktop";
    text = builtins.readFile ./ms-desktop.ts;
    executable = true;
    destination = "/bin/ms-desktop";
  };
in

{
  imports = [
    ../linux/common.nix
    inputs.dotfiles-private.nixosModules."t495s"
    ./hardware-configuration.nix
  ];

  # Keep SDDM from the shared config, but do not install Plasma on this
  # laptop; Hyprland and niri are the available sessions.
  services.desktopManager.plasma6.enable = lib.mkForce false;

  boot.loader.timeout = 3;

  # zram: half of RAM as in-RAM swap, and
  # only swap under real pressure; the page cache is reclaimed first.
  zramSwap.memoryPercent = 50;
  boot.kernel.sysctl."vm.swappiness" = 1;
  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 10;
    editor = false;
    consoleMode = "keep";
  };
  boot.loader.efi.canTouchEfiVariables = true;

  boot.initrd.luks.devices."cryptroot" = {
    device = "/dev/disk/by-uuid/18cdeee4-a471-43f1-82a8-b753a2ab8fd6";
    allowDiscards = true;
  };

  boot.initrd.services.lvm.enable = true;

  # Hibernate resume from the LVM swap volume (zram cannot hold a
  # hibernation image). The swap LV is 16 GiB for 16 GB of RAM.
  boot.resumeDevice = "/dev/mapper/system-swap";

  fileSystems."/".options = [
    "compress=zstd"
    "noatime"
    "x-systemd.device-timeout=infinity"
  ];
  fileSystems."/home".options = [
    "compress=zstd"
    "noatime"
  ];

  networking.hostName = "t495s";

  # This laptop suspends after 15min idle on battery; the desktop hosts
  # must not auto-suspend, so none of this goes into the shared
  # modules. logind cannot condition its idle action on the power
  # source, so the idle daemons below own idle suspend and gate it
  # on AC through suspendOnBattery; logind's own idle action is off.
  services.logind.settings.Login = {
    IdleAction = "ignore";
  };

  # Requires enrolling fingerprints per user after switching with
  # `sudo fprintd-enroll $USER` (omitting the user enrolls for root).
  services.fprintd.enable = true;

  services.tlp = {
    enable = true;
    settings = {
      CPU_SCALING_GOVERNOR_ON_AC = "schedutil";
      CPU_SCALING_GOVERNOR_ON_BAT = "schedutil";
      CPU_BOOST_ON_AC = 1;
      CPU_BOOST_ON_BAT = 0;
      START_CHARGE_THRESH_BAT0 = 85;
      STOP_CHARGE_THRESH_BAT0 = 90;
      WIFI_PWR_ON_AC = "off";
      WIFI_PWR_ON_BAT = "on";
    };
  };

  home-manager.users.${username} = {
    programs.plasma.enable = lib.mkForce false;

    home.packages = [
      suspendOnBattery
      msDesktop
      dpmsOffOnBatteryHyprland
      dpmsOffOnBatteryNiri
      pkgs.freerdp
    ];

    xdg.configFile."hypr/hyprland.local.lua".source = ./hyprland.local.lua;

    # Hyprland: the t495s variant of the shared hypridle.conf, with an
    # added 15min suspend listener (see hosts/t495s/hypridle.conf).
    xdg.configFile."hypr/hypridle-t495s.conf".source = ./hypridle.conf;
    systemd.user.services.hypridle.Service.ExecStart =
      lib.mkForce "${pkgs.hypridle}/bin/hypridle -c %h/.config/hypr/hypridle-t495s.conf";

    # niri: the shared swayidle timeouts plus a 15min suspend timeout.
    systemd.user.services.swayidle.Service.ExecStart = lib.mkForce (
      builtins.concatStringsSep " " [
        "${pkgs.swayidle}/bin/swayidle -w"
        "timeout 600 '${pkgs.swaylock}/bin/swaylock -f'"
        "timeout 300 '${dpmsOffOnBatteryNiri}/bin/dpms-off-on-battery-niri'"
        "resume '${pkgs.niri}/bin/niri msg action power-on-monitors'"
        "timeout 600 '${pkgs.niri}/bin/niri msg action power-off-monitors'"
        "resume '${pkgs.niri}/bin/niri msg action power-on-monitors'"
        "timeout 900 '${suspendOnBattery}/bin/suspend-on-battery'"
        "before-sleep '${pkgs.swaylock}/bin/swaylock -f'"
      ]
    );
  };
}
