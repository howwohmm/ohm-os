# Ohm OS

Purpose-built NixOS workstation for HP 245 G5 (AMD A6-7310, 8GB RAM).

## What it does
Three apps, three workspaces:
1. **code** — foot terminal running claude code
2. **notes** — obsidian
3. **web** — firefox (notion, docs, etc)

## Architecture
- NixOS with flakes — entire OS defined in ~300 lines of nix
- Sway (wayland compositor) — tiling, no desktop environment
- Home-manager for dotfiles
- LUKS full-disk encryption
- Quiet dark theme (#262626 bg, Manrope font)

## Key commands
- `rebuild` — rebuild nixos from flake
- `update` — update flake inputs + rebuild
- `claude` or `c` — launch claude code

## Hardware-specific notes
- WiFi: rtl8723be needs `ant_sel=2` (or swap to intel ac 3165)
- GPU: radeon r4 uses amdgpu on kernel 6.19+
- Battery threshold: TLP set to 40-80% charge range
- SSD: TRIM enabled via weekly fstrim timer
