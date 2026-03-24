{ config, pkgs, ... }:

{
  home.stateVersion = "24.11";

  # ---------- sway ----------
  xdg.configFile."sway/config".source = ./dotfiles/sway/config;

  # ---------- waybar ----------
  xdg.configFile."waybar/config.jsonc".source = ./dotfiles/waybar/config.jsonc;
  xdg.configFile."waybar/style.css".source = ./dotfiles/waybar/style.css;

  # ---------- foot terminal ----------
  xdg.configFile."foot/foot.ini".source = ./dotfiles/foot/foot.ini;

  # ---------- mako notifications ----------
  xdg.configFile."mako/config".source = ./dotfiles/mako/config;

  # ---------- startup script ----------
  home.file.".local/bin/ohm-startup" = {
    source = ./dotfiles/startup.sh;
    executable = true;
  };

  # ---------- shell ----------
  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    initContent = ''
      export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"

      # auto-start sway on tty1
      if [ -z "$DISPLAY" ] && [ "$XDG_VTNR" -eq 1 ]; then
        exec sway
      fi
    '';
    shellAliases = {
      c = "claude";
      rebuild = "sudo nixos-rebuild switch --flake ~/ohm-os#ohm";
      update = "nix flake update ~/ohm-os && rebuild";
    };
  };

  programs.git = {
    enable = true;
    userName = "ohm";
    userEmail = "om@ohm.quest";
  };

  programs.starship = {
    enable = true;
    settings = {
      add_newline = false;
      format = "$directory$git_branch$git_status$character";
      character = {
        success_symbol = "[>](bold white)";
        error_symbol = "[>](bold red)";
      };
      directory = {
        style = "bold #737373";
        truncation_length = 2;
      };
    };
  };
}
