#!/usr/bin/env bash
# Run only against our own trusted, freshly built ISO. No disk or loop devices.
set -euo pipefail
export LC_ALL=C
die() { echo "FAIL  $*" >&2; exit 1; }
pass() { echo "PASS  $*"; }
[[ $# == 2 || $# == 3 ]] || die "Usage: $0 ISO SCRATCH_PARENT [SIGNED_PACKAGE_WITH_ADJACENT_SIG]"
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
guest pacman -Qkk amber-live mkinitcpio-archiso
guest pacman -Ql amber-live
[[ -x $root/usr/bin/amber-prepare-target ]]
cmp "$tool" "$root/usr/lib/amber/amber-prepare-target"
cmp "$(dirname "$tool")/prepare.py" "$root/usr/lib/amber/prepare.py"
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
grep -Ev '^(amber-live|mkinitcpio-archiso) ' "$scratch/before" | diff -u - "$scratch/after"
wc -l "$scratch"/{before,after}
pass "Only two exact live packages removed, local dependency database consistent"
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
[[ -z $(find "$root/usr/lib/initcpio" -name 'archiso*' -print) ]]
grep '^HOOKS=' "$root/etc/mkinitcpio.conf"
guest pacman -Q linux linux-firmware grub efibootmgr
ls -l "$root"/usr/lib/modules/*/{vmlinuz,modules.dep}
[[ ! -e $root/boot/initramfs-linux.img && ! -e $root/boot/vmlinuz-linux ]]
pass "Live services, links, hooks and overrides gone. Kernel preserved and boot deferred"
shared | cmp - "$scratch/shared"
guest pacman -Q hyprland waybar rofi wofi kitty firefox thunar pipewire wireplumber networkmanager
guest systemctl is-enabled NetworkManager.service
for name in clipboard keybinds lock nightlight power screenshot wallpaper; do
    [[ $(stat -c '%u:%g:%a' "$root/usr/local/bin/amber-$name") == 0:0:755 ]]
done
pass "Shared content, symlinks, modes, applications, helpers and NetworkManager"
snapshot > "$scratch/after.sha"
"$tool" --target "$root" --apply
snapshot | cmp - "$scratch/after.sha"
pass "Repeat preserved content, ownership, permissions and mtimes"
if [[ $# == 3 ]]; then
    pkg=$(realpath -e "$3")
    [[ -f $pkg && -f $pkg.sig ]]
    bwrap --unshare-pid --unshare-net --ro-bind "$root" / --dev /dev --proc /proc \
        --tmpfs /run --tmpfs /tmp --ro-bind "$pkg" /tmp/package \
        --ro-bind "$pkg.sig" /tmp/package.sig --chdir / --clearenv --setenv PATH /usr/bin \
        -- pacman-key --verify /tmp/package.sig /tmp/package
    pass "Persistent keyring verified signed package offline"
fi
host_state | cmp - "$scratch/host"
sha256sum -c "$scratch/iso.sha256"
pass "Host samples and source ISO unchanged"
