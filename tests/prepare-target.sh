#!/usr/bin/env bash
# Run only against our own trusted, freshly built ISO. No host disk or loop devices.
set -euo pipefail
export LC_ALL=C
die() { echo "FAIL  $*" >&2; exit 1; }
pass() { echo "PASS  $*"; }
(( $# >= 2 )) || die "Usage: $0 ISO SCRATCH_PARENT [SIGNED_PACKAGE [REINSTALL_PACKAGE ...]]"
if (( EUID != 0 )); then
    exec unshare --map-auto --map-root-user --mount --pid --fork --mount-proc \
        bash "$0" "$@"
fi
[[ $(awk 'NR==1 {print $2}' /proc/self/uid_map) != 0 ]] || die "Run as an ordinary user"
iso=$(realpath -e "$1")
parent=$(realpath -e "$2")
[[ -f $iso && -d $parent ]] || die "Expected ISO file and existing scratch directory"
scratch=$(mktemp -d "$parent"/amber-test.XXXXXXXX)
trap 'rm -rf --one-file-system -- "$scratch"' EXIT
root=$scratch/target
tool=$(realpath "$(dirname "$0")"/../repo/pkgbuilds/amber-live/amber-prepare-target)
sha256sum "$iso" > "$scratch/iso.sha256"
host_state() {
    sha256sum /etc/passwd /etc/pacman.conf /etc/os-release
    pacman -Q | sha256sum
    sha256sum /usr/lib/modules/*/vmlinuz
    stat -c '%d:%i %s %a %y' /boot
    if [[ -r /boot && -x /boot ]]; then
        find /boot -xdev -type f -print0 | sort -z | xargs -0 -r sha256sum
    fi
}
host_state > "$scratch/host"
lba=$(xorriso -indev "$iso" -find /arch/x86_64/airootfs.sfs -exec report_lba -- 2>/dev/null |
    awk -F, '/File data lba/{print $2+0}')
[[ $lba =~ ^[1-9][0-9]*$ ]] || die "No unique SquashFS extent"
unsquashfs -processors 3 -no-progress -o "$((2048*lba))" -d "$root" "$iso"
pass "Extracted ISO filesystem in private user namespace"
guest() {
    bwrap --unshare-pid --unshare-net --ro-bind "$root" / --proc /proc --dev /dev \
        --tmpfs /run --tmpfs /tmp --chdir / --clearenv --setenv PATH /usr/bin \
        --setenv LC_ALL C -- "$@"
}
reject() {
    if "$tool" --target "$1" --apply > "$scratch/refusal" 2>&1; then
        die "Accepted unsafe target $2"
    fi
    grep -Fq "$3" "$scratch/refusal" || { cat "$scratch/refusal"; die "wrong rejection for $2"; }
    pass "Rejected $2"
}
snapshot() {
    (cd "$root"
     find etc usr/share/amber usr/local/bin var/lib/pacman/local \
        -printf '%p %y %U:%G %m %T@ %l\n' 2>/dev/null | sort
     find etc usr/share/amber usr/local/bin var/lib/pacman/local -type f -print0 |
        sort -z | xargs -0 sha256sum) | sha256sum
}
shared() {
    (cd "$root"
     find etc/skel usr/share/amber usr/local/bin usr/lib/modules -printf '%p %y %U:%G %m %l\n' | sort
     find etc/skel usr/share/amber usr/local/bin usr/lib/modules -type f -print0 |
        sort -z | xargs -0 sha256sum) | sha256sum
}
guest pacman -Q > "$scratch/before"
guest pacman -Qkk amber-live amber-graphics calamares mkinitcpio-archiso
guest pacman -Ql amber-live
[[ -x $root/usr/bin/amber-prepare-target ]]
cmp "$tool" "$root/usr/lib/amber/amber-prepare-target"
cmp "$(dirname "$tool")/prepare.py" "$root/usr/lib/amber/prepare.py"
cmp "$(dirname "$tool")/kernel.py" "$root/usr/lib/amber/kernel.py"
reject / "host root" "canonical absolute"
reject "" "empty path" "canonical absolute"
reject . "relative path" "canonical absolute"
reject "$root/.." "parent traversal" "canonical absolute"
ln -s "$root" "$scratch/alias"
reject "$scratch/alias" "target symlink" "Not a directory"
reject "$root" "unmarked root" ".amber-install-target"
marker=$root/.amber-install-target
(umask 077; printf 'amber-install-v1 0:0\n' > "$marker")
reject "$root" "wrong designation" "invalid target designation"
printf 'amber-install-v1 %s\n' "$(stat -c '%d:%i' "$root")" > "$marker"
kernel() {
    "$tool" --target "$root" --boot-layout root-ext4 "$1"
}
reject_kernel() {
    if kernel --prepare-kernel > "$scratch/refusal" 2>&1; then
        die "Accepted $1"
    fi
    grep -Fq "$2" "$scratch/refusal" || { cat "$scratch/refusal"; die "wrong rejection for $1"; }
    pass "Rejected $1"
}
reject_kernel "unconverted live root" "run --apply"
printf 'outside\n' > "$scratch/sentinel"
ln "$scratch/sentinel" "$root/etc/escape"
reject "$root" "external hardlink" "external hardlink"
unlink "$root/etc/escape"
mv "$root/etc/sudoers.d" "$root/etc/original"
ln -s "$scratch" "$root/etc/sudoers.d"
reject "$root" "internal symlink escape" "unsafe directory /etc/sudoers.d"
unlink "$root/etc/sudoers.d"
mv "$root/etc/original" "$root/etc/sudoers.d"
mkdir "$scratch/empty"
mkdir -p "$root/mnt/nested"
mount --bind "$scratch/empty" "$root/mnt/nested"
reject "$root" "nested mount" "unmount all"
umount "$root/mnt/nested"
rmdir "$root/mnt/nested"
printf 'unexpected\n' > "$root/etc/calamares/extra.conf"
reject "$root" "unreviewed installer file" "unexpected installer"
unlink "$root/etc/calamares/extra.conf"
mkdir "$root/etc/systemd/system/getty@tty1.service.d"
override=$root/etc/systemd/system/getty@tty1.service.d/override.conf
printf '[Service]\nExecStart=/usr/bin/agetty --autologin amber\n' > "$override"
reject "$root" "unmanaged automatic login" "unexpected automatic login"
unlink "$override"
rmdir "$root/etc/systemd/system/getty@tty1.service.d"
cp -p "$root/etc/pacman.conf" "$scratch/pacman.conf"
printf '\n[amber]\nServer = file:///tmp/repo\n' >> "$root/etc/pacman.conf"
reject "$root" "temporary package repository" "unexpected pacman setting"
mv "$scratch/pacman.conf" "$root/etc/pacman.conf"
mkdir "$root/home/amber"
reject "$root" "existing live home" "live account present"
rmdir "$root/home/amber"
guest pacman -Q | cmp - "$scratch/before"
printf 'root ALL=(root) /usr/bin/true\n' > "$root/etc/sudoers.d/20-preserve"
chmod 440 "$root/etc/sudoers.d/20-preserve"
sha256sum "$root/etc/sudoers.d/20-preserve" "$scratch/sentinel" > "$scratch/preserve"
snapshot > "$scratch/dry"
"$tool" --target "$root" --dry-run
snapshot | cmp - "$scratch/dry"
pass "Read-only preflight"
shared > "$scratch/shared"
"$tool" --target "$root" --apply
guest pacman -Dk
guest pacman -Q > "$scratch/after"
grep -Ev '^(amber-live|calamares|mkinitcpio-archiso) ' "$scratch/before" | diff -u - "$scratch/after"
wc -l "$scratch"/{before,after}
pass "Only three exact live packages removed, local dependency database consistent"
guest pacman -Qkk amber-graphics
guest pacman -Q open-vm-tools
# Vendor wants are effective without an administrator's /etc enablement.
units=/usr/lib/systemd/system
guest test "$units/multi-user.target.wants/vmtoolsd.service" -ef "$units/vmtoolsd.service"
grep -Fx 'ConditionVirtualization=vmware' "$root$units/vmtoolsd.service.d/20-amber-graphics.conf"
grep -Fx 'ExecCondition=/usr/lib/amber/graphics/hyprland --vmware' "$root$units/vmtoolsd.service.d/20-amber-graphics.conf"
[[ -z $(ls -A "$root/usr/lib/amber/graphics/empty") ]]
[[ $(ls -A "$root/usr/lib/amber/graphics/kms") == libresolutionKMS.so ]]
guest test -f /usr/lib/amber/graphics/kms/libresolutionKMS.so
guest test -x /usr/lib/amber/graphics/amber-egl-check
guest test -x /usr/lib/amber/graphics/software-bin/kitty
grep -Fx 'Exec=/usr/bin/start-hyprland' "$root/usr/share/wayland-sessions/hyprland.desktop"
grep -Fx 'SessionCommand=/usr/lib/amber/graphics/wayland-session' "$root/etc/sddm.conf.d/20-amber-graphics.conf"
grep -Fx 'Hidden=true' "$root/etc/skel/.config/autostart/vmware-user.desktop"
pass "Shared graphics package, SDDM handoff, VMware KMS and user agent mask preserved"
guest visudo -c
! grep -R -E '^[^#]*NOPASSWD' "$root/etc/sudoers.d" || die "Passwordless sudo"
grep -Fx '%wheel ALL=(ALL:ALL) PASSWD: ALL' "$root/etc/sudoers.d/10-amber-admin"
! grep -q '^amber:' "$root/etc/passwd" || die "Live account"
! grep -E '^IMAGE_(ID|VERSION)=' "$root/etc/os-release" || die "ISO identity"
grep -Fx 'ID=amber-os' "$root/etc/os-release"
sha256sum -c "$scratch/preserve"
pass "Authentication, preserved unrelated sudo policy and AmberOS identity"
for tree in etc usr/lib; do
    [[ -z $(find "$root/$tree/systemd/system" \( -name 'amber-*' -o -name pacman-init.service \
        -o -name etc-pacman.d-gnupg.mount -o -name autologin.conf \) -print) ]]
    [[ ! -e $root/$tree/udev/rules.d/98-amber-archiso.rules ]]
done
[[ ! -e $root/etc/motd && ! -e $root/etc/calamares && ! -e $root/etc/mkinitcpio.conf.d/archiso.conf ]]
[[ ! -e $root/usr/bin/amber-installer && ! -e $root/usr/bin/calamares && ! -e $root/usr/share/applications/amber-installer.desktop ]]
[[ -z $(find "$root/usr/lib/initcpio" -name 'archiso*' -print) ]]
grep '^HOOKS=' "$root/etc/mkinitcpio.conf"
guest pacman -Q linux linux-firmware grub efibootmgr
ls -l "$root"/usr/lib/modules/*/{vmlinuz,modules.dep}
[[ ! -e $root/boot/initramfs-linux.img && ! -e $root/boot/vmlinuz-linux ]]
pass "Live services, links, hooks and overrides gone. Kernel preserved and boot deferred"
shared | cmp - "$scratch/shared"
guest pacman -Q hyprland waybar rofi wofi kitty firefox thunar pipewire wireplumber networkmanager sddm xorg-server
guest systemctl is-enabled NetworkManager.service
for name in clipboard keybinds lock nightlight power screenshot wallpaper; do
    [[ $(stat -c '%u:%g:%a' "$root/usr/local/bin/amber-$name") == 0:0:755 ]]
done
pass "Shared content, symlinks, modes, applications, helpers and NetworkManager"
snapshot > "$scratch/after.sha"
"$tool" --target "$root" --apply
snapshot | cmp - "$scratch/after.sha"
pass "Repeat preserved content, ownership, permissions and mtimes"
if (( $# >= 3 )); then
    pkg=$(realpath -e "$3")
    [[ -f $pkg && -f $pkg.sig ]]
    bwrap --unshare-pid --unshare-net --ro-bind "$root" / --dev /dev --proc /proc \
        --tmpfs /run --tmpfs /tmp --ro-bind "$pkg" /tmp/package \
        --ro-bind "$pkg.sig" /tmp/package.sig --chdir / --clearenv --setenv PATH /usr/bin \
        -- pacman-key --verify /tmp/package.sig /tmp/package
    pass "Persistent keyring verified signed package offline"
fi
# The installation tool remains outside the extraction after package removal.
boot=$root/boot
image=$boot/initramfs-linux.img
linux=$boot/vmlinuz-linux
if "$tool" --target / --prepare-kernel --boot-layout root-ext4 > "$scratch/refusal" 2>&1; then
    die "accepted host root for kernel preparation"
fi
grep -q 'canonical absolute' "$scratch/refusal"
if "$tool" --target "$root" --prepare-kernel > "$scratch/refusal" 2>&1; then
    die "accepted missing layout"
fi
grep -q 'boot-layout' "$scratch/refusal"
pass "Kernel mode rejects host root and requires explicit layout"
mv "$boot" "$scratch/saved-boot"
reject_kernel "missing boot directory" "No such file or directory"
ln -s "$scratch/empty" "$boot"
reject_kernel "boot symlink" "private /boot"
unlink "$boot"
mv "$scratch/saved-boot" "$boot"
mount --bind "$scratch/empty" "$boot"
reject_kernel "nested boot mount" "unmount all"
umount "$boot"
cp -p "$root/etc/fstab" "$scratch/fstab"
printf 'UUID=missing /boot ext4 defaults 0 2\n' >> "$root/etc/fstab"
reject_kernel "unmounted separate boot" "separate /boot"
mv "$scratch/fstab" "$root/etc/fstab"
src=("$root"/usr/lib/modules/*/vmlinuz)
(( ${#src[@]} == 1 ))
module_dir=$(dirname "$src")
mv "$src" "$scratch/kernel"
reject_kernel "missing kernel" "missing or ambiguous"
mv "$scratch/kernel" "$src"
mkdir "$root/usr/lib/modules/duplicate"
touch "$root/usr/lib/modules/duplicate/vmlinuz"
reject_kernel "ambiguous kernel" "missing or ambiguous"
unlink "$root/usr/lib/modules/duplicate/vmlinuz"
rmdir "$root/usr/lib/modules/duplicate"
mv "$module_dir/modules.dep" "$scratch/modules.dep"
reject_kernel "missing module index" "missing or ambiguous"
mv "$scratch/modules.dep" "$module_dir/modules.dep"
cp -p "$module_dir/pkgbase" "$scratch/pkgbase"
printf 'wrong\n' > "$module_dir/pkgbase"
reject_kernel "mismatched kernel identity" "standard linux"
mv "$scratch/pkgbase" "$module_dir/pkgbase"
ln -s "$scratch/sentinel" "$linux"
reject_kernel "boot output symlink" "empty /boot"
unlink "$linux"
[[ ! -e $image && ! -e $linux && ! -e $root/etc/mkinitcpio.conf.d/90-amber-disk.conf ]]
kernel --prepare-kernel
cmp "$src" "$linux"
guest lsinitcpio -a /boot/initramfs-linux.img > "$scratch/analysis"
head -10 "$scratch/analysis"
guest lsinitcpio -c /boot/initramfs-linux.img | grep '^HOOKS='
guest bash -euc '
    cd /tmp
    lsinitcpio -x /boot/initramfs-linux.img
    test -e init && test -f etc/initrd-release && test ! -s etc/fstab
    if grep -rIE "archiso|cow_spacesize|amber\.text|/home/|/mnt/|airootfs" etc buildconfig config; then
        exit 1
    fi
'
pass "Readable initramfs with init, empty fstab and no live or developer paths in config"
sha256sum "$linux" "$image" > "$scratch/boot.sha"
kernel --prepare-kernel
sha256sum -c "$scratch/boot.sha"
mv "$image" "$scratch/good.img"
printf 'truncated\n' > "$image"
if kernel --verify-kernel > "$scratch/refusal" 2>&1; then die "accepted damaged image"; fi
grep -q 'lsinitcpio' "$scratch/refusal"
mv "$scratch/good.img" "$image"
kernel --verify-kernel
pass "Repeat preserved both files and verify rejected corrupt initramfs"

reinstall() {
    local package=$1 name
    name=$(basename "$package")
    [[ -f $package && -f $package.sig && $name == *.pkg.tar.zst ]] || die "Expected signed package"
    # Operate solely on the disposable root. Give the guest read-only
    # access to this archive and signature, never the host package cache.
    bwrap --unshare-pid --unshare-net --bind "$root" / --dev /dev --proc /proc \
        --tmpfs /run --tmpfs /tmp --ro-bind "$package" "/tmp/$name" \
        --ro-bind "$package.sig" "/tmp/$name.sig" --chdir / --clearenv \
        --setenv PATH /usr/bin --setenv HOME /root --setenv LC_ALL C -- \
        bash -euc '
            pacman-key --verify "$1.sig" "$1"
            case "$(pacman -Qqp "$1")" in
                linux) unlink /boot/vmlinuz-linux ;;
                mkinitcpio|amd-ucode|intel-ucode) ;;
                *) exit 1 ;;
            esac
            unlink /boot/initramfs-linux.img
            pacman -U --noconfirm "$1"
            gpgconf --homedir /etc/pacman.d/gnupg --kill all
            test -s /boot/vmlinuz-linux && test -s /boot/initramfs-linux.img
        ' test "/tmp/$name"
    "$tool" --target "$root" --verify-kernel --boot-layout root-ext4
    pass "ALPM regenerated and verified boot artifacts after $name"
}
for package in "${@:4}"; do
    reinstall "$(realpath -e "$package")"
done
guest pacman -Dk
guest pacman -Q | cmp - "$scratch/after"
guest visudo -c
sha256sum -c "$scratch/preserve"
pass "Final package inventory, sudo syntax, unrelated policy and outside sentinel"

if [[ ${AMBER_DIRECT_BOOT:-0} == 1 ]]; then
    # Test-only service on the disposable root. No login, ISO or GRUB.
    # This file-backed filesystem is never mounted on the host.
    disk=$(mktemp "$scratch/root.XXXXXXXX")
    truncate -s 10G "$disk"
    unlink "$marker"
    cat > "$root/etc/systemd/system/amber-root-test.service" <<'UNIT'
[Unit]
Requires=basic.target
After=basic.target
SuccessAction=poweroff
FailureAction=poweroff
[Service]
Type=oneshot
StandardOutput=tty
TTYPath=/dev/ttyS0
ExecStart=/usr/bin/bash /etc/amber-root-test
UNIT
    cat > "$root/etc/amber-root-test" <<'SCRIPT'
set -eu
test "$(findmnt -n -o FSTYPE /)" = ext4
test "$(findmnt -n -o SOURCE /)" = /dev/vda
test "$(blkid -s UUID -o value /dev/vda)" = "$(cat /etc/expected-root-uuid)"
test ! -e /run/archiso
test -e "/usr/lib/modules/$(uname -r)/vmlinuz"
test -e /etc/sudoers.d/10-amber-admin
test ! -e /usr/bin/amber-prepare-target
test ! -e /etc/sudoers.d/99-wheel
test -e /etc/skel/.config/hypr/hyprland.lua
echo writable > /var/tmp/amber-root-proof
echo "AMBER-ROOT-PASS $(uname -r) $(findmnt -no SOURCE,FSTYPE /) $(cat /etc/expected-root-uuid)"
SCRIPT
    uuid=$(cat /proc/sys/kernel/random/uuid)
    echo "$uuid" > "$root/etc/expected-root-uuid"
    printf 'UUID=%s / ext4 defaults 0 1\n' "$uuid" > "$root/etc/fstab"
    mke2fs -q -t ext4 -m 0 -U "$uuid" -d "$root" "$disk"
    serial=$scratch/direct.log
    result=0
    timeout 240 qemu-system-x86_64 -machine q35,accel=tcg -cpu max -smp 4 -m 4G \
        -nodefaults -device VGA -display none -nic none -serial "file:$serial" -no-reboot \
        -drive "file=$disk,format=raw,if=virtio,snapshot=on" \
        -kernel "$linux" -initrd "$image" \
        -append "root=UUID=$uuid rootfstype=ext4 rw console=ttyS0 systemd.unit=amber-root-test.service" || result=$?
    if (( result != 0 )) || ! grep -aFq "AMBER-ROOT-PASS $(basename "$module_dir") /dev/vda ext4 $uuid" "$serial"; then
        tail -80 "$serial"
        die "direct-kernel boot failed ($result)"
    fi
    if grep -aq 'Failed to start .*Virtual Console Setup' "$serial"; then
        die "virtual console setup failed"
    fi
    grep -aE 'Linux version |Kernel command line:|EXT4-fs \(vda\)|Switch Root|Switching root|AMBER-ROOT-PASS|Power down' "$serial"
    pass "Direct kernel boot switched to writable UUID-selected ext4 on VirtIO without live media"
fi
host_state | cmp - "$scratch/host"
sha256sum -c "$scratch/iso.sha256"
pass "Host samples, builder kernel, boot metadata and source ISO unchanged"
