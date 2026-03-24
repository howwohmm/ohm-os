{ config, pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    # version control
    git
    gh

    # languages
    python3
    gcc
    gnumake

    # tools
    curl
    wget
    jq
    ripgrep
    fd
    htop
    neovim
    unzip
    usbutils
    pciutils

    # disk
    udiskie  # auto-mount usb/sd
  ];

  # auto-mount removable media
  services.udisks2.enable = true;

  programs.neovim = {
    enable = true;
    defaultEditor = true;
  };
}
