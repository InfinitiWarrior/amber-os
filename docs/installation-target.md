# Preparing an offline AmberOS root

Use a **fresh, trusted SquashFS extraction from the same ISO**. Phase 3B
removes live behavior. Phase 3C builds and validates the disk kernel and
initramfs before credentials and bootloader setup. This interface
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
    command = ["/usr/bin/amber-prepare-target", "--target", target]
    layout = ["--boot-layout", "root-ext4"]
    for args in (["--dry-run"], ["--apply"], ["--prepare-kernel", *layout],
                 ["--verify-kernel", *layout]):
        if not os.path.samestat(info, os.stat(target)):
            raise ValueError("installation root changed")
        subprocess.run(command + args, check=True)
    os.unlink(marker, dir_fd=root_fd)
```

The marker is an explicit opt-in bound to the directory's device and inode.
It is not proof of authenticity. Keep it through validation and any repeats.
The caller removes it only after successful handoff. Never generate one for
an arbitrary user-supplied path. The Calamares job must use its
verified unpack destination, pass an argv array directly, capture stdout
and stderr, and stop the installation on any nonzero exit.

For an already designated root the complete command interface is

```sh
amber-prepare-target --target "$target" --dry-run
amber-prepare-target --target "$target" --apply
amber-prepare-target --target "$target" --prepare-kernel --boot-layout root-ext4
amber-prepare-target --target "$target" --verify-kernel --boot-layout root-ext4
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
| `amber-live` | Live launcher and setup, preparation code and manifest, `/usr/bin/amber-prepare-target` | Removed by Pacman |
| `amber-graphics` | `/usr/lib/amber/graphics/` selector and EGL probe, SDDM Wayland session wrapper, VMware KMS service policy and user-agent mask | Preserved on disk with `open-vm-tools`. No login privileges. |
| `amber-live` | Vendor units and wants under `/usr/lib/systemd/system`, TTY1 autologin, TTY7 desktop, user setup, Pacman init and tmpfs keyring | Removed together, ordinary getty remains |
| `amber-live` | `/etc/motd`, `/etc/sudoers.d/99-wheel`, `/usr/lib/udev/rules.d/98-amber-archiso.rules` | Removed, authenticated wheel policy in `10-amber-admin` mode 0440 |
| `amber-live` | Install AmberOS launcher, privileged helper, Polkit rule and action, `amberinstall` jobs | Removed from the target while the ISO continues running |
| `calamares` | Installer executable, modules and resources | Removed in the same transaction, without recursive dependency removal |
| `mkinitcpio-archiso` | Archiso hooks and install scripts | Removed by Pacman |
| Archiso profile | `/etc/mkinitcpio.conf.d/archiso.conf` and `/etc/calamares` templates | Only manifest-matched files removed |
| Archiso build | `IMAGE_ID`, `IMAGE_VERSION`, temporary local repository and build hooks | Strip image fields, reject leaked build config |
| Shared defaults | Kernel, firmware, desktop, `/etc/skel`, `/usr/share/amber`, `/usr/local/bin/amber-*`, networking, audio and OS identity | Retained |

The vendor `.target.wants` links pull in all three live services even
when `systemctl list-unit-files` reports them as disabled. Check target
dependencies and runtime state. A local `systemctl disable` alone cannot
remove package-owned vendor dependencies. Conversion removes the links
and units together. The recovery entry still uses `amber.text`.

The package manager checks the local dependency database and the three
packages' file metadata. The removal is an explicit `pacman -R` transaction.
A temporary hook override in private `/run` defers only
`90-mkinitcpio-install.hook` until the proper boot filesystem is mounted.
Phase 3B retains Arch's base mkinitcpio configuration. A fresh persistent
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

## Kernel actions

The only supported layout is a plain ext4 root with its own ordinary
`/boot` directory. The caller must verify that the intended root is mounted
or use a disposable ext4 staging tree. The tool checks the filesystem,
designation and directory identity. It cannot infer the selected disk from
an arbitrary directory. Defer the ESP mount until after both kernel actions.
A missing boot directory, symlink, nested mount, separate boot fstab entry,
nonempty initial boot directory or unknown preset stops the job.

`--prepare-kernel` requires successful conversion and repeats read-only
preflight before writing. It discovers the sole installed kernel under
`/usr/lib/modules`, checks Pacman ownership, package contents, pkgbase,
bzImage release and module metadata, then runs the target's
`depmod -a <release>`. It feeds the relative package path
`usr/lib/modules/<release>/vmlinuz` to the target's
`/usr/share/libalpm/scripts/mkinitcpio install` from the target root.
That is the NeedsTargets interface of Arch's installed
`90-mkinitcpio-install.hook`. It copies the kernel and runs
`mkinitcpio -p linux` using the existing default preset. Review this adapter
if the package changes its hook interface. There is no host kernel
selection or online package requirement.

The target-only file `/etc/mkinitcpio.conf.d/90-amber-disk.conf` selects

```bash
HOOKS=(base systemd microcode modconf keyboard sd-vconsole block filesystems fsck)
```

