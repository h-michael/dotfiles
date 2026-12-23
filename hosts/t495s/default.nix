{
  inputs,
  lib,
  pkgs,
  username,
  ...
}:

let
  # Applies the power settings for one power source. "auto" picks the
  # source from the AC adapter's current online state.
  powerProfileApply = pkgs.writeShellScript "power-profile-apply" ''
    mode="$1"
    if [ "$mode" = auto ]; then
      if [ "$(cat /sys/class/power_supply/AC/online)" = 1 ]; then
        mode=ac
      else
        mode=bat
      fi
    fi
    # Only the profile switch lives here: PCIe ASPM is disabled by
    # this machine's BIOS (the kernel has no ASPM control), and the
    # amdgpu power_dpm_state knob has no effect in its auto mode;
    # both were tried and verified ineffective on 2026-12-01.
    if [ "$mode" = bat ]; then
      ${pkgs.power-profiles-daemon}/bin/powerprofilesctl set power-saver || true
    else
      ${pkgs.power-profiles-daemon}/bin/powerprofilesctl set balanced || true
    fi
  '';

  # Idle suspend gate used by the idle daemons below: suspend only
  # on battery. On AC the machine never falls asleep on its own;
  # explicit manual suspends do not pass through here.
  suspendOnBattery = pkgs.writeShellScriptBin "suspend-on-battery" ''
    if [ "$(cat /sys/class/power_supply/AC/online)" != 1 ]; then
      exec ${pkgs.systemd}/bin/systemctl suspend-then-hibernate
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

  boot.loader.timeout = 3;

  # zram: half of RAM as in-RAM swap, and
  # only swap under real pressure; the page cache is reclaimed first.
  zramSwap.memoryPercent = 50;
  boot.kernel.sysctl."vm.swappiness" = 1;
  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 10;
    editor = true;
    consoleMode = "keep";
  };
  boot.loader.efi.canTouchEfiVariables = true;

  boot.initrd.luks.devices."cryptroot" = {
    device = "/dev/disk/by-uuid/18cdeee4-a471-43f1-82a8-b753a2ab8fd6";
  };

  boot.initrd.services.lvm.enable = true;

  fileSystems."/".options = [
    "x-systemd.device-timeout=infinity"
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

  # Wi-Fi power saving on this laptop (NetworkManager default is off
  # unless a connection overrides it).
  networking.networkmanager.wifi.powersave = true;

  # Switch the power settings when the AC adapter (un)plugs, and once
  # at boot for the source that is already connected.
  systemd.services.power-profile-battery = {
    description = "Power settings for battery use";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${powerProfileApply} bat";
    };
  };
  systemd.services.power-profile-ac = {
    description = "Power settings for AC use";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${powerProfileApply} ac";
    };
  };
  systemd.services.power-profile-init = {
    description = "Apply power settings for the current power source";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${powerProfileApply} auto";
    };
  };
  # Charge thresholds live in the EC; re-apply them at boot so the
  # setting survives an EC reset. End goes first: a start value that
  # is not below the current end threshold is rejected.
  systemd.services.battery-charge-threshold = {
    description = "Set battery charge thresholds (start 85, stop 90)";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = pkgs.writeShellScript "battery-charge-threshold" ''
        B=/sys/class/power_supply/BAT0
        echo 90 > $B/charge_control_end_threshold
        echo 85 > $B/charge_control_start_threshold
      '';
    };
  };
  services.udev.extraRules = ''
    ACTION=="change", SUBSYSTEM=="power_supply", ATTR{type}=="Mains", ATTR{online}=="1", TAG+="systemd", ENV{SYSTEMD_WANTS}="power-profile-ac.service"
    ACTION=="change", SUBSYSTEM=="power_supply", ATTR{type}=="Mains", ATTR{online}=="0", TAG+="systemd", ENV{SYSTEMD_WANTS}="power-profile-battery.service"
  '';

  home-manager.users.${username} = {
    home.packages = [
      suspendOnBattery
      msDesktop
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
        "timeout 600 'niri msg action power-off-monitors'"
        "resume 'niri msg action power-on-monitors'"
        "timeout 900 '${suspendOnBattery}/bin/suspend-on-battery'"
        "before-sleep '${pkgs.swaylock}/bin/swaylock -f'"
      ]
    );

    # Chrome instance driven by the Hermes agent over CDP, with a
    # dedicated profile directory. The debugging port stays on
    # loopback; the VM reaches it through the tunnel below.
    systemd.user.services.chrome-cdp = {
      Unit = {
        Description = "Chrome with CDP on loopback";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        Type = "simple";
        ExecStart = "${pkgs.google-chrome}/bin/google-chrome --remote-debugging-port=9222 --user-data-dir=%h/.local/share/chrome-cdp --remote-allow-origins=* --no-first-run --no-default-browser-check";
        Restart = "on-failure";
        RestartSec = 5;
        Slice = "session.slice";
      };
      Install.WantedBy = [
        "hyprland-session.target"
        "niri-session.target"
      ];
    };

    # Reverse tunnel: the Hermes VM's loopback 9222 is forwarded
    # to this machine's Chrome CDP port.
    systemd.user.services.hermes-cdp-tunnel = {
      Unit = {
        Description = "Reverse tunnel for Hermes Chrome CDP";
        After = [ "network-online.target" ];
        Wants = [ "network-online.target" ];
      };
      Service = {
        Type = "simple";
        ExecStart = "${pkgs.openssh}/bin/ssh -N -T -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=%h/.ssh/known_hosts_hermes -i %h/.ssh/hermes_cdp_tunnel -R 127.0.0.1:9222:127.0.0.1:9222 cdp-tunnel@hermes-vm.ibis-grouper.ts.net";
        Restart = "always";
        RestartSec = 5;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };

  programs.nix-ld.enable = true;
}
