# Preparing an offline AmberOS root

Phase 3B converts a **fresh, trusted Phase 3B SquashFS extraction** before
any permanent user, filesystem, boot or login configuration. This interface
does not partition, format, install GRUB, start services or create users.
No systemd unit or Archiso boot hook invokes it.

## Installer contract

Use the running ISO's `/usr/bin/amber-prepare-target` as root. The source
entry point is `repo/pkgbuilds/amber-live/amber-prepare-target`. Always run
it from outside the target. Its target copy is removed by Pacman.

1. Authenticate the installation media. Unpack the pristine
   `arch/x86_64/airootfs.sfs` preserving owners, modes, links and metadata.
   A running overlay, an older ISO and existing installations are unsupported.
   This procedure runs binaries from the image. Only use trusted media.
2. The caller must exclusively own the offline root and its parent directory
   throughout this job. Use a fresh private staging directory or a newly
   mounted target root. Check the expected device and extraction result in
   the installer before designating it. No nested mounts, including ESP,
   boot, proc, dev, sys, run or home. Defer those mounts or unmount and
   restore them around this job. Use a canonical absolute path with only
   ASCII letters, digits, dot, underscore, plus and hyphen in each component.
3. After successful unpacking, create the designation **once**. Use the root
   descriptor retained by the installer for the verified destination. Example
   Python for an installer job with that descriptor and its absolute path
   already known follows.

```python
import os
import subprocess

def prepare_unpacked_root(root_fd, target):
    info = os.fstat(root_fd)
    if os.path.samestat(info, os.stat("/")) or not os.path.samestat(info, os.stat(target)):
        raise ValueError("unexpected installation root")
    marker = ".amber-install-target"
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW
    with os.fdopen(os.open(marker, flags, 0o600, dir_fd=root_fd), "w") as stream:
        stream.write(f"amber-install-v1 {info.st_dev}:{info.st_ino}\n")
    for action in ("--dry-run", "--apply"):
        subprocess.run(["/usr/bin/amber-prepare-target", "--target", target, action], check=True)
    os.unlink(marker, dir_fd=root_fd)
```

The marker is an explicit opt-in bound to the directory's device and inode.
It is not proof of authenticity. Keep it through validation and any repeats.
The caller removes it only after successful handoff. Never generate one for
an arbitrary user-supplied path. A later Calamares job should use its
verified unpack destination, pass an argv array directly, capture stdout
and stderr, and stop the installation on any nonzero exit.

For an already designated root the complete command interface is

```sh
amber-prepare-target --target "$target" --dry-run
amber-prepare-target --target "$target" --apply
```

Exit 0 means the selected operation succeeded. Exit 2 indicates invalid CLI
arguments. Treat all other nonzero statuses as failures. Dry run uses a
read-only bind and validates the input state. Apply repeats that preflight,
revalidates inside a writable sandbox, converts, then checks the result.
A successful repeat validates the prepared state and skips mutations.
An interrupted Pacman transaction or incomplete conversion requires stopping,
saving diagnostics and discarding the disposable extraction. There is no
cross-file rollback or in-place repair. Never continue to installed boot on
an incomplete target.

The launcher walks the path with directory descriptors and no symlink
following, refuses root aliases, checks ownership and the marker, locks the
directory, checks mountinfo and counts hardlinks. Bubblewrap mounts only
the pinned target as the filesystem root with fresh proc, dev, run and tmp
and private PID, IPC, network and UTS namespaces. Absolute image links stay
inside that root. The lock is advisory. Concurrent writers, hostile images
and mount changes during the job are outside the contract.

## Ownership and effects

| Owner | Live image | Prepared root |
|---|---|---|
| `amber-live` | `/usr/lib/amber` setup, VMware launcher, EGL probe, preparation code and manifest, `/usr/bin/amber-prepare-target` | Removed by Pacman |
| `amber-live` | Vendor units and wants under `/usr/lib/systemd/system`, TTY1 autologin, TTY7 desktop, user setup, Pacman init and tmpfs keyring | Removed together, ordinary getty remains |
| `amber-live` | `/etc/motd`, `/etc/sudoers.d/99-wheel`, `/usr/lib/udev/rules.d/98-amber-archiso.rules` | Removed, authenticated wheel policy in `10-amber-admin` mode 0440 |
| `mkinitcpio-archiso` | Archiso hooks and install scripts | Removed by Pacman |
| Archiso profile | `/etc/mkinitcpio.conf.d/archiso.conf` and `/etc/calamares` templates | Only manifest-matched files removed |
| Archiso build | `IMAGE_ID`, `IMAGE_VERSION`, temporary local repository and build hooks | Strip image fields, reject leaked build config |
| Shared defaults | Kernel, firmware, desktop, `/etc/skel`, `/usr/share/amber`, `/usr/local/bin/amber-*`, networking, audio and OS identity | Retained |

