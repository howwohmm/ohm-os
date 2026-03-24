#!/bin/bash
# ohm os build script
# builds a complete bootable linux system from scratch
# runs on any linux: x86_64 native or arm64 (rpi4) via cross-compile

set -euo pipefail

# ---------- config ----------
WORK="$(pwd)/build"
ROOTFS="$WORK/rootfs"
KERNEL_VER="6.12.8"
VOID_ARCH="x86_64"
VOID_REPO="https://repo-default.voidlinux.org/current"
IMG_FILE="$(pwd)/ohm-os.img"
IMG_SIZE="16G"  # rootfs partition on 128gb ssd (rest for swap + efi)

# ---------- cross-compile detection ----------
HOST_ARCH="$(uname -m)"
if [[ "$HOST_ARCH" != "x86_64" ]]; then
    CROSS=1
    CROSS_COMPILE="x86_64-linux-gnu-"
    KERNEL_MAKE_ARGS="ARCH=x86_64 CROSS_COMPILE=$CROSS_COMPILE"
else
    CROSS=0
    CROSS_COMPILE=""
    KERNEL_MAKE_ARGS=""
fi

# colors
RED='\033[0;31m'
GRN='\033[0;32m'
DIM='\033[0;90m'
YEL='\033[0;33m'
RST='\033[0m'

log() { echo -e "${GRN}[ohm-os]${RST} $1"; }
dim() { echo -e "${DIM}$1${RST}"; }
warn() { echo -e "${YEL}[warn]${RST} $1"; }
die() { echo -e "${RED}[error]${RST} $1"; exit 1; }

# ---------- preflight ----------
[[ $EUID -eq 0 ]] || die "run as root: sudo ./build.sh"
command -v xbps-install >/dev/null 2>&1 || NEED_XBPS=1

if [[ "$CROSS" -eq 1 ]]; then
    log "cross-compiling from $HOST_ARCH → x86_64"
    # check for cross-compiler
    if ! command -v x86_64-linux-gnu-gcc &>/dev/null; then
        log "installing cross-compiler toolchain..."
        if command -v apt-get &>/dev/null; then
            apt-get update && apt-get install -y gcc-x86-64-linux-gnu binutils-x86-64-linux-gnu
        elif command -v xbps-install &>/dev/null; then
            xbps-install -Sy cross-x86_64-linux-gnu
        else
            die "install x86_64-linux-gnu-gcc cross-compiler manually"
        fi
    fi
    log "cross-compiler: $(x86_64-linux-gnu-gcc --version | head -1)"

    # rpi4 4gb: enable zram swap if not already on
    if [[ "$(free -m | awk '/Mem:/{print $2}')" -lt 6000 ]]; then
        warn "low ram detected — enabling 4gb zram swap for kernel build"
        if ! swapon --show | grep -q zram; then
            modprobe zram num_devices=1 2>/dev/null || true
            echo $((4 * 1024 * 1024 * 1024)) > /sys/block/zram0/disksize 2>/dev/null || true
            mkswap /dev/zram0 2>/dev/null && swapon /dev/zram0 2>/dev/null || true
        fi
    fi
fi

mkdir -p "$WORK"

# ============================================================
# PHASE 1: custom kernel for hp 245 g5
# ============================================================
build_kernel() {
    log "phase 1: building custom kernel $KERNEL_VER"
    cd "$WORK"

    if [[ ! -d "linux-$KERNEL_VER" ]]; then
        log "downloading kernel source..."
        curl -LO "https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-$KERNEL_VER.tar.xz"
        tar xf "linux-$KERNEL_VER.tar.xz"
    fi

    cd "linux-$KERNEL_VER"
    cp ../../kernel/hp245g5.config .config

    if [[ "$CROSS" -eq 1 ]]; then
        log "cross-compiling kernel (rpi4: ~2-3 hours, grab coffee)..."
        # use nproc but cap at 3 on rpi to avoid oom
        JOBS=$(( $(nproc) < 3 ? $(nproc) : 3 ))
    else
        log "compiling kernel (15-30 min on modern hardware)..."
        JOBS="$(nproc)"
    fi

    make $KERNEL_MAKE_ARGS -j"$JOBS" bzImage modules

    log "kernel built: arch/x86/boot/bzImage"
}

