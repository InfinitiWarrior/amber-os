# AmberOS live ISO

Phase 1 boots to the `amber` Bash session on TTY1. The live console has
passwordless sudo access. Use it on a trusted machine or in a VM. Hyprland
is installed but starts only if launched manually. Its existing configuration
still needs migration. Calamares is excluded from this image.

## Build

Use an up-to-date x86_64 Arch Linux host with working Pacman mirrors, an
initialized Arch keyring and network access. Install the build tools once:

```sh
sudo pacman -Syu --needed archiso base-devel dosfstools mtools shadow
```

Run the build as a regular user with subordinate UID and GID ranges in
`/etc/subuid` and `/etc/subgid`. Archiso 92 uses unprivileged user namespaces.
Allow about 20 GiB of free space for packages, staging and output.

```sh
./build.sh
```

The script prints the final path under `out/amber-os-YYYY.MM.DD-x86_64.iso`.
A successful rebuild on the same UTC date replaces that day's image.
Each build uses a fresh directory under `work/` for the local repository,
Pacman configuration and Archiso staging. Successful builds remove the
Archiso staging area. For paths containing spaces or special characters,
staging uses a private directory in `/var/tmp` so Pacman finds its hooks.
Failed builds leave the staging directory available for diagnosis.
Downloaded packages are reused from `work/cache/` and the host cache.

This is a repeatable build process using rolling Arch repositories. Package
versions and ISO contents can change between builds.

## Boot check

Attach the ISO to a new x86_64 VM as its optical drive, use UEFI with Secure
Boot disabled, enable a network adapter and select the first boot entry.
No virtual hard disk is required. At the live prompt, check:

```sh
whoami
cat /etc/os-release
findmnt /
nmcli device status
systemctl status pacman-init.service
sudo pacman -Syw --noconfirm tree
systemctl poweroff
```

Pacman key initialization may still be running when the prompt first appears.
Wait for `pacman-init.service` to finish before the download check. The
Pacman command refreshes the live databases and verifies a package download.
To test reboot, use `systemctl reboot` before the shutdown check.

On QEMU with OVMF, systemd 262 can report a failed `systemd-loop@` unit
while probing the virtual CD-ROM for partitions. In the Phase 1 boot test,
Archiso mounted the live filesystem successfully and `findmnt /` showed
the writable overlay. Check the journal if the live root fails to mount.
