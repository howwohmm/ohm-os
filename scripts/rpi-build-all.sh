#!/bin/bash
# ohm os — single-shot build script for rpi4
# paste this entire thing into the pi terminal and walk away
# takes ~3 hours, mostly kernel compile

set -euo pipefail

RED='\033[0;31m'
GRN='\033[0;32m'
DIM='\033[0;90m'
YEL='\033[0;33m'
RST='\033[0m'

log() { echo -e "${GRN}[ohm-os]${RST} $1"; }
warn() { echo -e "${YEL}[warn]${RST} $1"; }

WORK="$HOME/ohm-os-build"
ROOTFS="$WORK/rootfs"
KERNEL_VER="6.12.8"
CROSS_COMPILE="x86_64-linux-gnu-"

mkdir -p "$WORK"
cd "$WORK"

# ---------- zram swap for 4gb pi ----------
log "enabling zram swap..."
sudo modprobe zram num_devices=1 2>/dev/null || true
echo $((4 * 1024 * 1024 * 1024)) | sudo tee /sys/block/zram0/disksize >/dev/null 2>/dev/null || true
sudo mkswap /dev/zram0 2>/dev/null && sudo swapon /dev/zram0 2>/dev/null || true
log "swap: $(free -h | grep Swap | awk '{print $2}')"

# ============================================================
# PHASE 1: KERNEL
# ============================================================
log "=== phase 1/6: downloading kernel $KERNEL_VER ==="
if [[ ! -f "linux-$KERNEL_VER.tar.xz" ]]; then
    curl -LO "https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-$KERNEL_VER.tar.xz"
fi

if [[ ! -d "linux-$KERNEL_VER" ]]; then
    log "extracting kernel source..."
    tar xf "linux-$KERNEL_VER.tar.xz"
fi

cd "linux-$KERNEL_VER"

log "configuring kernel for hp 245 g5..."
make ARCH=x86_64 defconfig
# apply hp 245 g5 specific options on top of defconfig
cat >> .config << 'KCONF'
CONFIG_LOCALVERSION="-ohm"
CONFIG_SATA_AHCI=y
CONFIG_DRM_AMDGPU=y
CONFIG_DRM_AMDGPU_CIK=y
CONFIG_DRM_RADEON=m
CONFIG_BLK_DEV_DM=y
CONFIG_DM_CRYPT=y
CONFIG_CRYPTO_AES_NI_INTEL=y
CONFIG_CRYPTO_XTS=y
CONFIG_EXT4_FS=y
CONFIG_VFAT_FS=y
CONFIG_FUSE_FS=y
CONFIG_RTL_CARDS=m
CONFIG_RTL8723BE=m
CONFIG_RTLWIFI=m
CONFIG_RTLWIFI_PCI=m
CONFIG_IWLWIFI=m
CONFIG_IWLMVM=m
CONFIG_SND_HDA_INTEL=y
CONFIG_SND_HDA_CODEC_REALTEK=y
CONFIG_R8169=y
CONFIG_BT=m
CONFIG_BT_HCIBTUSB=m
CONFIG_USB_XHCI_HCD=y
CONFIG_USB_EHCI_HCD=y
CONFIG_USB_STORAGE=y
CONFIG_MMC=y
CONFIG_MMC_SDHCI=y
CONFIG_MMC_SDHCI_PCI=y
CONFIG_ZRAM=y
CONFIG_FB_EFI=y
CONFIG_FRAMEBUFFER_CONSOLE=y
CONFIG_BACKLIGHT_CLASS_DEVICE=y
CONFIG_ACPI_BATTERY=y
CONFIG_ACPI_AC=y
CONFIG_X86_ACPI_CPUFREQ=y
CONFIG_CPU_FREQ_GOV_ONDEMAND=y
CONFIG_CPU_FREQ_GOV_POWERSAVE=y
CONFIG_CPU_FREQ_GOV_PERFORMANCE=y
CONFIG_RFKILL=y
CONFIG_SENSORS_K10TEMP=m
KCONF
make ARCH=x86_64 olddefconfig

