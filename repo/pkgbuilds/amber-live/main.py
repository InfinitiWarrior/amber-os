"""Calamares jobs at the boundaries of AmberOS offline preparation."""
import json
import os
from pathlib import Path
import stat
import subprocess
import tempfile

import libcalamares

gs = libcalamares.globalstorage
ESP = "/boot/efi"
IMAGE = Path("/run/archiso/bootmnt/arch/x86_64/airootfs.sfs")
LOG = Path("/var/log/amber-install.log")


def require(ok, reason):
    if not ok:
        raise RuntimeError(reason)


def log(message):
    with LOG.open("a") as out:
        print(message, file=out, flush=True)


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def execute(*args):
    with LOG.open("a") as out:
        subprocess.run(args, check=True, stdout=out, stderr=subprocess.STDOUT)


def disk_info():
    disk = gs.value("amberEraseDisk")
    require(disk and Path(disk).parent == Path("/dev") and
            stat.S_ISBLK(os.lstat(disk).st_mode), "No selected whole disk")
    fields = "PATH,TYPE,SIZE,RO,FSTYPE,PTTYPE,PARTTYPE,UUID,MOUNTPOINTS"
    devices = json.loads(output("lsblk", "--tree", "-Jbp", "-o", fields, disk))["blockdevices"]
    require(len(devices) == 1 and devices[0]["path"] == disk and
            devices[0]["type"] == "disk" and not devices[0]["ro"], "Expected one writable disk")
    info = devices[0]
    require(not any(info["mountpoints"]) and info["size"] >= 20 * 1024**3,
            "Select an unmounted disk of at least 20 GiB")
    seq = (Path("/sys/class/block") / Path(disk).name / "diskseq").read_text().strip()
    return info, f"{disk}:{seq}"


def preflight():
    require(gs.value("firmwareType") == "efi" and gs.value("efiSystemPartition") == ESP and
            Path("/sys/firmware/efi/efivars").is_mount(), "Boot the ISO in UEFI mode")
    require(IMAGE.is_file(), "Keep the AmberOS ISO mounted during installation")
    execute("unsquashfs", "-s", IMAGE)
    info, identity = disk_info()
    require(not info.get("children") and not info["fstype"] and not info["pttype"] and
            not output("wipefs", "--no-act", "--noheadings", "--output", "TYPE", info["path"]),
            "Only a new, empty disk without partitions or signatures is supported")
    gs.insert("amberDiskIdentity", identity)
    log("Confirmed empty disk " + identity)


def layout():
    info, identity = disk_info()
    require(identity == gs.value("amberDiskIdentity"), "Selected disk changed")
    children = info.get("children", [])
    require(info["pttype"] == "gpt" and len(children) == 2, "Expected two GPT partitions")
    plan = [p for p in gs.value("partitions") if p.get("mountPoint")]
    require(len(plan) == 2 and {p["mountPoint"] for p in plan} == {"/", ESP},
            "Unexpected installation mount plan")
    result = {}
    for p in plan:
        mp = p["mountPoint"]
        matches = [c for c in children if c["path"] == p["device"]]
        require(len(matches) == 1, "Partition outside selected disk")
        part = matches[0]
        require(part["type"] == "part" and not part.get("children") and not part["ro"] and
                part["fstype"] == ("ext4" if mp == "/" else "vfat") and
                part["uuid"] and part["uuid"].lower() == p["uuid"].lower(),
                f"Unexpected filesystem or UUID at {mp}")
        result[mp] = part
    efi = result[ESP]
    require(efi["parttype"].lower() == "c12a7328-f81f-11d2-ba4b-00a0c93ec93b" and
            output("blkid", "-p", "-s", "VERSION", "-o", "value", efi["path"]) == "FAT32",
            "Expected a FAT32 EFI System Partition")
    return result


