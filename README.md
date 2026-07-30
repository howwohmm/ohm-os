# ohm os

a custom linux built from scratch for the hp 245 g5 (amd a6-7310, 8gb ram).

three apps. three workspaces. nothing else.

1. **code**: foot terminal + claude code
2. **notes**: obsidian
3. **web**: firefox (notion, etc)

## what is in the box

- custom linux kernel compiled for the exact hp 245 g5 hardware
- minimal glibc userspace (no systemd, no dbus bloat beyond what sway needs)
- runit init (3 services: sway, dhcpcd, sshd)
- sway wayland compositor
- foot terminal, firefox, obsidian, node.js: prebuilt binaries, no compilation

quiet dark theme throughout. boots in <5 seconds to luks prompt, <10 seconds to sway.

## hardware

- 128gb ssd → boot + root (/)
- 500gb hdd → home (/home), obsidian vault, projects
- 8gb ram (single stick)
- amd a6-7310 (radeon r4, gcn 1.1)
- rtl8723be wifi (or intel ac 3165 swap)

## build

run on any x86_64 linux machine:

```bash
sudo ./build.sh
```

the build outputs `ohm-os.img`. dd it to the ssd.

## install

```bash
# from a live usb (any distro)
sudo dd if=ohm-os.img of=/dev/sda bs=4M status=progress
# mount hdd, format as ext4 for /home
sudo mkfs.ext4 -L home /dev/sdb1
```
