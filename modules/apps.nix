{ config, pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    # --- the three apps ---
    obsidian       # workspace 2: notes
    firefox        # workspace 3: notion + web

    # --- claude code deps ---
    nodejs_22
    nodePackages.npm
    # claude code itself: npm install -g @anthropic-ai/claude-code
  ];

  # allow obsidian (unfree)
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (pkgs.lib.getName pkg) [
      "obsidian"
    ];
}
