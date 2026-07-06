#!/usr/bin/env bash
# amber-os archiso profile definition

iso_name="amber-os"
iso_label="AMBER_OS_$(date +%Y%m)"
iso_publisher="amber-os <https://github.com/infinitiwarrior/amber-os>"
iso_application="amber-os Live/Install ISO"
iso_version="$(date +%Y.%m.%d)"
install_dir="arch"
bootmodes=('bios.syslinux' 'uefi.systemd-boot')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '19')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/etc/gshadow"]="0:0:400"
  ["/root"]="0:0:750"
  ["/etc/sudoers.d"]="0:0:750"
  ["/etc/sudoers.d/99-wheel"]="0:0:440"
  ["/usr/local/bin/amber-setup-live-user.sh"]="0:0:755"
)