log "=== compiling kernel (this is the slow part: ~2-3 hours) ==="
log "=== started at $(date) ==="
make ARCH=x86_64 CROSS_COMPILE=$CROSS_COMPILE -j3 bzImage modules 2>&1 | tail -1

log "=== kernel done at $(date) ==="
cd "$WORK"

# ============================================================
# PHASE 2: ROOTFS
# ============================================================
log "=== phase 2/6: building rootfs ==="
mkdir -p "$ROOTFS"

# get void's static xbps
if [[ ! -f "xbps-static-latest.x86_64-musl.tar.xz" ]]; then
    log "downloading xbps package manager..."
    curl -LO "https://repo-default.voidlinux.org/static/xbps-static-latest.x86_64-musl.tar.xz"
fi
mkdir -p xbps-bin
tar xf xbps-static-latest.x86_64-musl.tar.xz -C xbps-bin 2>/dev/null || true
export PATH="$WORK/xbps-bin/usr/bin:$PATH"

REPO="https://repo-default.voidlinux.org/current"

log "installing base system..."
XBPS_ARCH=x86_64 xbps-install -S -R "$REPO" -r "$ROOTFS" -y \
    base-minimal glibc coreutils bash shadow util-linux \
    e2fsprogs dosfstools kmod procps-ng iproute2 kbd

log "installing runit..."
XBPS_ARCH=x86_64 xbps-install -R "$REPO" -r "$ROOTFS" -y \
    runit runit-void

log "installing display stack..."
XBPS_ARCH=x86_64 xbps-install -R "$REPO" -r "$ROOTFS" -y \
    mesa mesa-dri mesa-vulkan-radeon libdrm \
    wayland wayland-protocols sway swaybg swaylock swayidle \
    foot waybar mako wl-clipboard grim slurp brightnessctl \
    kanshi wlsunset xdg-utils dbus

log "installing network..."
XBPS_ARCH=x86_64 xbps-install -R "$REPO" -r "$ROOTFS" -y \
    dhcpcd wpa_supplicant iwd openssh curl wget ca-certificates

log "installing dev tools..."
XBPS_ARCH=x86_64 xbps-install -R "$REPO" -r "$ROOTFS" -y \
    git nodejs python3 neovim ripgrep fd jq htop unzip tar gzip

log "installing fonts..."
XBPS_ARCH=x86_64 xbps-install -R "$REPO" -r "$ROOTFS" -y \
    font-jetbrains-mono-ttf noto-fonts-ttf noto-fonts-emoji || warn "some fonts unavailable, continuing"

log "installing audio..."
XBPS_ARCH=x86_64 xbps-install -R "$REPO" -r "$ROOTFS" -y \
    pipewire wireplumber alsa-utils || warn "audio packages partial, continuing"

log "installing firefox..."
XBPS_ARCH=x86_64 xbps-install -R "$REPO" -r "$ROOTFS" -y firefox

# ============================================================
# PHASE 3: OBSIDIAN
# ============================================================
log "=== phase 3/6: installing obsidian ==="
mkdir -p "$ROOTFS/opt/obsidian"
OBSIDIAN_VER="1.7.7"
if [[ ! -f "Obsidian-$OBSIDIAN_VER.AppImage" ]]; then
    curl -LO "https://github.com/obsidianmd/obsidian-releases/releases/download/v$OBSIDIAN_VER/Obsidian-$OBSIDIAN_VER.AppImage"
fi
cp "Obsidian-$OBSIDIAN_VER.AppImage" "$ROOTFS/opt/obsidian/obsidian.AppImage"
chmod +x "$ROOTFS/opt/obsidian/obsidian.AppImage"
cd "$ROOTFS/opt/obsidian"
./obsidian.AppImage --appimage-extract 2>/dev/null || warn "appimage extract failed (may need x86 — will extract on first boot)"
rm -f obsidian.AppImage 2>/dev/null || true
cd "$WORK"

cat > "$ROOTFS/usr/local/bin/obsidian" << 'LAUNCHER'
#!/bin/bash
if [[ -d /opt/obsidian/squashfs-root ]]; then
    exec /opt/obsidian/squashfs-root/obsidian --ozone-platform-hint=auto "$@"