def mounted(path, part):
    require(path.is_mount() and path.resolve() == path and
            path.stat().st_dev == os.stat(part["path"]).st_rdev and
            output("findmnt", "-rn", "-M", path, "-o", "FSROOT") == "/",
            f"Wrong mount at {path}")


def offline(root, parts):
    mounted(root, parts["/"])
    require(not any(parts[ESP]["mountpoints"]) and
            len(output("findmnt", "-Rn", "-M", root, "-o", "TARGET").splitlines()) == 1,
            "Offline preparation requires only the selected root mount")


def extract():
    execute("udevadm", "settle")
    parts = layout()
    require(not any(any(p["mountpoints"]) for p in parts.values()), "Target already mounted")
    root = Path(tempfile.mkdtemp(prefix="amber-target-", dir="/run"))
    execute("mount", "-t", "ext4", parts["/"]["path"], root)
    offline(root, parts)
    require(set(os.listdir(root)) <= {"lost+found"}, "Target filesystem is not fresh")
    log("Extracting pristine ISO to " + str(root))
    execute("unsquashfs", "-f", "-no-progress", "-processors", "3", "-d", root, IMAGE)
    require((root / "usr/lib/amber/profile.sha256").read_bytes() ==
            Path("/usr/lib/amber/profile.sha256").read_bytes(), "Unexpected extracted profile")
    gs.insert("rootMountPoint", str(root))
    gs.insert("amberOfflineRoot", str(root))


