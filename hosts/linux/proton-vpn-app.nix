# Proton VPN desktop app for all Linux hosts: package, autostart in
# graphical sessions, and promptless NetworkManager profile edits
# for the desktop user.
{ pkgs, username, ... }:

{
  networking.firewall.checkReversePath = "loose";

  environment.systemPackages = [ pkgs.protonvpn-gui ];

  systemd.user.services.protonvpn-app = {
    description = "Proton VPN";
    after = [ "graphical-session.target" ];
    wantedBy = [ "graphical-session.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.protonvpn-gui}/bin/protonvpn-app";
      Restart = "on-failure";
    };
  };

  # Allow the desktop user to manage system network connections
  # (e.g. VPN profiles) without an authentication prompt.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (
        action.id == "org.freedesktop.NetworkManager.settings.modify.system"
        && subject.user == "${username}"
      ) {
        return polkit.Result.YES;
      }
    });
  '';
}