else
    exec /opt/obsidian/obsidian.AppImage --ozone-platform-hint=auto "$@"
fi
LAUNCHER
chmod +x "$ROOTFS/usr/local/bin/obsidian"

# ============================================================
# PHASE 4: INSTALL KERNEL
# ============================================================
log "=== phase 4/6: installing kernel ==="
cd "$WORK/linux-$KERNEL_VER"
make ARCH=x86_64 CROSS_COMPILE=$CROSS_COMPILE INSTALL_MOD_PATH="$ROOTFS" modules_install
mkdir -p "$ROOTFS/boot"
cp arch/x86/boot/bzImage "$ROOTFS/boot/vmlinuz"
cd "$WORK"

# ============================================================
# PHASE 5: CONFIGURE SYSTEM
# ============================================================
log "=== phase 5/6: configuring ohm os ==="

# hostname
echo "ohm" > "$ROOTFS/etc/hostname"
cat > "$ROOTFS/etc/hosts" << 'EOF'
127.0.0.1   localhost
127.0.1.1   ohm
::1         localhost
EOF

# timezone
ln -sf /usr/share/zoneinfo/Asia/Kolkata "$ROOTFS/etc/localtime"

# locale
echo "en_US.UTF-8 UTF-8" > "$ROOTFS/etc/default/libc-locales" 2>/dev/null || true

# fstab (placeholder — install script fills real UUIDs)
cat > "$ROOTFS/etc/fstab" << 'EOF'
/dev/mapper/cryptroot   /       ext4    defaults,noatime,discard    0 1
LABEL=EFI               /boot   vfat    defaults,noatime            0 2
LABEL=home              /home   ext4    defaults,noatime            0 2
/swapfile               none    swap    sw                          0 0
EOF

# wifi fix
mkdir -p "$ROOTFS/etc/modprobe.d"
echo "options rtl8723be ant_sel=2" > "$ROOTFS/etc/modprobe.d/rtl8723be.conf"

# user (can't chroot arm→x86, so write files directly)
echo "ohm:x:1000:1000::/home/ohm:/bin/bash" >> "$ROOTFS/etc/passwd"
echo "ohm:x:1000:" >> "$ROOTFS/etc/group"
echo "ohm ALL=(ALL) NOPASSWD: ALL" >> "$ROOTFS/etc/sudoers"
mkdir -p "$ROOTFS/home/ohm"

# autologin service
mkdir -p "$ROOTFS/etc/sv/agetty-tty1"
cat > "$ROOTFS/etc/sv/agetty-tty1/run" << 'EOF'
#!/bin/sh
exec agetty --autologin ohm --noclear tty1 linux
EOF
chmod +x "$ROOTFS/etc/sv/agetty-tty1/run"

# runit services
mkdir -p "$ROOTFS/etc/runit/runsvdir/default"
for svc in dhcpcd dbus sshd; do
    ln -sf "/etc/sv/$svc" "$ROOTFS/etc/runit/runsvdir/default/$svc" 2>/dev/null || true
done
ln -sf /etc/sv/agetty-tty1 "$ROOTFS/etc/runit/runsvdir/default/agetty-tty1"