With no hardware filtering, the default image covers both microcode vendors
and generic storage. Graphics drivers load from the real root. The current
preset has a single active image. Its commented fallback would omit
`autodetect`, which is already absent. Keep the vendor preset and Pacman
hooks in place for upgrades. Archiso empties the SFS boot directory,
including standalone microcode images. Early microcode comes from the
firmware trees in the target. Reinstalling the signed microcode packages
also restores their standalone files.

`--verify-kernel` binds read-only and requires the completed disk policy.
It compares `/boot/vmlinuz-linux` to the package source. It inspects
`/boot/initramfs-linux.img` via lsinitcpio, including the active hooks,
module release, systemd switch-root support, filesystem checker and
microcode. Drivers may be built in or packaged in the image. Generic
filesystem drivers can include OverlayFS and SquashFS. There is no live
discovery or live root requirement.

A repeat validates the existing pair without rewriting it. On a handled
initial generation failure the worker removes the new pair and drop-in.
An incomplete or changed target must be discarded and extracted again.
Keep both actions before user creation and the final login policy.

## Repeatable disposable test

On the Arch builder, run as an ordinary user with subordinate IDs, Bubblewrap,
xorriso, squashfs-tools and ext4 scratch space for an expanded SFS. Supply
a trusted ISO built from this checkout, an existing scratch parent and
optionally an official cached package with a sibling `.sig`.

```sh
./tests/prepare-target.sh "$iso" "$scratch_parent" "$signed_package"
```

The test creates and removes a unique scratch directory, uses mapped root,
exercises negative inputs, checks the package inventory, sudo, desktop,
service links, content, signed package and repeatability, and verifies the
source hash again. It never accepts a pre-existing extraction as a test target.

The suite also exercises kernel actions and rejects a corrupted image.
After the signature probe package you may pass signed cached linux,
mkinitcpio and microcode archives with matching adjacent signatures. Each
is installed only in the disposable target after removing its generated
boot output. Finish at the original installed versions. For an optional
direct boot use QEMU, e2fsprogs, 4 GiB guest RAM and room for an additional
10 GiB virtual filesystem file.

```sh
AMBER_DIRECT_BOOT=1 ./tests/prepare-target.sh "$iso" "$scratch_parent"
```

This populates a private regular file with the prepared root, sets a
test-only UUID fstab and service, and boots QEMU via `-kernel` and
`-initrd` on a VirtIO snapshot. The service checks the UUID, ext4 root,
release, installed files and write access, then powers off. This bypasses
firmware boot selection and GRUB. It exercises no normal login or desktop
on the installed side.

## Phase 3D Calamares handoff

The [sequence](../archiso/airootfs/etc/calamares/settings.conf) uses
[Amber Python jobs](../repo/pkgbuilds/amber-live/main.py) at six boundaries.
Only run the installer in a disposable UEFI VM with a new virtual disk.
The live helper uses Polkit and the active local amber session's Wayland
socket. It creates a private mount namespace so failed jobs cannot leave
mounts attached to the live desktop. This does not undo disk writes.

1. The [Calamares patch](../repo/pkgbuilds/calamares/amber.patch) passes the
   explicit erase choice to preflight. Reject missing media, BIOS, busy,
   undersized or nonempty disks before the partition jobs. Record the
   kernel disk sequence number. Only the normal ISO mount is supported.
2. Check both new GPT partitions against the selected device and UUIDs.
   Mount ext4 alone and extract with `unsquashfs`. This replaces the
   usual mount-before-unpack sequence, which would add child mounts too
   early. Run the keyboard job, then the four operations above. Release
   the marker only on success and unmount the root.
3. Let `mount` restore the root, ESP and runtime mounts. Verify them before
   applying permanent settings. Enable NetworkManager and SDDM on the
   target only. The existing wheel policy requires the user password.
4. Skip a duplicate `initcpio` job. Calamares 3.3.14's
   [InitcpioJob](https://github.com/calamares/calamares/blob/v3.3.14/src/modules/initcpio/InitcpioJob.cpp)
   invokes the target preset but leaves kernel placement to other code.
   Its [initcpiocfg](https://github.com/calamares/calamares/blob/v3.3.14/src/modules/initcpiocfg/main.py)
   rewrites the main configuration. The AmberOS job already generates
   and checks the pair. If later changes require a rebuild, use the
   maintained preset job once after those changes and revalidate the result.
5. Check fstab UUIDs, mount identities and boot inputs before running
   `bootloader`. Verify the resulting GRUB configuration and EFI fallback
   executable before `umount`. For acceptance, boot twice without the
   ISO or direct kernel arguments and check login, networking, package
   trust and system health.

On failure, check `/var/log/amber-install.log` and
`/var/log/amber-calamares.log` on the live system before shutting down.
Discard the affected virtual disk and start again with a fresh one.
Do not manually mark or resume a partially prepared target.

Reference manuals for [Bubblewrap](https://man.archlinux.org/man/bwrap.1.en),
[Pacman](https://man.archlinux.org/man/pacman.8.en),
[pacman-key](https://man.archlinux.org/man/pacman-key.8.en),
[mkinitcpio](https://man.archlinux.org/man/mkinitcpio.8.en)
and [grub-install](https://man.archlinux.org/man/grub-install.8.en).
