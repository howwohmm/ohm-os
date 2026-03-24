{ config, pkgs, ... }:

{
  imports = [
    ./hardware.nix
    ../../modules/desktop.nix
    ../../modules/apps.nix
    ../../modules/dev.nix
    ../../modules/security.nix
  ];

  # ---------- boot ----------
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.timeout = 0; # skip menu, hold space to show
  boot.plymouth.enable = true;

  # luks — uuid filled at install time
  boot.initrd.luks.devices."cryptroot" = {
    device = "/dev/disk/by-uuid/CHANGEME";
    allowDiscards = true;
  };

  # ---------- kernel ----------
  boot.kernelPackages = pkgs.linuxPackages_latest;
  # on kernel 6.19+, amdgpu loads by default for GCN 1.1
  # if on older kernel, uncomment:
  # boot.kernelParams = [ "radeon.cik_support=0" "amdgpu.cik_support=1" ];

  # ---------- hardware ----------
  hardware.graphics.enable = true;
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = false;

  # ---------- networking ----------
  networking.hostName = "ohm";
  networking.networkmanager.enable = true;

  # ---------- locale ----------
  time.timeZone = "Asia/Kolkata";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "us";

  # ---------- audio ----------
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };

  # ---------- power ----------
  services.tlp = {
    enable = true;
    settings = {
      CPU_SCALING_GOVERNOR_ON_AC = "performance";
      CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
      START_CHARGE_THRESH_BAT0 = 40;
      STOP_CHARGE_THRESH_BAT0 = 80;
    };
  };
  services.fstrim.enable = true; # weekly trim for ssd

  # ---------- login ----------
  services.getty.autologinUser = "ohm";

  # ---------- user ----------
  users.users.ohm = {
    isNormalUser = true;
    extraGroups = [ "wheel" "video" "networkmanager" "input" "audio" ];
    shell = pkgs.zsh;
  };
  programs.zsh.enable = true;

  # ---------- nix ----------
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfree = true;

  system.stateVersion = "24.11";
}
