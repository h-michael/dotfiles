{ inputs, username, ... }:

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
    preLVM = true;
  };

  boot.initrd.services.lvm.enable = true;

  fileSystems."/".options = [
    "x-systemd.device-timeout=infinity"
  ];

  networking.hostName = "t495s";

  home-manager.users.${username}.xdg.configFile."hypr/hyprland.local.lua".source =
    ./hyprland.local.lua;

  programs.nix-ld.enable = true;
}
