# ohm os — build guide (rpi4 4gb → hp 245 g5)

## what you need

- rpi4 4gb + fresh sd card (16gb minimum)
- 128gb ssd (will become the hp's boot drive)
- usb-to-sata adapter or dock (to connect ssd to the rpi)
- internet (ethernet on the rpi is fastest)
- ~3-4 hours total

## step 1: flash raspberry pi os to sd card

on your mac:

```bash
# download raspberry pi imager
brew install --cask raspberry-pi-imager
```

open raspberry pi imager:
- device: raspberry pi 4
- os: raspberry pi os lite (64-bit) — under "raspberry pi os (other)"
- storage: your sd card

before writing, click the gear icon:
- enable ssh (use password auth)
- set username: `pi`, password: whatever you want
- set wifi if not using ethernet
- set locale to your timezone

write it. eject. put sd card in the rpi. boot it up.

## step 2: ssh into the rpi

```bash
# find the rpi on your network (or use the hostname)
ssh pi@raspberrypi.local
```

## step 3: install build dependencies

```bash
sudo apt-get update && sudo apt-get install -y \
    git gcc-x86-64-linux-gnu binutils-x86-64-linux-gnu \
    make flex bison libssl-dev bc libelf-dev \
    rsync parted dosfstools e2fsprogs \
    curl xz-utils python3 cpio
```

## step 4: clone ohm-os and build

```bash
git clone https://github.com/ohm-dreams/ohm-os.git
cd ohm-os
sudo ./build.sh
```

this takes ~3 hours. breakdown:
- kernel cross-compile: ~2-3 hrs (the slow part)
- xbps bootstrap + packages: ~20-30 min (just downloads)
- obsidian download + extract: ~5 min
- image assembly: ~10 min

the script auto-enables 4gb zram swap so your rpi doesn't oom.

go do something else. it'll finish.

## step 5: write image to the ssd

plug your 128gb ssd into the rpi via usb-to-sata adapter.

```bash
# find the ssd — it'll be /dev/sda most likely
lsblk

# write the image (replace /dev/sda if different)
sudo dd if=ohm-os.img of=/dev/sda bs=4M status=progress

# expand root partition to fill the ssd
sudo parted /dev/sda resizepart 2 100%
sudo e2fsck -f /dev/sda2
sudo resize2fs /dev/sda2
```

## step 6: hardware — put the ssd in the hp

1. flip the laptop over
2. slide battery lock, remove battery
3. remove the single phillips screw holding the optical drive, slide it out
4. remove 11 phillips screws from the bottom cover + 2 from the optical bay
5. pry bottom cover off starting from the optical bay side
6. the hdd is right there — disconnect its cable, pull it out
7. put the ssd in the hdd bracket, connect the sata cable
8. put the original 500gb hdd in a usb enclosure (or the optical bay caddy if you have one)
9. reassemble: bottom cover, screws, optical drive, battery

if you want the 500gb hdd as /home inside the laptop:
- get a 9.5mm sata optical bay caddy (~$10)
- put the hdd in the caddy
- slide it into the optical drive bay

## step 7: first boot

1. power on the hp — press f10 for bios
2. disable secure boot (type the 4-digit code using number row, not numpad)
3. save and exit
4. it should boot: uefi → luks password prompt... wait.

**the image doesn't have luks yet.** the `build.sh` creates an unencrypted image for simplicity. to add luks, use the live install method instead:

### alternative: live install with encryption

instead of dd'ing the image, boot a void linux live usb on the hp:

```bash
# download void live iso (on the rpi or your mac)
curl -LO https://repo-default.voidlinux.org/live/current/void-live-x86_64-20230628-base.iso

# write to a usb stick
sudo dd if=void-live-x86_64-20230628-base.iso of=/dev/sdX bs=4M status=progress
```

boot the hp from the usb (f9 for boot menu), then:

```bash
# mount the ohm-os ssd (which has our rootfs from dd)
# or clone the repo and run the interactive installer:
git clone https://github.com/ohm-dreams/ohm-os.git
cd ohm-os
sudo ./scripts/install-to-disk.sh /dev/sda /dev/sdb
```

this partitions both drives, sets up luks, copies the rootfs, and configures the bootloader. it'll ask you to set the encryption password.

## step 8: you're in

after reboot you see:
1. systemd-boot (instant, 0 timeout)
2. luks password prompt (type your password)
3. auto-login on tty1
4. sway starts
5. three apps launch: foot terminal, obsidian, firefox (notion)

## step 9: setup claude code

```bash
setup-claude
# then:
claude auth
```

## step 10: connect the 500gb hdd as /home

if the hdd is inside the laptop (optical bay caddy):

```bash
# it should auto-mount if labeled 'home'
# verify:
lsblk
mount | grep home

# if not mounted, format and add to fstab:
sudo mkfs.ext4 -L home /dev/sdb1
sudo mount /dev/sdb1 /home
```

if the hdd is external via usb — udiskie auto-mounts it.

## troubleshooting

**won't boot / no bootloader found:**
hp hardcodes the efi path. from a live usb:
```bash
mount /dev/sda1 /mnt
mkdir -p /mnt/EFI/Microsoft/Boot
cp /mnt/EFI/BOOT/BOOTX64.EFI /mnt/EFI/Microsoft/Boot/bootmgfw.efi
```

**wifi weak/disconnected:**
the rtl8723be has one antenna wired. try the other one:
```bash
sudo modprobe -r rtl8723be
sudo modprobe rtl8723be ant_sel=1  # try 1, then 2
```
if still bad, swap to intel ac 3165 ($10, m.2 slot under bottom cover).

**no display / black screen:**
force radeon driver instead of amdgpu:
```bash
# at boot, edit kernel cmdline (press 'e' in systemd-boot):
# add: radeon.cik_support=1 amdgpu.cik_support=0
```

**obsidian won't launch:**
```bash
# needs to run with wayland flag
obsidian --ozone-platform-hint=auto
# the launcher script already does this
```

**kernel panic / boot fails:**
the custom kernel config might be missing a driver. boot a void live usb and:
```bash
# install the void stock kernel as a fallback
mount /dev/mapper/cryptroot /mnt
mount /dev/sda1 /mnt/boot
xbps-install -R https://repo-default.voidlinux.org/current -r /mnt linux
```
