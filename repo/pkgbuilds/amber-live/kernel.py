"""Loaded alongside prepare.py only for explicit offline kernel actions."""
import filecmp

BOOT = Path("/boot")
KERNEL = BOOT / "vmlinuz-linux"
IMAGE = BOOT / "initramfs-linux.img"
INSTALL = Path("/usr/share/libalpm/scripts/mkinitcpio")
DRIVERS = ("ext4", "ahci", "sd_mod", "nvme", "virtio_pci", "virtio_blk",
           "virtio_scsi", "vmw_pvscsi", "mptspi", "mptsas", "atkbd", "usbhid")


def check_file(path):
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and
            info.st_uid == 0 and not info.st_mode & 0o022 and info.st_size,
            f"unsafe or empty file {path}")


def check_layout():
    require(run("findmnt", "-n", "-o", "FSTYPE", "/").strip() == "ext4",
            "expected ext4 target root")
    info = BOOT.lstat()
    require(stat.S_ISDIR(info.st_mode) and info.st_uid == 0 and not info.st_mode & 0o022,
            "unsafe /boot directory")
    for line in regular(Path("/etc/fstab")).splitlines():
        fields = line.partition("#")[0].split()
        if fields:
            require(len(fields) >= 3 and fields[1].rstrip("/") not in ("/boot", "/usr") and
                    (fields[1] != "/" or fields[2] == "ext4"),
                    "separate /boot or /usr and non-ext4 roots are unsupported")
    # Only the standard, image-only Arch preset may be run. In particular
    # never accept an EFI/UKI destination or a preset bypassing conf.d.
    preset = regular(Path("/etc/mkinitcpio.d/linux.preset"))
    active = [s.strip() for s in preset.splitlines() if s.strip() and not s.startswith("#")]
    require(active == ['ALL_kver="/boot/vmlinuz-linux"', "PRESETS=('default')",
                       'default_image="/boot/initramfs-linux.img"'], "unsupported linux preset")
    require("Exec = /usr/share/libalpm/scripts/mkinitcpio install" in
            regular(Path("/usr/share/libalpm/hooks/90-mkinitcpio-install.hook")),
            "unexpected mkinitcpio package hook")
    check_file(INSTALL)


def module_names(paths):
    return {Path(p).name.split(".ko")[0].replace("-", "_") for p in paths if ".ko" in p}


def check_kernel():
    source, = Path("/usr/lib/modules").glob("*/vmlinuz")  # already checked by check_boot
    modules = source.parent
    version = modules.name
    require(re.fullmatch(r"[0-9][A-Za-z0-9.+_-]*", version) and modules.resolve() == modules,
            f"invalid module path {modules}")
    check_file(source)
    require(regular(modules / "pkgbase").strip() == "linux", "only the standard linux kernel is supported")
    require(run("pacman", "-Qqo", str(source)).strip() == "linux", "unowned kernel source")
    require(f"version {version} " in run("file", "-b", str(source)), "kernel release mismatch")
    print(run("pacman", "-Q", "linux", "mkinitcpio", "intel-ucode", "amd-ucode", "linux-firmware").strip())
    print(run("pacman", "-Qkk", "linux").strip())
    builtin = module_names(regular(modules / "modules.builtin").splitlines())
    for name in sorted(set(DRIVERS) - builtin):
        magic = run("modinfo", "-k", version, "-F", "vermagic", name)
        require(magic.startswith(version + " "), f"incompatible kernel module {name}")
    print(f"Built into {version}: {sorted(builtin.intersection(DRIVERS))}")
    return source, builtin


def verify_images(source, builtin):
    for path in (KERNEL, IMAGE):
        check_file(path)
    require(filecmp.cmp(source, KERNEL, shallow=False), "boot kernel differs from linux package")
    listing = run("lsinitcpio", "-l", str(IMAGE))
    config = run("lsinitcpio", "-c", str(IMAGE))
    hooks = re.findall(r"^HOOKS=.*$", config, re.M)
    require(hooks and hooks[-1] == DISK_POLICY.strip(), "wrong embedded hook policy")
    require(not re.search(r"archiso|cow_spacesize|amber\.text|/run/archiso|/home/|/mnt/|airootfs",
                          listing + config), "live or local path found in initramfs")
    files = {s.removeprefix("./").rstrip("/") for s in listing.splitlines()}
    version = source.parent.name
    required = {"init", "etc/initrd-release", f"usr/lib/modules/{version}/modules.dep.bin",
                "usr/lib/systemd/systemd", "usr/lib/systemd/system/initrd-switch-root.service",
                "usr/lib/systemd/system-generators/systemd-fstab-generator", "usr/bin/fsck.ext4",
                "kernel/x86/microcode/GenuineIntel.bin", "kernel/x86/microcode/AuthenticAMD.bin"}
    require(required <= files, f"missing initramfs entries {sorted(required - files)}")
    versions = {s.split("/")[3] for s in files if s.startswith("usr/lib/modules/")}
    require(versions == {version}, f"unexpected initramfs module releases {versions}")
    drivers = module_names(s for s in files if s.startswith(f"usr/lib/modules/{version}/kernel/"))
    missing = set(DRIVERS) - builtin - drivers
    require(not missing, f"missing boot drivers {sorted(missing)}")
    print(f"Initramfs drivers: {sorted(drivers.intersection(DRIVERS))}")
    for path in (KERNEL, IMAGE):
        print(f"Validated {path} ({path.stat().st_size} bytes)")


def prepare_kernel(apply, verify):
    check_layout()
    source, builtin = check_kernel()
    if DISK_CONF.exists():
        verify_images(source, builtin)
        print("Boot files already prepared.")
        return
    require(not verify, "disk policy missing, run --prepare-kernel first")
    require(not any(BOOT.iterdir()), "expected empty /boot for initial preparation")
    if not apply:
        print("Ready to run the target linux preset on the same-root /boot.")
        return

    # Reuse Arch's actual post-transaction path, including kernel placement.
    # This is the relative NeedsTargets line normally supplied by libalpm.
    version = source.parent.name
    try:
        replace(DISK_CONF, DISK_POLICY, 0o644)
        run("depmod", "-a", version)
        result = subprocess.run([str(INSTALL), "install"], cwd="/", text=True,
                                input=f"{source.relative_to('/')}\n")
        require(result.returncode == 0, "target mkinitcpio transaction failed")
        verify_images(source, builtin)
    except BaseException:
        # Only the first invocation on an empty boot directory gets here.
        for path in (KERNEL, IMAGE, DISK_CONF):
            path.unlink(missing_ok=True)
        raise