# ============================================================
# PHASE 2: minimal rootfs via void linux bootstrap
# ============================================================
# void is the thinnest glibc distro. we use its package manager
# to pull exactly what we need, then throw away the package manager.
# this is NOT "installing void linux" — it's using xbps as a
# cross-compilation/bootstrap tool to assemble a custom rootfs.
build_rootfs() {
    log "phase 2: assembling minimal rootfs"
    mkdir -p "$ROOTFS"

    # bootstrap void's xbps if not on void already
    if [[ "${NEED_XBPS:-0}" == "1" ]]; then
        log "bootstrapping xbps package manager..."
        cd "$WORK"
        if [[ ! -f xbps-static-latest.x86_64-musl.tar.xz ]]; then
            curl -LO "https://repo-default.voidlinux.org/static/xbps-static-latest.x86_64-musl.tar.xz"
        fi
        mkdir -p xbps-bin
        tar xf xbps-static-latest.x86_64-musl.tar.xz -C xbps-bin
        export PATH="$WORK/xbps-bin/usr/bin:$PATH"
    fi

    log "installing base system (glibc + coreutils + bash)..."
    XBPS_ARCH=$VOID_ARCH xbps-install -S -R "$VOID_REPO" -r "$ROOTFS" -y \
        base-minimal \
        glibc \
        coreutils \
        bash \
        shadow \
        util-linux \
        e2fsprogs \
        dosfstools \
        kmod \
        procps-ng \
        iproute2 \
        iputils \
        kbd

    log "installing runit init..."
    XBPS_ARCH=$VOID_ARCH xbps-install -R "$VOID_REPO" -r "$ROOTFS" -y \
        runit \
        runit-void

    log "installing display stack..."
    XBPS_ARCH=$VOID_ARCH xbps-install -R "$VOID_REPO" -r "$ROOTFS" -y \
        mesa \
        mesa-dri \
        mesa-vulkan-radeon \
        libdrm \
        wayland \
        wayland-protocols \
        sway \
        swaybg \
        swaylock \
        swayidle \
        foot \
        waybar \
        mako \
        wl-clipboard \
        grim \
        slurp \
        brightnessctl \
        kanshi \
        wlsunset \
        xdg-utils \
        dbus

    log "installing network..."
    XBPS_ARCH=$VOID_ARCH xbps-install -R "$VOID_REPO" -r "$ROOTFS" -y \
        dhcpcd \
        wpa_supplicant \
        iwd \
        openssh \
        curl \
        wget \
        ca-certificates

    log "installing dev tools..."
    XBPS_ARCH=$VOID_ARCH xbps-install -R "$VOID_REPO" -r "$ROOTFS" -y \
        git \
        nodejs \
        python3 \
        neovim \
        ripgrep \
        fd \
        jq \
        htop \
        unzip \
        tar \
        gzip

    log "installing fonts..."
    XBPS_ARCH=$VOID_ARCH xbps-install -R "$VOID_REPO" -r "$ROOTFS" -y \
        font-manrope \
        font-jetbrains-mono-ttf \
        noto-fonts-ttf \
        noto-fonts-emoji

    log "installing audio..."
    XBPS_ARCH=$VOID_ARCH xbps-install -R "$VOID_REPO" -r "$ROOTFS" -y \
        pipewire \
        wireplumber \
        alsa-utils \
        alsa-plugins-pulseaudio

    log "installing firefox..."
    XBPS_ARCH=$VOID_ARCH xbps-install -R "$VOID_REPO" -r "$ROOTFS" -y \
        firefox

    log "base rootfs assembled"
}

