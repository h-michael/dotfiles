{
  config,
  pkgs,
  lib,
  inputs,
  hostName ? "darwin",
  ...
}:

{
  imports = [
    ./common.nix

    # Linux-specific modules
    ../modules/hyprland
    ../modules/niri
    ../modules/waybar
    ../modules/rofi
    ../modules/fuzzel
    ../modules/dunst
    ../modules/swaylock
    ../modules/theme
    ../modules/systemd
    ../modules/fcitx5
    ../modules/fontconfig
    ../modules/plasma
    ../modules/scripts-linux
    ../modules/vscode
    ../modules/satty
    ../modules/chrome-cdp
  ];

  programs.mise.globalConfig.tools = {
    "npm:@earendil-works/pi-coding-agent" = "latest";
  };

  # Linux-specific packages
  home.packages = with pkgs; [
    dash
    tcsh
    ksh
    mksh
    elvish
    nushell
    xonsh

    # Terminals
    ghostty
    kitty

    # Development tools
    clang # C/C++ compiler (needed for Rust/C toolchains)
    gdb # GNU debugger
    watchman # File watching service

    # Language Servers
    pkgs.upkeep.arduino-language-server
    omnisharp-roslyn # C# (Unity)

    # Container tools
    lazydocker # Docker TUI
    dive # Docker image layer analyzer
    trivy # Container security scanner
    ctop # Container metrics (top-like interface)

    # Network diagnostics
    iputils # ping
    traceroute

    # Performance analysis
    valgrind # Memory debugger and profiler
    strace # System call tracer

    # Development GUI
    bruno # API client (Postman alternative, Git-friendly)
    dbeaver-bin # Database management tool
    wireshark # Network protocol analyzer

    # Browsers & media
    (google-chrome.override {
      commandLineArgs = [
        "--ozone-platform=wayland"
        "--enable-wayland-ime"
      ];
    })

    # media
    vlc
    obs-studio

    # File management
    kdePackages.dolphin # KDE file manager

    # AI & productivity
    pkgs.unstable.opencode # AI coding agent (unstable version)
    (lib.mkIf (hostName != "t495s") pkgs.upkeep.deepseek-harness) # DeepSeek Harness (dsh, managed via nix-upkeep)
    pkgs.unstable.antigravity-ide-fhs
    pkgs.unstable.antigravity-cli
    pkgs.unstable.antigravity-hub # Antigravity 2.0 app (binary: antigravity)
    obsidian # Knowledge base and note-taking
    enpass # Password manager

    # Communication
    discord
    (vesktop.override {
      withMiddleClickScroll = true; # Enable middle-click autoscroll
    })
    slack
    kdePackages.kdeconnect-kde # Android integration (file sharing, notifications, clipboard sync)

    # Audio
    pavucontrol # PipeWire/PulseAudio GUI
    sound-theme-freedesktop # System sound files

    # Music production
    asunder # GTK CD ripper (fast, CDDB support)
    picard # MusicBrainz tag editor (automatic tagging, metadata fetch)
    kid3 # Audio tag editor (batch editing, lyrics support)
    whipper # Accurate CD ripper (AccurateRip verification, slow)
    cdparanoia # CD ripping engine
    lame # MP3 encoder
    flac # FLAC encoder

    # Unity development
    unityhub # Unity installer and project manager
    dotnet-sdk_8 # .NET SDK for C# development
    mono # Required by some Unity tools

    # Game development
    godot_4 # Godot Engine 4.x

    # Hyprland/Wayland
    rofi
    waybar
    wl-clipboard # Clipboard (wl-copy, wl-paste)
    grim # Screenshot
    slurp # Region selection for screenshots
    satty # Screenshot annotation/editor
    hyprpicker # Freeze screen during region captures
    (tesseract5.override {
      enableLanguages = [
        "eng"
        "jpn"
      ];
    }) # OCR for text capture
    zbar # QR code decoding (zbarimg)
    wf-recorder # Screen recording
    cliphist # Clipboard history manager
    wev # Event viewer (debug)
    wlr-randr # Display configuration (like xrandr)
    imv # Image viewer for Wayland
    wdisplays # GUI display configuration
    libnotify # notify-send for notifications
    wtype # Wayland keyboard input tool
  ];

  # Cursor theme
  home.pointerCursor = {
    enable = true;
    name = "breeze_cursors";
    package = pkgs.kdePackages.breeze;
    size = 24;
    gtk.enable = true;
  };

  # GTK/Qt theme settings are in modules/theme
  # fcitx5 im-module settings are in modules/fcitx5

  # Linux-specific XDG settings
  xdg.desktopEntries = {
    # Custom Chrome entry with 2-finger gestures
    google-chrome-touchpad = {
      name = "Google Chrome (2-finger gestures)";
      genericName = "Web Browser";
      icon = "google-chrome";
      exec = "google-chrome-stable --ozone-platform=wayland --enable-features=TouchpadOverscrollHistoryNavigation --enable-wayland-ime %U";
      terminal = false;
      categories = [
        "Network"
        "WebBrowser"
      ];
      mimeType = [
        "text/html"
        "text/xml"
        "application/xhtml+xml"
        "application/pdf"
        "application/rdf+xml"
        "application/rss+xml"
        "application/xhtml_xml"
        "application/xml"
        "image/gif"
        "image/jpeg"
        "image/png"
        "image/webp"
        "x-scheme-handler/http"
        "x-scheme-handler/https"
      ];
    };
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = "google-chrome-touchpad.desktop";
      "x-scheme-handler/http" = "google-chrome-touchpad.desktop";
      "x-scheme-handler/https" = "google-chrome-touchpad.desktop";
      "x-scheme-handler/about" = "google-chrome-touchpad.desktop";
      "x-scheme-handler/unknown" = "google-chrome-touchpad.desktop";
    };
  };
}