def prepare():
    root = Path(gs.value("amberOfflineRoot"))
    require(root.parent == Path("/run") and root.name.startswith("amber-target-") and
            str(root) == gs.value("rootMountPoint"), "Offline root changed")
    offline(root, layout())
    require((root / "etc/vconsole.conf").is_file(), "Missing console keyboard configuration")
    root_fd = os.open(root, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        convert(root, root_fd)
    finally:
        os.close(root_fd)
    execute("umount", root)
    root.rmdir()
    gs.remove("rootMountPoint")


def convert(root, root_fd):
    info = os.fstat(root_fd)
    require(not os.path.samestat(info, os.stat("/")) and os.path.samestat(info, root.stat()),
            "Offline root identity changed")
    marker = ".amber-install-target"
    flags = os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW
    fd = os.open(marker, flags, 0o600, dir_fd=root_fd)
    with os.fdopen(fd, "w") as out:
        out.write(f"amber-install-v1 {info.st_dev}:{info.st_ino}\n")
    for action in ("--dry-run", "--apply", "--prepare-kernel", "--verify-kernel"):
        offline(root, layout())
        require(os.path.samestat(info, root.stat()), "Target changed during preparation")
        log("amber-prepare-target " + action)
        args = ["--boot-layout", "root-ext4"] if action.endswith("-kernel") else []
        execute("/usr/bin/amber-prepare-target", "--target", root, action, *args)
    offline(root, layout())
    require(os.path.samestat(info, root.stat()), "Target changed at handoff")
    os.unlink(marker, dir_fd=root_fd)


def installed():
    root = Path(gs.value("rootMountPoint"))
    require(root != Path("/") and root.name.startswith("calamares-root-"), "Invalid remount")
    parts = layout()
    for mp, part in parts.items():
        mounted(root / mp.lstrip("/"), part)
    require((root / "boot").stat().st_dev == root.stat().st_dev and
            not (root / ".amber-install-target").exists(), "Incomplete kernel handoff")
    for name in ("boot/vmlinuz-linux", "boot/initramfs-linux.img", "usr/bin/grub-install",
                 "usr/bin/grub-mkconfig", "usr/bin/efibootmgr", "usr/lib/grub/x86_64-efi/modinfo.sh"):
        require((root / name).stat().st_size, "Missing " + name)
    return root, parts


def remount():
    root, _ = installed()
    # localecfg enables entries already present in locale.gen. The live
    # profile includes only US English, even when the region differs.
    supported = (root / "usr/share/i18n/SUPPORTED").read_text().splitlines()
    require("en_US.UTF-8 UTF-8" in supported, "Missing glibc locale catalogue")
    (root / "etc/locale.gen").write_text("".join(f"#{line}\n" for line in supported))


def check_locales(root):
    def normalized(name):
        return name.lower().replace("utf-8", "utf8")

    available = {normalized(name) for name in output("chroot", root, "locale", "-a").splitlines()}
    for line in (root / "etc/locale.conf").read_text().splitlines():
        if line.startswith(("LANG=", "LC_")):
            name = line.partition("=")[2].strip().strip('"')
            require(normalized(name) in available, f"Locale generation failed for {name}")


def check_login(root):
    # Check status and ownership without logging account data or credentials.
    user = gs.value("username")
    accounts = {row[0]: row for row in (line.split(":") for line in
                (root / "etc/passwd").read_text().splitlines())}
    require(user in accounts and "amber" not in accounts and
            accounts[user][5] == "/home/" + user and int(accounts[user][2]) >= 1000,
            "Missing permanent account or unexpected live account")
    home = root / "home" / user
    require(not home.is_symlink() and home.stat().st_uid == int(accounts[user][2]) and
            home.stat().st_mode & 0o077 == 0 and (home / ".config/hypr").is_dir(),
            "Invalid home ownership, permissions or desktop defaults")
    groups = (root / "etc/group").read_text().splitlines()
    require(any(line.startswith("wheel:") and user in line.split(":")[3].split(",")
                for line in groups), "Missing wheel membership")
    shadow = {line.split(":")[0]: line.split(":")[1] for line in
              (root / "etc/shadow").read_text().splitlines()}
    require(shadow["root"].startswith(("!", "*")) and shadow[user].startswith("$"),
            "Check root lock and user password status")
    require((root / "etc/sudoers.d/10-amber-admin").read_text().strip() ==
            "%wheel ALL=(ALL:ALL) PASSWD: ALL", "Unexpected administrative policy")
    require((root / "etc/hostname").read_text().strip() == gs.value("hostname"),
            "Hostname was not applied")


def before_grub():
    root, parts = installed()
    check_locales(root)
    check_login(root)
    entries = [line.split() for line in (root / "etc/fstab").read_text().splitlines()
               if line.strip() and not line.lstrip().startswith("#")]
    for mp, part in parts.items():
        require([e[0].lower() for e in entries if e[1] == mp] == ["uuid=" + part["uuid"].lower()],
                f"Invalid fstab entry for {mp}")
    require(not any(e[1] == "/boot" for e in entries), "Separate /boot is unsupported")
    require(not gs.value("autoLoginUser") and not (root / "etc/sudoers.d/99-wheel").exists(),
            "Unexpected login policy")
    require((root / "etc/machine-id").read_text().strip() and
            (root / "etc/systemd/system/display-manager.service").is_symlink(),
            "Missing machine identity or display manager")


def verify():
    root, parts = installed()
    config = (root / "boot/grub/grub.cfg").read_text()
    require("root=UUID=" + parts["/"]["uuid"] in config and "vmlinuz-linux" in config and
            "initramfs-linux.img" in config and "archisobasedir" not in config,
            "Missing installed kernel, initramfs or root UUID in GRUB")
    require((root / "boot/efi/EFI/BOOT/BOOTX64.EFI").stat().st_size,
            "Missing fallback UEFI executable")


STEPS = {"preflight": preflight, "extract": extract, "prepare": prepare,
         "remount": remount, "before-grub": before_grub, "verify": verify}


def pretty_name():
    return libcalamares.job.configuration["title"]


def run():
    step = libcalamares.job.configuration["step"]
    try:
        log("Starting " + step)
        STEPS[step]()
        log("Completed " + step)
    except Exception as exc:
        # These jobs never receive user credentials or dump global storage.
        message = f"{step}: {exc}"
        log(message)
        return "AmberOS installation stopped", message + f"\nSee {LOG} in the live session."
