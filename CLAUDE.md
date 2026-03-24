# ohm os

custom linux built from scratch for hp 245 g5 (amd a6-7310, 8gb ram).

## architecture
- custom kernel compiled for exact hp 245 g5 hardware (kernel/hp245g5.config)
- void linux xbps used as bootstrap tool to assemble minimal glibc rootfs
- runit init (not systemd) — 5 services: agetty, dhcpcd, iwd, dbus, sshd
- sway wayland compositor, foot terminal, firefox, obsidian appimage
- boots: uefi → systemd-boot → luks prompt → runit → autologin → sway

## hardware
- 128gb ssd = boot (efi) + luks-encrypted root
- 500gb hdd = /home (obsidian vault, projects, data)
- rtl8723be wifi with ant_sel=2 fix (or intel ac 3165 swap)
- radeon r4 via amdgpu driver (gcn 1.1)

## build
- `build.sh` — builds entire OS image on any x86_64 linux
- `scripts/install-to-disk.sh` — installs to real hardware from live usb
- `kernel/hp245g5.config` — minimal kernel config, only hp 245 g5 drivers

## key paths on the running system
- `/home/ohm/.config/sway/config` — window manager
- `/home/ohm/.config/waybar/` — status bar
- `/home/ohm/.config/foot/foot.ini` — terminal
- `/home/ohm/.local/bin/ohm-startup` — launches the three apps
- `/home/ohm/.local/bin/setup-claude` — first-boot claude code install
- `/opt/obsidian/` — extracted obsidian appimage
