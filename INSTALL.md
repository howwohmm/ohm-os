# ohm os install guide — hp 245 g5

## prerequisites
- sata ssd installed (crucial mx500 500gb recommended)
- nixos minimal iso on usb stick
- internet connection (ethernet preferred for install)

## 1. bios setup
- power on, press f10 for bios
- disable secure boot (enter 4-digit code on reboot — use number row, not numpad)
- set boot order: usb first
- save and exit

## 2. boot nixos installer
- insert usb, power on, press f9 for boot menu
- select usb drive
- you'll land in a root shell

## 3. connect to wifi (if no ethernet)
```bash
nmcli device wifi connect "SSID" password "PASSWORD"
```

## 4. partition the ssd
```bash
# identify your ssd
lsblk

# partition (assuming /dev/sda)
parted /dev/sda -- mklabel gpt
parted /dev/sda -- mkpart ESP fat32 1MiB 512MiB
parted /dev/sda -- set 1 esp on
parted /dev/sda -- mkpart primary 512MiB 100%

# format efi
mkfs.fat -F 32 -n EFI /dev/sda1

# setup luks
cryptsetup luksFormat /dev/sda2
cryptsetup open /dev/sda2 cryptroot

# lvm inside luks
pvcreate /dev/mapper/cryptroot
vgcreate vg /dev/mapper/cryptroot
lvcreate -L 60G -n root vg
lvcreate -L 8G -n swap vg
lvcreate -l 100%FREE -n home vg

# format
mkfs.ext4 -L root /dev/vg/root
mkfs.ext4 -L home /dev/vg/home
mkswap -L swap /dev/vg/swap
```

## 5. mount
```bash
mount /dev/vg/root /mnt
mkdir -p /mnt/boot /mnt/home
mount /dev/sda1 /mnt/boot
mount /dev/vg/home /mnt/home
swapon /dev/vg/swap
```

## 6. generate hardware config
```bash
nixos-generate-config --root /mnt
# copy the generated hardware-configuration.nix — you'll need the uuids
cat /mnt/etc/nixos/hardware-configuration.nix
```

## 7. clone ohm-os config
```bash
nix-shell -p git
git clone https://github.com/ohm/ohm-os /mnt/home/ohm/ohm-os
# or copy from usb if no internet

# update hardware.nix with real uuids from step 6
# update the CHANGEME values in hosts/hp245g5/hardware.nix and default.nix
nano /mnt/home/ohm/ohm-os/hosts/hp245g5/hardware.nix
```

## 8. install
```bash
nixos-install --flake /mnt/home/ohm/ohm-os#ohm --no-root-passwd
```

## 9. reboot
```bash
reboot
# remove usb stick
# enter luks password at boot
# auto-login → sway starts → three apps launch
```

## 10. post-install
```bash
# install claude code
npm config set prefix ~/.npm-global
npm install -g @anthropic-ai/claude-code

# authenticate
claude auth

# symlink config for easy rebuilds
ln -s ~/ohm-os /etc/nixos/ohm-os

# set up obsidian vault
# set up git for vault sync
```

## hp 245 g5 bios quirk
if nixos bootloader doesn't appear after install:
```bash
# hp hardcodes boot path to microsoft's
# copy systemd-boot to hp's expected path
cp /boot/EFI/systemd/systemd-bootx64.efi /boot/EFI/Microsoft/Boot/bootmgfw.efi
```
or use bios "customized boot" to point to `/EFI/systemd/systemd-bootx64.efi`