# ============================================================
# PHASE 3: install obsidian (electron appimage)
# ============================================================
install_obsidian() {
    log "phase 3: installing obsidian"
    mkdir -p "$ROOTFS/opt/obsidian"

    OBSIDIAN_VER="1.7.7"
    cd "$WORK"
    if [[ ! -f "Obsidian-$OBSIDIAN_VER.AppImage" ]]; then
        curl -LO "https://github.com/obsidianmd/obsidian-releases/releases/download/v$OBSIDIAN_VER/Obsidian-$OBSIDIAN_VER.AppImage"
    fi

    cp "Obsidian-$OBSIDIAN_VER.AppImage" "$ROOTFS/opt/obsidian/obsidian.AppImage"
    chmod +x "$ROOTFS/opt/obsidian/obsidian.AppImage"

    # extract appimage so it runs without fuse
    cd "$ROOTFS/opt/obsidian"
    ./obsidian.AppImage --appimage-extract 2>/dev/null || true
    rm -f obsidian.AppImage

    # create launcher
    cat > "$ROOTFS/usr/local/bin/obsidian" << 'LAUNCHER'
#!/bin/bash
exec /opt/obsidian/squashfs-root/obsidian --ozone-platform-hint=auto "$@"
LAUNCHER
    chmod +x "$ROOTFS/usr/local/bin/obsidian"
}

# ============================================================
# PHASE 4: install custom kernel into rootfs
# ============================================================
install_kernel() {
    log "phase 4: installing custom kernel"

    cd "$WORK/linux-$KERNEL_VER"

    # install modules
    make $KERNEL_MAKE_ARGS INSTALL_MOD_PATH="$ROOTFS" modules_install

    # install kernel
    mkdir -p "$ROOTFS/boot"
    cp arch/x86/boot/bzImage "$ROOTFS/boot/vmlinuz"
    cp System.map "$ROOTFS/boot/System.map"
}

