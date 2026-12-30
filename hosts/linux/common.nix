{
  pkgs,
  username,
  ...
}:

{
  nixpkgs.config.allowUnfree = true;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  nix.settings.max-substitution-jobs = 32;

  # Same retention as the macOS jobs (hosts/darwin, home/darwin.nix).
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  nix.optimise.automatic = true;

  time.timeZone = "Asia/Tokyo";
  i18n.defaultLocale = "en_US.UTF-8";

  networking.networkmanager.enable = true;

  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;
  services.blueman.enable = true;
  services.udisks2.enable = true;
  services.fwupd.enable = true;
  services.fstrim.enable = true;
  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
  };
  services.journald.settings.Journal.SystemMaxUse = "500M";
  systemd.oomd.enableUserSlices = true;

  services.logind.settings.Login = {
    HandleLidSwitch = "suspend-then-hibernate";
    HandleLidSwitchExternalPower = "suspend-then-hibernate";
    HandleLidSwitchDocked = "ignore";
    PowerKeyLongPress = "poweroff";
    InhibitDelayMaxSec = 15;
  };

  systemd.sleep.settings.Sleep.HibernateDelaySec = "30min";

  services.xserver.xkb.layout = "us";

  hardware.uinput.enable = true;
  programs.nix-ld.enable = true;

  programs.hyprland.enable = true;
  programs.niri.enable = true;
  services.desktopManager.plasma6.enable = true;
  programs.ydotool.enable = true;
  programs.gnupg.agent.enable = true;

  services.xremap = {
    enable = true;
    serviceMode = "user";
    userName = username;
    yamlConfig = builtins.readFile ../../modules/xremap/files/config.yml;
  };

  systemd.user.services.xremap.path = [
    "/run/current-system/sw"
    "/etc/profiles/per-user/${username}"
  ];

  programs.steam = {
    enable = true;
    extest.enable = true;
    protontricks.enable = true;
    extraCompatPackages = with pkgs; [ proton-ge-bin ];
  };
  programs.gamemode.enable = true;

  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };
  services.displayManager.defaultSession = "hyprland";

  services.pipewire = {
    enable = true;
    pulse.enable = true;
    alsa.enable = true;
  };

  virtualisation.docker = {
    # Rootless only: the rootful daemon is unused (the shell points
    # DOCKER_HOST at the rootless socket), so it is not run at all.
    enable = false;
    rootless = {
      enable = true;
      setSocketVariable = true;
      daemon.settings = {
        experimental = true;
        features.buildkit = true;
        log-driver = "json-file";
        log-opts = {
          max-size = "10m";
          max-file = "5";
        };
      };
    };
  };

  security.pam.services = {
    hyprlock = { };
    swaylock = { };
  };

  security.rtkit.enable = true;

  services.openssh = {
    enable = true;
    openFirewall = false;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  boot.tmp.cleanOnBoot = true;

  # zram swap: compressed in-RAM swap, preferred
  # over disk swap. Size and swappiness are set per host.
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    priority = 100;
  };

  boot.kernelModules = [ "tcp_bbr" ];

  boot.kernel.sysctl = {
    "vm.page-cluster" = 0;
    # fq + BBR with larger socket buffers; benefits Tailscale/WireGuard
    # and QUIC traffic.
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
    "net.ipv4.tcp_slow_start_after_idle" = 0;
    "net.ipv4.tcp_notsent_lowat" = 131072;
    "net.ipv4.tcp_mtu_probing" = 1;
    "net.core.rmem_max" = 16777216;
    "net.core.wmem_max" = 16777216;
    "net.ipv4.tcp_wmem" = "4096 16384 16777216";
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  programs.ssh = {
    startAgent = true;
    extraConfig = ''
      ServerAliveInterval 15
      ServerAliveCountMax 3
      ConnectTimeout 10
    '';
  };
  # Avoid conflict with programs.ssh.startAgent.
  services.gnome.gcr-ssh-agent.enable = false;

  programs.nh = {
    enable = true;
    flake = "/home/${username}/ghq/github.com/h-michael/dotfiles";
  };
  programs.nix-index-database.comma.enable = true;

  programs.fish.enable = true;
  documentation.man.cache.enable = false;

  users.users.${username} = {
    uid = 1000;
    isNormalUser = true;
    group = username;
    extraGroups = [
      "wheel"
      "input"
      "uinput"
      "video"
      "audio"
      "optical"
      "cdrom"
      "ydotool"
      "i2c"
    ];
    shell = pkgs.fish;
  };

  users.groups.${username} = { };

  environment.systemPackages = with pkgs; [
    nvme-cli
    smartmontools
    gptfdisk
    parted
    pciutils
    sysstat
    ddrescue
    curl
    wget
    git
    openssh
    htop
    tmux
    vim
    # Same Neovim as the user profile (modules/nvim), for root shells.
    unstable.neovim-unwrapped
    unzip
    zip
    tree
    ripgrep
    fd
    fzf
    bat
    eza
    delta
    usbutils
    tpm2-tools
    nixfmt-tree
    brightnessctl
    playerctl
    networkmanagerapplet
    blueman
    udiskie
    hyprlock
    hypridle
    swaylock
    swayidle
    fuzzel
    swaybg
    xwayland-satellite # started by niri on demand
    vulkan-tools
    mesa
    radeontop
    ddcutil
    v4l-utils
    pipewire.jack # pw-jack wrapper for apps that need JACK
  ];

  fonts.packages = with pkgs; [
    cica-font
    noto-fonts
    noto-fonts-color-emoji
    noto-fonts-cjk-sans
    liberation_ttf
    nerd-fonts.symbols-only
    font-awesome_6
    plemoljp-nf
  ];

  system.stateVersion = "24.11";
}
