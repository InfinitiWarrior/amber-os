"""Offline worker. Loaded in memory by amber-prepare-target inside Bubblewrap."""
from hashlib import sha256
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile

REMOVE = {"amber-live", "calamares", "mkinitcpio-archiso"}
ADMIN = Path("/etc/sudoers.d/10-amber-admin")
RULE = "%wheel ALL=(ALL:ALL) PASSWD: ALL\n"
KEYS = Path("/etc/pacman.d/gnupg")
OS_RELEASE = Path("/etc/os-release")
ARCHISO = Path("/etc/mkinitcpio.conf.d/archiso.conf")
DISK_CONF = ARCHISO.with_name("90-amber-disk.conf")
# Keep the vendor preset. Build one portable image with both CPU vendors'
# early microcode and the complete block and filesystem hooks.
DISK_POLICY = "HOOKS=(base systemd microcode modconf keyboard sd-vconsole block filesystems fsck)\n"
INSTALLER = Path("/etc/calamares")
UNITS = ("amber-live-user.service", "amber-desktop.service",
         "pacman-init.service", "etc-pacman.d-gnupg.mount")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def run(*cmd):
    result = subprocess.run(cmd, stdout=subprocess.PIPE, text=True)
    if result.returncode:
        raise ValueError(f"{' '.join(cmd)} failed ({result.returncode})\n{result.stdout}")
    return result.stdout


def regular(path):
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and
            info.st_uid == 0 and not info.st_mode & 0o022, f"unsafe file {path}")
    return path.read_text()


def inventory():
    run("pacman", "-Dk")
    return dict(line.split() for line in run("pacman", "-Q").splitlines())


def profile_files():
    files = {ARCHISO}
    for path in INSTALLER.rglob("*"):
        require(not path.is_symlink(), f"unexpected installer link {path}")
        if path.is_file():
            files.add(path)
    expected = {}
    for line in regular(Path("/usr/lib/amber/profile.sha256")).splitlines():
        digest, name = line.split()
        expected[Path("/") / name] = digest
    require(files == expected.keys(), "unexpected installer or Archiso profile contents")
    for path in files:
        require(not path.is_symlink() and sha256(path.read_bytes()).hexdigest() == expected[path],
                f"modified live profile file {path}")
    return files


def check_pacman():
    config = regular(Path("/etc/pacman.conf"))
    settings = [s.strip() for s in config.splitlines() if s.strip() and not s.startswith("#")]
    allowed = {"HoldPkg", "Architecture", "CheckSpace", "ParallelDownloads", "DownloadUser",
               "SigLevel", "LocalFileSigLevel", "Include"}
    for s in settings:
        key, _, value = s.partition("=")
        require(s in ("[options]", "[core]", "[extra]") or key.strip() in allowed,
                f"unexpected pacman setting {key}")
        if key.strip() == "Include":
            require(value.strip() == "/etc/pacman.d/mirrorlist", "unexpected pacman include")
        if key.strip() == "SigLevel":
            require(value.split() == ["Required", "DatabaseOptional"], "unexpected signature policy")
    mirrors = regular(Path("/etc/pacman.d/mirrorlist"))
    servers = [s.strip() for s in mirrors.splitlines() if s.strip() and not s.startswith("#")]
    require(servers and all(re.fullmatch(r"Server\s*=\s*https://\S+", s) for s in servers),
            "expected enabled HTTPS mirrors only")
    require(run("pacman-conf", "--repo-list").split() == ["core", "extra"] and
            {"PackageRequired", "PackageTrustedOnly"} <= set(run("pacman-conf", "SigLevel").split()),
            "unexpected repositories or signature policy")
    for repo in ("core", "extra"):
        require(run("pacman-conf", "--repo", repo, "Server").strip(), f"no servers for {repo}")
    require(not list(Path("/etc/pacman.d/hooks").glob("*.hook")), "unexpected local pacman hook")
    print(f"Official repositories, required package signatures, {len(servers)} HTTPS mirrors")


def check_auth(live):
    require(not any(l.startswith("amber:") for l in regular(Path("/etc/passwd")).splitlines())
            and not os.path.lexists("/home/amber"), "live account present, extract a pristine SFS")
    shadow = regular(Path("/etc/shadow")).splitlines()
    require(any(re.match(r"root:[!*]", l) for l in shadow) and
            all(not l.startswith("amber:") and l.split(":")[1] for l in shadow),
            "unexpected credentials")
    run("visudo", "-c")
    for path in [Path("/etc/sudoers"), *Path("/etc/sudoers.d").iterdir()]:
        if live and path.name == "99-wheel":
            continue
        for line in regular(path).splitlines():
            if not line.lstrip().startswith("#") and "%wheel" in line:
                require("NOPASSWD" not in line and "!authenticate" not in line,
                        f"unexpected wheel exception in {path}")
    if live:
        require(not os.path.lexists(ADMIN), f"conflicting {ADMIN}")
    else:
        require(regular(ADMIN) == RULE and stat.S_IMODE(ADMIN.stat().st_mode) == 0o440,
                "missing authenticated wheel policy")


def check_units(live):
    for base in (Path("/etc"), Path("/usr/lib")):
        system = base / "systemd/system"
        vendor_live = live and base == Path("/usr/lib")
        for path in system.rglob("*"):
            if not vendor_live:
                require(path.name not in UNITS and path.name != "autologin.conf" and
                        (not path.is_symlink() or path.readlink().name not in UNITS),
                        f"unexpected live service or autologin {path}")
            if vendor_live and path == system / "getty@tty1.service.d/autologin.conf":
                continue
            if "getty" in str(path) and path.suffix in (".service", ".conf") and path.is_file():
                require("--autologin" not in path.read_text(), f"unexpected automatic login {path}")
        if not vendor_live:
            require(not os.path.lexists(base / "udev/rules.d/98-amber-archiso.rules"), "live udev rule")


