{ pkgs, ... }:

{
  # Chrome instance driven by the Hermes agent over CDP, with a
  # dedicated profile directory. Start it by hand for as long as it is
  # needed (systemctl --user start chrome-cdp); the relays that expose
  # the loopback port to the VM are bound to this unit and stop with it.
  # No Restart=: together with the bound relays, a failing Chrome was
  # restarted in a tight loop until it hit the start limit.
  systemd.user.services.chrome-cdp = {
    Unit = {
      Description = "Chrome with CDP on loopback";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      Type = "simple";
      # Wayland is selected explicitly because PrivateTmp hides the X11
      # socket.
      ExecStart = "${pkgs.google-chrome}/bin/google-chrome --remote-debugging-port=9222 --user-data-dir=%h/.local/share/chrome-cdp --no-first-run --no-default-browser-check --ozone-platform=wayland --enable-wayland-ime";
      Slice = "session.slice";

      # A CDP client can read any file Chrome can (file://) and write
      # downloads to any directory, so show Chrome an empty home with
      # only its profile and its own download directory.
      TemporaryFileSystem = "%h:mode=0700";
      BindPaths = [
        "%h/.local/share/chrome-cdp"
        "%h/Downloads/chrome-cdp:%h/Downloads"
      ];
      BindReadOnlyPaths = [ "-%h/.config/fontconfig" ];
      InaccessiblePaths = [
        "-/mnt"
        "-/run/media"
      ];
      PrivateTmp = true;
      # Without a separate user namespace, /proc/<pid>/root of the
      # user's other processes would lead back to the real home.
      PrivateUsers = true;
    };
  };

  # The bind mounts above fail when their source is missing.
  systemd.user.tmpfiles.rules = [
    "d %h/.local/share/chrome-cdp 0700 - - -"
    "d %h/Downloads/chrome-cdp 0755 - - -"
  ];
}
