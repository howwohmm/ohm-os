{ config, pkgs, ... }:

{
  # ---------- sway ----------
  programs.sway = {
    enable = true;
    wrapperFeatures.gtk = true;
  };

  # force electron apps to use wayland
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    MOZ_ENABLE_WAYLAND = "1";
    XDG_CURRENT_DESKTOP = "sway";
  };

  # ---------- xdg portal ----------
  xdg.portal = {
    enable = true;
    wlr.enable = true;
  };

  # ---------- fonts ----------
  fonts = {
    packages = with pkgs; [
      manrope
      inter
      noto-fonts
      noto-fonts-emoji
      jetbrains-mono
    ];
    fontconfig.defaultFonts = {
      sansSerif = [ "Manrope" ];
      monospace = [ "JetBrains Mono" ];
    };
  };

  # ---------- desktop packages ----------
  environment.systemPackages = with pkgs; [
    # compositor
    swaybg
    swaylock
    swayidle

    # bar + notifications
    waybar
    mako

    # utilities
    wl-clipboard
    grim         # screenshot
    slurp        # region select
    brightnessctl
    playerctl
    kanshi       # display profiles
    wlsunset     # blue light filter
    libinput-gestures

    # terminal
    foot

    # file manager (minimal)
    xdg-utils

    # theme
    adwaita-icon-theme
  ];
}