# bash_profile — auto-start sway
cat > "$ROOTFS/home/ohm/.bash_profile" << 'EOF'
if [ -z "$DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    export XDG_CURRENT_DESKTOP=sway
    export MOZ_ENABLE_WAYLAND=1
    export ELECTRON_OZONE_PLATFORM_HINT=auto
    export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"
    exec sway
fi
EOF

# bashrc
cat > "$ROOTFS/home/ohm/.bashrc" << 'EOF'
alias c='claude'
alias ll='ls -la --color=auto'
alias gs='git status'
export EDITOR=nvim
export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"
export NPM_CONFIG_PREFIX="$HOME/.npm-global"
EOF

# sway config
mkdir -p "$ROOTFS/home/ohm/.config/sway"
cat > "$ROOTFS/home/ohm/.config/sway/config" << 'SWAY'
set $mod Mod4
set $term foot
output * bg #262626 solid_color
output eDP-1 resolution 1366x768 position 0,0
input type:touchpad {
    tap enabled
    natural_scroll enabled
}
input type:keyboard {
    xkb_options caps:escape
}
set $ws1 "1:code"
set $ws2 "2:notes"
set $ws3 "3:web"
assign [app_id="foot"] $ws1
assign [class="obsidian"] $ws2
assign [app_id="firefox"] $ws3
bindsym $mod+Return exec $term
bindsym $mod+q kill
bindsym $mod+Shift+e exec swaymsg exit
bindsym $mod+Shift+r reload
bindsym $mod+h focus left
bindsym $mod+j focus down
bindsym $mod+k focus up
bindsym $mod+l focus right
bindsym $mod+1 workspace $ws1
bindsym $mod+2 workspace $ws2
bindsym $mod+3 workspace $ws3
bindsym $mod+f fullscreen toggle
bindsym $mod+space floating toggle
bindsym $mod+r mode "resize"
mode "resize" {
    bindsym h resize shrink width 10px
    bindsym l resize grow width 10px
    bindsym Escape mode "default"
}
bindsym XF86AudioRaiseVolume exec wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+
bindsym XF86AudioLowerVolume exec wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
bindsym XF86AudioMute exec wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
bindsym XF86MonBrightnessUp exec brightnessctl set +5%
bindsym XF86MonBrightnessDown exec brightnessctl set 5%-
bindsym $mod+Escape exec swaylock -c 262626
default_border pixel 1
gaps inner 4
smart_gaps on
client.focused          #525252 #262626 #d4d4d4 #525252   #525252
client.unfocused        #262626 #262626 #737373 #262626   #262626
font pango:JetBrains Mono 10
bar { swaybar_command waybar }
exec swayidle -w timeout 300 'swaylock -c 262626' timeout 600 'swaymsg "output * power off"' resume 'swaymsg "output * power on"'
exec wlsunset -l 19.0 -L 72.8 -t 3500
exec mako
exec ~/.local/bin/ohm-startup
SWAY

# waybar
mkdir -p "$ROOTFS/home/ohm/.config/waybar"
cat > "$ROOTFS/home/ohm/.config/waybar/config.jsonc" << 'WAYBAR'
{
  "layer": "top", "position": "top", "height": 28,
  "modules-left": ["sway/workspaces"],
  "modules-right": ["cpu", "memory", "network", "battery", "clock"],
  "cpu": {"format": "cpu {usage}%", "interval": 5},
  "memory": {"format": "mem {percentage}%", "interval": 5},
  "network": {"format-wifi": "{essid} {signalStrength}%", "format-disconnected": "offline"},
  "battery": {"format": "{capacity}%", "format-charging": "{capacity}%+", "states": {"warning": 20, "critical": 10}},
  "clock": {"format": "{:%H:%M}"}
}
WAYBAR

cat > "$ROOTFS/home/ohm/.config/waybar/style.css" << 'CSS'
* { font-family: "JetBrains Mono"; font-size: 12px; color: #d4d4d4; border: none; min-height: 0; }
window#waybar { background-color: #1a1a1a; }
#workspaces button { padding: 0 8px; color: #737373; background: transparent; }
#workspaces button.focused { color: #d4d4d4; }
#cpu, #memory, #network, #battery, #clock { padding: 0 8px; color: #737373; }
#battery.warning { color: #e5a050; }
#battery.critical { color: #e55050; }
CSS

# foot terminal
mkdir -p "$ROOTFS/home/ohm/.config/foot"
cat > "$ROOTFS/home/ohm/.config/foot/foot.ini" << 'FOOT'
[main]
font=JetBrains Mono:size=11
pad=8x8
[colors]
background=262626
foreground=d4d4d4
regular0=262626
regular1=e55050
regular2=50e550
regular3=e5a050
regular4=5080e5
regular5=a050e5
regular6=50c8e5
regular7=d4d4d4
[scrollback]
lines=10000
FOOT

# mako
mkdir -p "$ROOTFS/home/ohm/.config/mako"
cat > "$ROOTFS/home/ohm/.config/mako/config" << 'MAKO'
font=JetBrains Mono 10
background-color=#1a1a1a
text-color=#d4d4d4
border-color=#525252
border-size=1
padding=8
default-timeout=5000
MAKO

# startup script
mkdir -p "$ROOTFS/home/ohm/.local/bin"
cat > "$ROOTFS/home/ohm/.local/bin/ohm-startup" << 'STARTUP'
#!/bin/bash
pipewire & wireplumber &
sleep 1
swaymsg "workspace 1:code" && foot &
sleep 1
swaymsg "workspace 2:notes" && obsidian &
sleep 2
swaymsg "workspace 3:web" && firefox --new-window "https://notion.so" &
sleep 1
swaymsg "workspace 1:code"
STARTUP
chmod +x "$ROOTFS/home/ohm/.local/bin/ohm-startup"

# claude code setup script
cat > "$ROOTFS/home/ohm/.local/bin/setup-claude" << 'SETUP'
#!/bin/bash
mkdir -p ~/.npm-global
npm config set prefix ~/.npm-global
npm install -g @anthropic-ai/claude-code
echo "done. run: claude auth"
SETUP
chmod +x "$ROOTFS/home/ohm/.local/bin/setup-claude"

# fix ownership (numeric since we can't chroot)
sudo chown -R 1000:1000 "$ROOTFS/home/ohm"

# ============================================================
# PHASE 6: BUILD IMAGE
# ============================================================
log "=== phase 6/6: building bootable image ==="

IMG="$WORK/ohm-os.img"
truncate -s 8G "$IMG"

sudo parted -s "$IMG" mklabel gpt
sudo parted -s "$IMG" mkpart ESP fat32 1MiB 513MiB
sudo parted -s "$IMG" set 1 esp on
sudo parted -s "$IMG" mkpart primary ext4 513MiB 100%

LOOP=$(sudo losetup -fP --show "$IMG")
sudo mkfs.fat -F32 -n EFI "${LOOP}p1"
sudo mkfs.ext4 -L root "${LOOP}p2"

MNT="$WORK/mnt"
mkdir -p "$MNT"
sudo mount "${LOOP}p2" "$MNT"
sudo mkdir -p "$MNT/boot"
sudo mount "${LOOP}p1" "$MNT/boot"

log "copying rootfs to image..."
sudo rsync -aHAX "$ROOTFS/" "$MNT/"

# bootloader
sudo mkdir -p "$MNT/boot/EFI/BOOT" "$MNT/boot/EFI/Microsoft/Boot" "$MNT/boot/loader/entries"

# use gummiboot/systemd-boot if available
if [[ -f "$MNT/usr/lib/gummiboot/gummibootx64.efi" ]]; then
    sudo cp "$MNT/usr/lib/gummiboot/gummibootx64.efi" "$MNT/boot/EFI/BOOT/BOOTX64.EFI"
    sudo cp "$MNT/usr/lib/gummiboot/gummibootx64.efi" "$MNT/boot/EFI/Microsoft/Boot/bootmgfw.efi"
elif [[ -f "$MNT/usr/lib/systemd/boot/efi/systemd-bootx64.efi" ]]; then
    sudo cp "$MNT/usr/lib/systemd/boot/efi/systemd-bootx64.efi" "$MNT/boot/EFI/BOOT/BOOTX64.EFI"
    sudo cp "$MNT/usr/lib/systemd/boot/efi/systemd-bootx64.efi" "$MNT/boot/EFI/Microsoft/Boot/bootmgfw.efi"
fi

cat << 'LOADER' | sudo tee "$MNT/boot/loader/loader.conf" > /dev/null
default ohm.conf
timeout 0
editor  no
LOADER

cat << 'ENTRY' | sudo tee "$MNT/boot/loader/entries/ohm.conf" > /dev/null
title   ohm os
linux   /vmlinuz
options root=LABEL=root rw quiet loglevel=3
ENTRY

sudo umount "$MNT/boot"
sudo umount "$MNT"
sudo losetup -d "$LOOP"

log ""
log "========================================"
log "  ohm os build complete!"
log "  image: $IMG ($(du -h "$IMG" | cut -f1))"
log "========================================"
log ""
log "next: plug ssd into pi via usb-to-sata"
log "then: sudo dd if=$IMG of=/dev/sdX bs=4M status=progress"
log ""
