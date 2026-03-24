{ config, pkgs, ... }:

{
  # ---------- firewall ----------
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ ];
    allowedUDPPorts = [ ];
  };

  # ---------- ssh ----------
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # ---------- sudo ----------
  security.sudo.wheelNeedsPassword = true;

  # ---------- lid / sleep ----------
  services.logind = {
    lidSwitch = "suspend";
    lidSwitchExternalPower = "ignore";
  };
}
