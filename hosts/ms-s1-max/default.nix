{
  config,
  pkgs,
  username,
  inputs,
  ...
}:

{
  imports = [
    ../linux/common.nix
    ./hardware-configuration.nix
    inputs.dotfiles-private.nixosModules."ms-s1-max"
  ];

  # Use latest kernel for Strix Halo (gfx1151) VRAM fix
  # Reference: https://github.com/ROCm/ROCm/issues/5444
  boot.kernelPackages = pkgs.linuxPackages_latest;

  boot.loader.timeout = null;

  # zram: ~8 GiB of in-RAM swap. vm.swappiness is deliberately left at the
  # default here: the page cache holds the local LLM model files, so the
  # reclaim balance must not shift against it.
  zramSwap.memoryPercent = 25;

  # Keep Plasma's lock and display-off timers aligned with the Wayland sessions.
  # This desktop must not auto-suspend while connected to AC power.
  home-manager.users.${username} = {
    programs.plasma = {
      kscreenlocker.timeout = 10;
      powerdevil.AC = {
        autoSuspend.action = "nothing";
        turnOffDisplay.idleTimeout = 600;
        powerProfile = "balanced";
      };
    };

    # Chrome instance driven by the Hermes agent over CDP, with
    # a dedicated profile directory. The debugging port stays on
    # loopback; the VM reaches it through the hermes-cdp-proxy
    # relay on the tap address.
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
  };

  # Let the desktop session own idle behavior instead of logind suspending it.
  services.logind.settings.Login.IdleAction = "ignore";

  # Use systemd-boot
  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 15;
    # The TPM2 LUKS unlock below binds PCRs 0+7, which do not cover the
    # kernel command line. An editable command line would let anyone at
    # the console boot init=/bin/sh on the already unlocked disk.
    editor = false;
    consoleMode = "keep";
  };

  # I2C support for DDC/CI (external display brightness control)
  boot.kernelModules = [
    "i2c-dev"
    "mt7925e"
  ];

  # Prevent btusb from auto-binding before the TP-Link adapter is removed.
  # The boot-time workaround service loads btusb explicitly after udev rules
  # have had a chance to detach the external Realtek dongle.
  boot.blacklistedKernelModules = [ "btusb" ];

  boot.initrd = {
    kernelModules = [ "amdgpu" ];
    services.lvm.enable = true;
    # LUKS encryption with TPM2 auto-unlock (systemd initrd)
    luks.devices.cryptlvm = {
      device = "/dev/disk/by-uuid/47d5b5a8-226d-4574-bcda-0fc32efbdf59";
      crypttabExtraOpts = [ "tpm2-device=auto" ];
    };
  };

  swapDevices = [
    { device = "/dev/disk/by-uuid/fadc1b39-e7bf-4bd9-9487-7979adb5c485"; }
  ];
  boot.resumeDevice = "/dev/disk/by-uuid/fadc1b39-e7bf-4bd9-9487-7979adb5c485";

  # Workaround: Disable ASPM (Active State Power Management) for MediaTek MT7925
  #
  # ASPM can cause Bluetooth connection instability and firmware communication
  # timeouts on MT7925 Wi-Fi/Bluetooth combo chips.
  #
  # References:
  #   - https://bbs.archlinux.org/viewtopic.php?id=306366
  #   - https://forums.linuxmint.com/viewtopic.php?t=455342
  boot.kernelParams = [
    "mt7925e.disable_aspm=1"
    # Disable USB autosuspend to fix MT7925 Bluetooth connection issues
    # Workaround for br-connection-create-socket error until kernel 6.17+
    # Reference: https://forums.linuxmint.com/viewtopic.php?t=455342
    "usbcore.autosuspend=-1"
    # AMD P-State driver for better CPU power management
    # Reference: https://wiki.archlinux.org/title/CPU_frequency_scaling#amd_pstate
    "amd_pstate=active"
    # Use passthrough IOMMU for host DMA to reduce unified-memory translation overhead
    # while keeping virtualization (libvirtd) functional.
    "iommu=pt"
    # Let the GPU map system RAM through GTT, up to MemTotal - 4 GiB,
    # instead of relying on a large BIOS VRAM carve-out. The pair only
    # takes effect with the BIOS UMA frame buffer at its minimum
    # (1 GiB on this board); ttm.pages_limit is the same ceiling in 4 KiB pages.
    "amdgpu.gttsize=123337"
    "ttm.pages_limit=31574272"
  ];

  # Apple Magic Keyboard: F1-F12 as default function keys
  # fnmode: 0 = disabled, 1 = Fn key pressed = F1-F12, 2 = Fn key pressed = media keys
  boot.extraModprobeConfig = ''
    options hid_apple fnmode=2
  '';

  # Networking
  networking.hostName = "ms-s1-max";
  networking.networkmanager.enable = true;
  networking.firewall = {
    enable = true;
    extraCommands = ''
      # KDE Connect: Allow only from local and Tailscale networks

      # Local network (home WiFi, etc.)
      iptables -A nixos-fw -p tcp --dport 1714:1764 -s 192.168.0.0/16 -j nixos-fw-accept
      iptables -A nixos-fw -p udp --dport 1714:1764 -s 192.168.0.0/16 -j nixos-fw-accept
      iptables -A nixos-fw -p tcp --dport 1714:1764 -s 10.0.0.0/8 -j nixos-fw-accept
      iptables -A nixos-fw -p udp --dport 1714:1764 -s 10.0.0.0/8 -j nixos-fw-accept

      # Tailscale network
      iptables -A nixos-fw -p tcp --dport 1714:1764 -s 100.64.0.0/10 -j nixos-fw-accept
      iptables -A nixos-fw -p udp --dport 1714:1764 -s 100.64.0.0/10 -j nixos-fw-accept
    '';
  };
  # LAN game transfers are enabled on this desktop only, so the laptop
  # keeps the ports closed on outside networks.
  programs.steam.localNetworkGameTransfers.openFirewall = true;

  # Bluetooth (with MT7925 workarounds)
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        Experimental = true;
      };
      Policy = {
        AutoEnable = true;
      };
    };
  };
  # Disable TP-Link Bluetooth USB Adapter (use internal MT7925 instead)
  # USB ID: 2357:0604
  services.udev.extraRules = ''
    # Disable TP-Link Bluetooth USB Adapter
    ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="2357", ATTR{idProduct}=="0604", ATTR{authorized}="0", ATTR{remove}="1"

    # WebHID needs read-write access; explicit ownership avoids relying on uaccess ACLs.
    KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="3434", MODE="0660", GROUP="${username}"
    SUBSYSTEM=="usb", ATTR{idVendor}=="3434", MODE="0660", GROUP="${username}"

  '';

  # ddcutil udev rules for I2C device access
  services.udev.packages = [ pkgs.ddcutil ];

  # Use a Windows guest for vendor tools that require native HID ioctls.
  # USB redirection lets the guest own the HORI receiver while configuring it.
  virtualisation = {
    libvirtd = {
      enable = true;
      qemu.swtpm.enable = true;
    };
    spiceUSBRedirection.enable = true;
  };

  users.users.${username}.extraGroups = [
    "libvirtd"
    "render"
  ];

  # Keep this AC-powered desktop out of power-saver mode (which disables CPU
  # boost and caps clocks at 3.0 GHz) across Hyprland and niri sessions.
  systemd.services.power-profile-default = {
    description = "Set default AC power profile to balanced";
    after = [ "power-profiles-daemon.service" ];
    wants = [ "power-profiles-daemon.service" ];
    wantedBy = [ "graphical.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.power-profiles-daemon}/bin/powerprofilesctl set balanced";
    };
  };

  # Allow locking large GPU/NPU memory buffers (XDNA 2 NPU / amdxdna, llama.cpp --mlock).
  systemd.settings.Manager.DefaultLimitMEMLOCK = "infinity";
  security.pam.loginLimits = [
    {
      domain = username;
      type = "-";
      item = "memlock";
      value = "unlimited";
    }
  ];

  # Workaround: MediaTek MT7925 Bluetooth is soft-blocked on boot with kernel 6.12+
  #
  # Symptoms:
  #   - `rfkill list` shows "Soft blocked: yes" for Bluetooth
  #   - `bluetoothctl show` returns "No default controller available"
  #   - journalctl shows "Bluetooth: hci0: Execution of wmt command timed out"
  #
  # This service runs `rfkill unblock bluetooth` before bluetooth.service starts.
  #
  # References:
  #   - https://discourse.nixos.org/t/bluetooth-is-soft-blocked-on-startup-6-12/60222
  #   - https://bbs.archlinux.org/viewtopic.php?id=310216
  #   - https://github.com/ublue-os/bazzite/issues/3337
  systemd.services.bluetooth-rfkill-unblock = {
    description = "Unblock Bluetooth via rfkill";
    wantedBy = [ "bluetooth.service" ];
    before = [ "bluetooth.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.util-linux}/bin/rfkill unblock bluetooth";
    };
  };

  # Workaround: Reload btusb at boot to work around MT7925 init race
  #
  # The MT7925 btmtk driver has a race condition where usb_autopm_put_interface()
  # is called before the WMT event response arrives, causing intermittent
  # "wmt command timed out" failures on first initialization. Reloading btusb
  # forces a clean re-initialization that bypasses the timing-sensitive path.
  #
  # Only btusb is reloaded to avoid disrupting Wi-Fi (mt7925e is a combo driver).
  # If btusb-only reload is insufficient, mt7925e reload may also be needed.
  #
  # Candidate upstream fix (under review as of 2026-03):
  #   https://lists.infradead.org/pipermail/linux-mediatek/2025-March/090780.html
  # Reference:
  #   https://github.com/moolooite/mt7925e-bt-heal
  systemd.services.mt7925e-bt-heal = {
    description = "Reload btusb to work around MT7925 Bluetooth init race";
    before = [ "bluetooth.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      # modprobe -r may fail if btusb is not yet loaded; ignore that case
      ExecStart = "${pkgs.bash}/bin/bash -c 'for d in /sys/bus/usb/devices/*; do if [ -f \"$d/idVendor\" ] && [ -f \"$d/idProduct\" ] && [ \"$(cat \"$d/idVendor\")\" = \"2357\" ] && [ \"$(cat \"$d/idProduct\")\" = \"0604\" ] && [ -w \"$d/remove\" ]; then echo 1 > \"$d/remove\"; fi; done; ${pkgs.kmod}/bin/modprobe -r btusb || true; ${pkgs.coreutils}/bin/sleep 1; ${pkgs.kmod}/bin/modprobe btusb'";
      RemainAfterExit = true;
    };
  };

  # Navidrome music streaming server
  # Access: Tailscale only (http://<Tailscale-IP>:4533)
  services.navidrome = {
    enable = true;
    openFirewall = false; # Block access from LAN
    package = pkgs.navidrome;
    settings = {
      Address = "0.0.0.0"; # Tailscale
      Port = 4533;
      MusicFolder = "/mnt/shared/Media/Music";
      ScanSchedule = "@every 1h";
      EnableTranscodingConfig = true;
      DefaultTheme = "Dark";
    };
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [
    config.services.navidrome.settings.Port
  ];

  # TPM2 support for LUKS automatic unlock
  #
  # Allows automatic LUKS decryption using TPM2 chip, eliminating the need
  # for password input at boot (useful when Bluetooth keyboard is unavailable).
  #
  # After `make switch`, run:
  #   sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=0+7 /dev/disk/by-uuid/<uuid>
  #
  # References:
  #   - https://jnsgr.uk/2024/04/nixos-secure-boot-tpm-fde/
  #   - https://discourse.nixos.org/t/tpm2-luks-unlock-not-working/52342
  security.tpm2 = {
    enable = true;
    pkcs11.enable = true;
    tctiEnvironment.enable = true;
  };

  # AMD GPU (Strix Halo / RDNA 3.5)
  # Reference: https://wiki.nixos.org/wiki/AMD_GPU
  hardware.graphics = {
    enable = true;
    # 32-bit application support (Steam, Wine, etc.)
    enable32Bit = true;
    # OpenCL support via ROCm
    extraPackages = with pkgs; [
      rocmPackages.clr.icd
    ];
  };

  # HIP support for AMD GPU (many applications hardcode /opt/rocm/hip path)
  systemd.tmpfiles.rules = [
    "L+    /opt/rocm/hip   -    -    -     -    ${pkgs.rocmPackages.clr}"
    # swtpm-localca runs as tss and cannot create a top-level /var/lib entry.
    "d     /var/lib/swtpm-localca 0750 tss tss -"
  ];

  environment.systemPackages = with pkgs; [
    amdgpu_top
    rocmPackages.rocm-smi
    rocmPackages.rocminfo
    rocmPackages.rocprofiler
    rocmPackages.rocprofiler-sdk
    clinfo
    virt-manager
    virt-viewer
  ];
}
