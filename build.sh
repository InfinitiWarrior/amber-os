#!/usr/bin/env bash
# Build a fresh AmberOS live image with Archiso as a regular user.
set -euo pipefail
cd -- "$(dirname -- "$(realpath -- "$0")")"
root=$PWD
die() { echo "AmberOS: $*" >&2; exit 1; }

[[ $(uname -m) == x86_64 && -e /etc/arch-release ]] || die "Use an x86_64 Arch Linux host."
(( EUID != 0 )) || die "Run ./build.sh as a regular user without sudo."
prereqs=(archiso base-devel dosfstools mtools shadow libglvnd)
if ! pacman -T "${prereqs[@]}" >&2; then
    die "Missing prerequisites listed above. Run sudo pacman -Syu --needed ${prereqs[*]}"
fi
for tool in pacman-conf mkarchiso pacstrap makepkg fakeroot repo-add mkfs.fat mcopy mksquashfs xorriso newuidmap newgidmap; do
    command -v "$tool" >/dev/null || die "Missing $tool. Check PATH and the installation of ${prereqs[*]}."
done
unshare --map-auto --map-root-user -- true || die "Enable user namespaces and configure /etc/subuid and /etc/subgid for $(id -un)."
[[ -r /etc/pacman.d/gnupg/pubring.gpg ]] || die "Initialize the host Arch keyring with pacman-key --init and pacman-key --populate archlinux."
grep -qE '^[[:space:]]*Server[[:space:]]*=' /etc/pacman.d/mirrorlist || die "Enable a server in /etc/pacman.d/mirrorlist."

# Never ship a cleanup manifest for a different installer profile.
(
    cd archiso/airootfs
    find etc/calamares etc/mkinitcpio.conf.d/archiso.conf -type f -print0 |
        LC_ALL=C sort -z | xargs -0 sha256sum |
        cmp - "$root/repo/pkgbuilds/amber-live/profile.sha256"
) || die "Review the live profile changes and refresh amber-live/profile.sha256 and its PKGBUILD checksum."

mkdir -p work/cache out
# Never reuse Archiso's completed-stage markers or stale local packages.
run=$(mktemp -d "$root/work/build.XXXXXXXX")
conf="$run/pacman.conf"
mapfile -t packages < <(awk 'NF && $1 !~ /^#/ {print $1}' archiso/packages.x86_64.amber)
(( ${#packages[@]} )) || die "Missing Amber live package list."
echo "Building Amber packages in $run"
./repo/build-repo.sh "$run/repo" "${packages[@]}"
# Refresh local packages even when their version has not changed.
cp --remove-destination -- "$run/repo/"*.pkg.tar.zst work/cache/
cp archiso/pacman.conf "$conf"
url=${run//%/%25}
url=${url//#/%23}
url=${url//\?/%3F}
cat >> "$conf" <<CONFIG

[amber]
SigLevel = Optional
Server = file://${url// /%20}/repo
CONFIG

# Pacman splits Archiso's generated HookDir on whitespace. Keep the staging
# path simple even when the checkout has spaces or sed metacharacters.
stage="$run/iso"
if [[ $stage =~ [^a-zA-Z0-9_./-] ]]; then
    temporary=$(mktemp -d /var/tmp/amber-iso.XXXXXXXX)
    stage="$temporary/iso"
fi
mkarchiso -v -r -w "$stage" -o "$run/out" -C "$conf" -p "${packages[*]}" "$root/archiso"
if [[ $stage != "$run/iso" ]]; then rmdir -- "$temporary"; fi
images=("$run/out/"*.iso)
[[ ${#images[@]} == 1 && -s ${images[0]} ]] || die "Expected one ISO in $run/out."
mv -- "${images[0]}" "$root/out/"
echo "AmberOS ISO: $root/out/${images[0]##*/}"