# ============================================================
# PHASE 5: configure the system
# ============================================================
configure_system() {
    log "phase 5: configuring ohm os"

    # ---------- fstab ----------
    cat > "$ROOTFS/etc/fstab" << 'FSTAB'
# ohm os fstab
# <device>                          <mount>  <type>  <options>                    <dump> <pass>
/dev/mapper/cryptroot               /        ext4    defaults,noatime,discard     0      1
UUID=CHANGEME-EFI                   /boot    vfat    defaults,noatime             0      2
/dev/disk/by-label/home             /home    ext4    defaults,noatime             0      2
/dev/mapper/vg-swap                 none     swap    sw                           0      0
FSTAB

    # ---------- hostname ----------
    echo "ohm" > "$ROOTFS/etc/hostname"
    cat > "$ROOTFS/etc/hosts" << 'HOSTS'
127.0.0.1   localhost
127.0.1.1   ohm
::1         localhost
HOSTS

    # ---------- locale ----------
    echo "en_US.UTF-8 UTF-8" > "$ROOTFS/etc/default/libc-locales"
    chroot "$ROOTFS" xbps-reconfigure -f glibc-locales 2>/dev/null || true

    # ---------- timezone ----------
    ln -sf /usr/share/zoneinfo/Asia/Kolkata "$ROOTFS/etc/localtime"

    # ---------- user ----------
    chroot "$ROOTFS" useradd -m -G wheel,video,audio,input,network -s /bin/bash ohm 2>/dev/null || true
    echo "ohm:ohm" | chroot "$ROOTFS" chpasswd
    echo "%wheel ALL=(ALL) NOPASSWD: ALL" >> "$ROOTFS/etc/sudoers"

    # ---------- autologin on tty1 ----------
    mkdir -p "$ROOTFS/etc/sv/agetty-tty1"
    cat > "$ROOTFS/etc/sv/agetty-tty1/run" << 'AUTOLOGIN'
#!/bin/sh
exec agetty --autologin ohm --noclear tty1 linux
AUTOLOGIN
    chmod +x "$ROOTFS/etc/sv/agetty-tty1/run"

    # ---------- auto-start sway from .bash_profile ----------
    cat > "$ROOTFS/home/ohm/.bash_profile" << 'PROFILE'
# auto-start sway on tty1
if [ -z "$DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    export XDG_CURRENT_DESKTOP=sway
    export MOZ_ENABLE_WAYLAND=1
    export ELECTRON_OZONE_PLATFORM_HINT=auto
    export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"
    exec sway
fi
PROFILE
    chroot "$ROOTFS" chown ohm:ohm /home/ohm/.bash_profile

    # ---------- wifi config ----------
    cat > "$ROOTFS/etc/modprobe.d/rtl8723be.conf" << 'WIFI'
# hp 245 g5: only one antenna wired. try ant_sel=1 if 2 doesn't work
options rtl8723be ant_sel=2
WIFI

    # ---------- runit services ----------
    # link enabled services
    mkdir -p "$ROOTFS/etc/runit/runsvdir/default"

    # dhcpcd (networking)
    ln -sf /etc/sv/dhcpcd "$ROOTFS/etc/runit/runsvdir/default/dhcpcd" 2>/dev/null || true

    # iwd (wifi)
    mkdir -p "$ROOTFS/etc/sv/iwd"
    cat > "$ROOTFS/etc/sv/iwd/run" << 'IWD'
#!/bin/sh
exec iwd
IWD
    chmod +x "$ROOTFS/etc/sv/iwd/run"
    ln -sf /etc/sv/iwd "$ROOTFS/etc/runit/runsvdir/default/iwd"

    # dbus (needed by sway + pipewire)
    ln -sf /etc/sv/dbus "$ROOTFS/etc/runit/runsvdir/default/dbus" 2>/dev/null || true

    # pipewire (launched per-user, not as service — handled in sway config)

    # sshd
    ln -sf /etc/sv/sshd "$ROOTFS/etc/runit/runsvdir/default/sshd" 2>/dev/null || true

    # agetty-tty1 (autologin)
    ln -sf /etc/sv/agetty-tty1 "$ROOTFS/etc/runit/runsvdir/default/agetty-tty1"

    # ---------- install dotfiles ----------
    log "installing dotfiles..."
    OHMHOME="$ROOTFS/home/ohm"

    mkdir -p "$OHMHOME/.config/sway"
    mkdir -p "$OHMHOME/.config/waybar"
    mkdir -p "$OHMHOME/.config/foot"
    mkdir -p "$OHMHOME/.config/mako"
    mkdir -p "$OHMHOME/.local/bin"
    mkdir -p "$OHMHOME/screenshots"

    cp "$(pwd)/dotfiles/sway/config"        "$OHMHOME/.config/sway/config"
    cp "$(pwd)/dotfiles/waybar/config.jsonc" "$OHMHOME/.config/waybar/config.jsonc"
    cp "$(pwd)/dotfiles/waybar/style.css"    "$OHMHOME/.config/waybar/style.css"
    cp "$(pwd)/dotfiles/foot/foot.ini"       "$OHMHOME/.config/foot/foot.ini"
    cp "$(pwd)/dotfiles/mako/config"         "$OHMHOME/.config/mako/config"

    # ---------- startup script ----------
    cp "$(pwd)/scripts/startup.sh" "$OHMHOME/.local/bin/ohm-startup"
    chmod +x "$OHMHOME/.local/bin/ohm-startup"

    # ---------- shell aliases ----------
    cat > "$OHMHOME/.bashrc" << 'BASHRC'
alias c='claude'
alias ll='ls -la --color=auto'
alias gs='git status'

export EDITOR=nvim
export VISUAL=nvim
export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"

# npm global without sudo
export NPM_CONFIG_PREFIX="$HOME/.npm-global"

# starship prompt (installed post-boot)
if command -v starship &>/dev/null; then
    eval "$(starship init bash)"
fi
BASHRC
    chroot "$ROOTFS" chown -R ohm:ohm /home/ohm

    # ---------- claude code install script (run post-boot) ----------
    cat > "$OHMHOME/.local/bin/setup-claude" << 'SETUP'
#!/bin/bash
echo "setting up claude code..."
mkdir -p ~/.npm-global
npm config set prefix ~/.npm-global
npm install -g @anthropic-ai/claude-code
echo "done. run 'claude auth' to authenticate."
SETUP
    chmod +x "$OHMHOME/.local/bin/setup-claude"
    chroot "$ROOTFS" chown -R ohm:ohm /home/ohm
}

# ============================================================
# PHASE 6: build bootable disk image
# ============================================================
build_image() {
    log "phase 6: building bootable disk image"

    # create sparse image
    truncate -s "$IMG_SIZE" "$IMG_FILE"

    # partition: 512M EFI + rest ext4
    parted -s "$IMG_FILE" mklabel gpt
    parted -s "$IMG_FILE" mkpart ESP fat32 1MiB 513MiB
    parted -s "$IMG_FILE" set 1 esp on
    parted -s "$IMG_FILE" mkpart primary ext4 513MiB 100%

    # setup loop device
    LOOP=$(losetup -fP --show "$IMG_FILE")
    log "loop device: $LOOP"

    # format
    mkfs.fat -F32 "${LOOP}p1"
    mkfs.ext4 -L root "${LOOP}p2"

    # mount and copy
    MNTDIR="$WORK/mnt"
    mkdir -p "$MNTDIR"
    mount "${LOOP}p2" "$MNTDIR"
    mkdir -p "$MNTDIR/boot"
    mount "${LOOP}p1" "$MNTDIR/boot"

    log "copying rootfs to image (this takes a few minutes)..."
    rsync -aHAX "$ROOTFS/" "$MNTDIR/"

    # ---------- bootloader (systemd-boot) ----------
    mkdir -p "$MNTDIR/boot/EFI/BOOT"
    mkdir -p "$MNTDIR/boot/EFI/systemd"
    mkdir -p "$MNTDIR/boot/loader/entries"

    # copy systemd-boot efi binary
    if [[ -f "$ROOTFS/usr/lib/systemd/boot/efi/systemd-bootx64.efi" ]]; then
        cp "$ROOTFS/usr/lib/systemd/boot/efi/systemd-bootx64.efi" "$MNTDIR/boot/EFI/BOOT/BOOTX64.EFI"
        cp "$ROOTFS/usr/lib/systemd/boot/efi/systemd-bootx64.efi" "$MNTDIR/boot/EFI/systemd/systemd-bootx64.efi"
        # hp bios quirk: also copy to microsoft's path
        mkdir -p "$MNTDIR/boot/EFI/Microsoft/Boot"
        cp "$ROOTFS/usr/lib/systemd/boot/efi/systemd-bootx64.efi" "$MNTDIR/boot/EFI/Microsoft/Boot/bootmgfw.efi"
    else
        # fallback: use gummiboot or efistub
        log "warning: systemd-boot efi not found, using efistub"
        cat > "$MNTDIR/boot/loader/entries/ohm.conf" << ENTRY
title   ohm os
linux   /vmlinuz
options root=LABEL=root rw quiet
ENTRY
    fi

    # loader config
    cat > "$MNTDIR/boot/loader/loader.conf" << LOADER
default ohm.conf
timeout 0
editor  no
LOADER

    # boot entry
    cat > "$MNTDIR/boot/loader/entries/ohm.conf" << ENTRY
title   ohm os
linux   /vmlinuz
options root=LABEL=root rw quiet loglevel=3
ENTRY

    # cleanup
    umount "$MNTDIR/boot"
    umount "$MNTDIR"
    losetup -d "$LOOP"

    log "image built: $IMG_FILE ($(du -h "$IMG_FILE" | cut -f1))"
}

# ============================================================
# MAIN
# ============================================================
log "ohm os build system"
log "target: hp 245 g5 (amd a6-7310, 8gb ram)"
log "storage: 128gb ssd (root) + 500gb hdd (home)"
log "host: $HOST_ARCH $(if [[ $CROSS -eq 1 ]]; then echo '(cross-compiling)'; else echo '(native)'; fi)"
dim "---"

build_kernel
build_rootfs
install_obsidian
install_kernel
configure_system
build_image

log ""
log "build complete."
log ""
log "to install:"
log "  1. boot any live usb on the hp 245 g5"
log "  2. dd if=ohm-os.img of=/dev/sda bs=4M status=progress"
log "  3. format the 500gb hdd: mkfs.ext4 -L home /dev/sdb1"
log "  4. reboot → auto-login → sway"
log "  5. run: setup-claude"
log ""
