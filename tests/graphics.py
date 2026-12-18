#!/usr/bin/env python3
"""Exercise the actual session scripts with isolated devices and recording stubs."""
from pathlib import Path
import subprocess
import tempfile
import unittest

recipes = Path(__file__).resolve().parents[1] / "repo/pkgbuilds"
source = recipes / "amber-graphics"
start = "/usr/bin/start-hyprland"


class Graphics(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)
        self.env = dict(PATH=f"{self.root}:/usr/bin", VM="vmware", XDG_RUNTIME_DIR=work.name)
        self.pci = self.root / "sys/bus/pci/devices/0000:00:0f.0"
        self.pci.mkdir(parents=True)
        for key, value in dict(vendor="0x15ad", device="0x0405", **{"class": "0x030000"}).items():
            (self.pci / key).write_text(value)
        (self.pci / "driver").symlink_to("../../drivers/vmwgfx")
        (self.root / "sys/class/drm/card1-Virtual-1").mkdir(parents=True)
        card = self.root / "sys/class/drm/card1"
        card.mkdir()
        (card / "device").symlink_to(self.pci)
        (self.root / "dev/dri").mkdir(parents=True)
        (self.root / "dev/dri/card1").symlink_to("/dev/null")
        (self.root / "cmdline").write_text("quiet")
        # Redirect only paths in the test copy. Production takes no device,
        # command, or probe overrides from a user's environment.
        for script in [source / "hyprland", source / "wayland-session", recipes / "amber-live/amber-desktop"]:
            code = script.read_text()
            for old, new in [("/sys/", "/sys/"), ("/dev/dri/", "/dev/dri/"),
                             ("/proc/cmdline", "/cmdline"), ("/usr/lib/amber/graphics/", "/"),
                             ("/usr/share/sddm/scripts/wayland-session", "/stock")]:
                code = code.replace(old, str(self.root) + new)
            if script.name == "hyprland":
                code = code.replace("exec /usr/bin/", "exec " + str(self.root) + "/")
            self.script(script.name, code)
        self.script("stock", 'echo stock; exec "$@"')
        self.script("systemd-detect-virt", 'echo "$VM"')
        self.script("udevadm", "exit 0")
        self.script("amber-egl-check", """
            echo "probe ${1##*/} ${MESA_LOADER_DRIVER_OVERRIDE:-native}"
            if [ -n "$MESA_LOADER_DRIVER_OVERRIDE" ]; then exit "${SOFT:-0}"; fi
            exit "${NATIVE:-0}"
        """)
        for program in ["Hyprland", "start-hyprland", "other"]:
            self.script(program, 'echo "${0##*/} ${MESA_LOADER_DRIVER_OVERRIDE:-default}"; exit "${STATUS:-0}"')
        (self.root / "software-bin").mkdir()
        self.script("software-bin/kitty", (source / "kitty").read_text().replace(
            "/usr/bin/kitty", str(self.root / "real-kitty")))
        self.script("real-kitty", 'echo "${MESA_LOADER_DRIVER_OVERRIDE:-unset} ${LIBGL_ALWAYS_SOFTWARE:-unset} $*"')
        self.script("kitty", "echo stock-kitty")

    def script(self, name, text):
        path = self.root / name
        path.write_text(text if text.startswith("#!") else "#!/bin/sh\n" + text)
        path.chmod(0o755)

    def launch(self, *args, status=0, **env):
        result = subprocess.run(args or ("wayland-session", start), env={**self.env, **env},
                                capture_output=True, text=True, timeout=5)
        self.assertEqual(result.returncode, status, result.stderr)
        return (result.stdout + result.stderr).splitlines()

    def test_native(self):
        for device in ["0x0405", "0x0406"]:
            (self.pci / "device").write_text(device)
            self.launch("hyprland", "--vmware")
            lines = self.launch()
            self.assertIn("probe card1 native", lines)
            self.assertIn("Hyprland default", lines)
            self.assertNotIn("probe card1 kms_swrast", lines)

    def test_fallback_once_even_on_failure(self):
        for soft in ["0", "1"]:
            lines = self.launch(NATIVE="1", SOFT=soft, STATUS="9", status=9)
            self.assertEqual([x for x in lines if x.startswith("probe ")],
                             ["probe card1 native", "probe card1 kms_swrast"])
            self.assertEqual(lines.count("Hyprland kms_swrast"), 1)

    def test_live_and_installed(self):
        for args in [("amber-desktop",), ("wayland-session", start)]:
            self.assertIn("Hyprland kms_swrast", self.launch(*args, NATIVE="1"))
        self.assertIn("Hyprland default", self.launch(NATIVE="2"))
        (self.root / "cmdline").write_text("quiet amber.vmware=software")
        self.assertIn("Hyprland kms_swrast", self.launch())

    def test_unrelated_sessions(self):
        self.assertEqual(self.launch("wayland-session", "other"), ["stock", "other default"])
        self.assertIn("start-hyprland default", self.launch(VM="kvm"))
        self.assertIn("start-hyprland default", self.launch(VM="none"))
        self.assertIn("Hyprland default", self.launch("amber-desktop", VM="kvm"))

    def test_kitty_scope(self):
        self.script("Hyprland", 'kitty --class amber-scratch; echo "parent ${MESA_LOADER_DRIVER_OVERRIDE:-unset}"')
        for args in [("amber-desktop",), ("wayland-session", start)]:
            self.assertIn("stock-kitty", self.launch(*args))
            lines = self.launch(*args, NATIVE="1")
            self.assertIn("unset 1 -o env=LIBGL_ALWAYS_SOFTWARE --class amber-scratch", lines)
            self.assertIn("parent kms_swrast", lines)
        self.assertIn("stock-kitty", self.launch("amber-desktop", VM="qemu", NATIVE="1"))
        adapter = str(self.root / "software-bin/kitty")
        self.assertEqual(self.launch(adapter, "+kitten", "ssh"), ["unset unset +kitten ssh"])
        self.assertEqual(self.launch(adapter, "-e", "fish", MESA_LOADER_DRIVER_OVERRIDE="kms_swrast",
                                     LIBGL_ALWAYS_SOFTWARE="0"), ["unset 0 -e fish"])

    def bypass(self):
        self.launch("hyprland", "--vmware", status=1)
        lines = self.launch(NATIVE="1")
        self.assertFalse(any(line.startswith("probe ") for line in lines))
        self.assertIn("start-hyprland default", lines)

    def test_wrong_device_or_driver(self):
        (self.pci / "device").write_text("0x1234")
        self.bypass()
        (self.pci / "device").write_text("0x0405")
        (self.pci / "driver").unlink()
        (self.pci / "driver").symlink_to("../../drivers/vfio-pci")
        self.bypass()

    def test_passthrough(self):
        gpu = self.pci.with_name("0000:00:10.0")
        gpu.mkdir()
        (gpu / "class").write_text("0x030200")
        (gpu / "vendor").write_text("0x10de")
        self.bypass()

    def test_non_pci_drm(self):
        (self.root / "sys/class/drm/card2").mkdir()
        self.bypass()


if __name__ == "__main__":
    unittest.main()