def check_boot(live):
    hooks = regular(Path("/etc/mkinitcpio.conf"))
    require(re.findall(r"^HOOKS=\(([^)]*)\)", hooks, re.M) ==
            ["base systemd autodetect microcode modconf kms keyboard sd-vconsole block filesystems fsck"],
            "review disk-root hooks")
    expected = {ARCHISO} if live else set()
    if not live and os.path.lexists(DISK_CONF):
        require(regular(DISK_CONF) == DISK_POLICY, "modified disk policy")
        expected.add(DISK_CONF)
    require(set(ARCHISO.parent.glob("*.conf")) == expected, "unexpected initramfs override")
    preset = regular(Path("/etc/mkinitcpio.d/linux.preset"))
    require('ALL_kver="/boot/vmlinuz-linux"' in preset and
            'default_image="/boot/initramfs-linux.img"' in preset, "unexpected kernel preset")
    kernels = list(Path("/usr/lib/modules").glob("*/vmlinuz"))
    require(len(kernels) == 1 and kernels[0].is_file() and
            (kernels[0].parent / "modules.dep").is_file(), "missing or ambiguous kernel/modules")
    print(f"Target kernel source: {kernels[0]}")


def check_clean():
    for path in (ARCHISO, INSTALLER, Path("/etc/motd"), Path("/etc/sudoers.d/99-wheel"),
                 Path("/usr/bin/amber-prepare-target"), Path("/usr/lib/amber/amber-desktop"),
                 Path("/usr/lib/amber/amber-setup-live-user.sh"), Path("/usr/lib/amber/amber-egl-check")):
        require(not os.path.lexists(path), f"live artifact remains {path}")
    for directory in ("install", "hooks"):
        require(not list((Path("/usr/lib/initcpio") / directory).glob("archiso*")), "Archiso hooks remain")
    require((KEYS / "pubring.gpg").stat().st_size and (KEYS / "trustdb.gpg").stat().st_size and
            list((KEYS / "private-keys-v1.d").glob("*.key")), "persistent keyring missing")


def replace(path, text, mode):
    with tempfile.NamedTemporaryFile(dir=path.parent, mode="w", delete=False) as f:
        f.write(text)
        os.fchmod(f.fileno(), mode)
    os.replace(f.name, path)


def convert(files, identity):
    # Prevent the ALPM initcpio trigger from building against the live
    # machine before the real boot mounts exist. This override lives in RAM.
    hooks = Path("/run/amber-hooks")
    hooks.mkdir()
    (hooks / "90-mkinitcpio-install.hook").symlink_to("/dev/null")
    require(Path("/usr/share/libalpm/hooks/90-mkinitcpio-install.hook").is_file(),
            "review mkinitcpio transaction hooks")
    print(run("pacman", "-R", "--noconfirm", "--hookdir", str(hooks), *sorted(REMOVE)))
    for path in sorted(files):
        path.unlink()
    for path in sorted(INSTALLER.rglob("*"), reverse=True):
        path.rmdir()
    INSTALLER.rmdir()
    replace(OS_RELEASE, identity, 0o644)
    replace(ADMIN, RULE, 0o440)
    print("Initializing a new offline Pacman keyring from archlinux-keyring")
    try:
        run("pacman-key", "--init")
        run("pacman-key", "--populate", "archlinux")
    finally:
        run("gpgconf", "--homedir", str(KEYS), "--kill", "all")


def prepare(apply, kernel=False, verify=False):
    try:
        for name in ("etc", "etc/sudoers.d", "etc/pacman.d", "etc/pacman.d/hooks",
                     "etc/mkinitcpio.conf.d", "etc/systemd/system", "usr/lib/systemd/system",
                     "var/lib/pacman/local", "var/log", "usr/lib/modules"):
            path = Path("/") / name
            require(path.resolve() == path and path.is_dir(), f"unsafe directory {path}")
        release = regular(OS_RELEASE)
        require("ID=amber-os" in release.splitlines(), "wrong OS identity")
        identity = re.sub(r"^IMAGE_(?:ID|VERSION)=.*\n?", "", release, flags=re.M)
        check_pacman()
        before = inventory()
        require({"amber-graphics", "open-vm-tools"} <= before.keys(), "missing shared graphics packages")
        run("pacman", "-Qk", "amber-graphics")
        live = REMOVE <= before.keys()
        require(live or not REMOVE.intersection(before), "incomplete live package set")
        require(not (kernel and live), "run --apply before kernel preparation")
        check_auth(live)
        check_units(live)
        check_boot(live)
        if not live:
            require(identity == release, "live metadata remains")
            check_clean()
            if kernel:
                prepare_kernel(apply, verify)
                return
            print("Already prepared. No changes.")
            return
        require(not os.path.lexists(KEYS) and not INSTALLER.is_symlink() and
                "IMAGE_ID=amber-os-live-vmfix" in release.splitlines(), "expected pristine live image")
        run("pacman", "-Qkk", *sorted(REMOVE))
        files = profile_files()
        print(f"Remove {sorted(REMOVE)}, {len(files)} verified profile files and ISO metadata.")
        print("Require authenticated wheel sudo and initialize target package trust.")
        if not apply:
            return
        convert(files, identity)
        require(inventory() == {k: v for k, v in before.items() if k not in REMOVE},
                "unexpected package change")
        check_auth(False)
        check_units(False)
        check_boot(False)
        check_clean()
        require(regular(OS_RELEASE) == identity, "unexpected OS metadata")
        print("AmberOS target prepared. No user or bootloader created.")
    except (OSError, ValueError) as error:
        sys.exit(f"preparation failed: {error}")
