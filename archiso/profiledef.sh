#!/usr/bin/env bash
# amber-os archiso profile definition

iso_name="amber-os-live-vmfix"
iso_label="AMBER_OS_$(date -u -d "@${SOURCE_DATE_EPOCH}" +%Y%m)"
iso_publisher="amber-os <https://github.com/infinitiwarrior/amber-os>"
iso_application="AmberOS Graphical Live ISO"
iso_version="$(date -u -d "@${SOURCE_DATE_EPOCH}" +%Y.%m.%d)"
install_dir="arch"
bootmodes=('bios.syslinux' 'uefi.systemd-boot')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '10')
file_permissions=(
  ["/usr/local/bin/amber-power"]="0:0:755"
  ["/usr/local/bin/amber-alerts"]="0:0:755"
  ["/usr/local/bin/amber-clipboard"]="0:0:755"
  ["/usr/local/bin/amber-keyboard"]="0:0:755"
  ["/usr/local/bin/amber-keybinds"]="0:0:755"
  ["/usr/local/bin/amber-lock"]="0:0:755"
  ["/usr/local/bin/amber-nightlight"]="0:0:755"
  ["/usr/local/bin/amber-screenshot"]="0:0:755"
  ["/usr/local/bin/amber-wallpaper"]="0:0:755"
  ["/root"]="0:0:750"
  ["/etc/sudoers.d"]="0:0:750"
  ["/etc/sudoers.d/99-wheel"]="0:0:440"
)
