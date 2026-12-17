#!/usr/bin/env bash
# Boot the newest AmberOS ISO in a QEMU window: ./vm.sh [file.iso] [extra qemu options]
# While the mouse is over the window, the VM gets every key (Super shortcuts too).
# Ctrl+Alt+G switches that by hand.
set -euo pipefail
cd -- "$(dirname -- "$(realpath -- "$0")")"
die() { echo "AmberOS VM: $*" >&2; exit 1; }

iso=
if [[ ${1:-} == *.iso ]]; then
    iso=$1; shift
else
    for f in out/*.iso; do [[ -f $f && ( -z $iso || $f -nt $iso ) ]] && iso=$f; done
fi
[[ -f $iso ]] || die "No ISO found. Run ./build.sh first or pass a path."
command -v qemu-system-x86_64 >/dev/null || die "Install qemu-desktop and edk2-ovmf."
[[ -w /dev/kvm ]] || die "No access to /dev/kvm. Enable virtualization in the BIOS."

echo "Booting $iso. Keep the mouse over the window to send all keys to the VM (or press Ctrl+Alt+G)."
# The VM gets no disk, so nothing in it can reach your files and every boot is fresh.
exec qemu-system-x86_64 -name AmberOS -enable-kvm -cpu host -smp 4 -m 6G -machine q35 \
    -bios /usr/share/edk2/x64/OVMF.4m.fd \
    -device virtio-vga-gl,xres=1920,yres=1080 -display gtk,gl=on,show-menubar=off,grab-on-hover=on \
    -device qemu-xhci -device usb-tablet -device usb-kbd \
    -audiodev pipewire,id=snd -device intel-hda -device hda-duplex,audiodev=snd \
    -nic user,model=virtio-net-pci \
    -cdrom "$iso" "$@"