The vendor `.target.wants` links pull in all three live services even
when `systemctl list-unit-files` reports them as disabled. Check target
dependencies and runtime state. A local `systemctl disable` alone cannot
remove package-owned vendor dependencies. Conversion removes the links
and units together. The recovery entry still uses `amber.text`.

The package manager checks the local dependency database and the two
packages' file metadata. The removal is an explicit `pacman -R` transaction.
A temporary hook override in private `/run` defers only
`90-mkinitcpio-install.hook` until the proper boot filesystem is mounted.
The target retains Arch's disk-root mkinitcpio defaults. A fresh persistent
keyring is generated with `pacman-key --init` and
`pacman-key --populate archlinux` using the target keyring package.
The existing official HTTPS mirrors and required package signatures remain.
The check accepts today's core and extra configuration. Coordinate any
future signed Amber repository policy with Developer 3 before extending it.
Refresh package databases as part of a complete upgrade once online.

A locked root, ordinary password-authenticated login and authenticated
wheel sudo are the baseline. Create the permanent user and credentials
later. Keep unrelated sudo policy. No graphical display manager is selected.

When changing Calamares templates or the live mkinitcpio override, review
the removal scope and regenerate the profile manifest from the repository
root. Refresh the corresponding PKGBUILD checksum. The build compares
the profile against this manifest before packaging.

```sh
(cd archiso/airootfs && find etc/calamares etc/mkinitcpio.conf.d/archiso.conf -type f -print0 |
    LC_ALL=C sort -z | xargs -0 sha256sum) > repo/pkgbuilds/amber-live/profile.sha256
```

## Repeatable disposable test

On the Arch builder, run as an ordinary user with subordinate IDs, Bubblewrap,
xorriso, squashfs-tools and sufficient space for an expanded SFS. Supply
a trusted ISO built from this checkout, an existing scratch parent and
optionally an official cached package with a sibling `.sig`.

```sh
./tests/prepare-target.sh "$iso" "$scratch_parent" "$signed_package"
```

The test creates and removes a unique scratch directory, uses mapped root,
exercises negative inputs, checks the package inventory, sudo, desktop,
service links, content, signed package and repeatability, and verifies the
source hash again. It never accepts a pre-existing extraction as a test target.

## Phase 3C and 3D handoff

For the first plain disk-root UEFI VM, confirm storage and mount ordering
before the offline job. After preparation restore the intended mounts,
write target fstab using filesystem identities, configure hostname, hosts,
locale, machine ID, login and users. Validate the kernel release against
`/usr/lib/modules/<release>/pkgbase` and `modules.dep`. In the **future
target chroot** place that release's `vmlinuz` as `/boot/vmlinuz-linux`,
refresh module dependencies and run `mkinitcpio -p linux` using
`/etc/mkinitcpio.d/linux.preset`. Inspect the image with `lsinitcpio`.
Require the actual storage and filesystem drivers. Reject Archiso hooks,
ISO UUID, overlay and live command-line options. Encryption, LVM, RAID
and separate boot layouts require explicit policy before supporting them.

In a later disposable UEFI VM with its own NVRAM and ESP mounted at
`/boot/efi`, use GRUB's x86_64-efi target, that EFI directory and boot ID
AmberOS. Generate `/boot/grub/grub.cfg` with grub-mkconfig, verify the
root UUID, EFI file, NVRAM entry and kernel paths, then boot twice with
the ISO disconnected. Verify persistent authentication, keyring, networking
and clean systemd state. No such bootloader operations run in Phase 3B.

Reference manuals for [Bubblewrap](https://man.archlinux.org/man/bwrap.1.en),
[Pacman](https://man.archlinux.org/man/pacman.8.en),
[pacman-key](https://man.archlinux.org/man/pacman-key.8.en),
[mkinitcpio](https://man.archlinux.org/man/mkinitcpio.8.en)
and [grub-install](https://man.archlinux.org/man/grub-install.8.en).
