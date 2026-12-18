#!/usr/bin/env python3
"""Exercise installer refusal paths without mounting or changing any disk."""
import importlib.util
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch


path = Path(__file__).resolve().parents[1] / "repo/pkgbuilds/amber-live/main.py"
spec = importlib.util.spec_from_file_location("amberinstall", path)
installer = importlib.util.module_from_spec(spec)
with patch.dict(sys.modules, libcalamares=Mock()):
    spec.loader.exec_module(installer)


class InstallerChecks(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.gs = {"firmwareType": "efi", "efiSystemPartition": "/boot/efi",
                   "amberDiskIdentity": "test:1"}
        self.storage = Mock()
        self.storage.value.side_effect = self.gs.get
        overrides = patch.multiple(installer, gs=self.storage, LOG=self.root / "test.log",
                                   execute=Mock(), output=Mock(), disk_info=Mock(),
                                   IMAGE=path)
        overrides.start()
        self.addCleanup(overrides.stop)

    def test_preflight_refuses_nonempty_disk(self):
        installer.disk_info.return_value = ({"children": [{}]}, "test:1")
        with patch.object(Path, "is_mount", return_value=True):
            with self.assertRaisesRegex(RuntimeError, "empty disk"):
                installer.preflight()
        self.storage.insert.assert_not_called()

    def test_refuse_changed_disk(self):
        installer.disk_info.return_value = ({}, "test:2")
        with self.assertRaisesRegex(RuntimeError, "disk changed"):
            installer.layout()

    def test_refuse_foreign_esp(self):
        self.gs["partitions"] = [{"mountPoint": "/boot/efi", "device": "/dev/other1"},
                                 {"mountPoint": "/", "device": "/dev/test2"}]
        installer.disk_info.return_value = ({"pttype": "gpt", "children": [
            {"path": "/dev/test1"}, {"path": "/dev/test2"}]}, "test:1")
        with self.assertRaisesRegex(RuntimeError, "outside selected"):
            installer.layout()

    def test_no_designation_for_arbitrary_root(self):
        self.gs["amberOfflineRoot"] = str(self.root)
        self.gs["rootMountPoint"] = str(self.root)
        with self.assertRaisesRegex(RuntimeError, "Offline root changed"):
            installer.prepare()
        self.assertFalse((self.root / ".amber-install-target").exists())

    def test_regional_locale_must_exist(self):
        etc = self.root / "etc"
        etc.mkdir()
        catalogue = self.root / "usr/share/i18n/SUPPORTED"
        catalogue.parent.mkdir(parents=True)
        catalogue.write_text("en_US.UTF-8 UTF-8\nit_IT.UTF-8 UTF-8\n")
        with patch.object(installer, "installed", return_value=(self.root, {})):
            installer.remount()
        self.assertIn("#it_IT.UTF-8 UTF-8", (etc / "locale.gen").read_text())
        (etc / "locale.conf").write_text("LANG=en_US.UTF-8\nLC_TIME=it_IT.UTF-8\n")
        installer.output.return_value = "C\nen_US.utf8"
        with self.assertRaisesRegex(RuntimeError, "it_IT"):
            installer.check_locales(self.root)
        installer.output.return_value += "\nit_IT.utf8"
        installer.check_locales(self.root)

    def test_stop_and_keep_marker_on_failure(self):
        marker = self.root / ".amber-install-target"
        installer.execute.side_effect = [None, RuntimeError("apply failed")]
        fd = os.open(self.root, os.O_DIRECTORY)
        self.addCleanup(os.close, fd)
        with patch.object(installer, "offline"), patch.object(installer, "layout"):
            with self.assertRaisesRegex(RuntimeError, "apply failed"):
                installer.convert(self.root, fd)
        self.assertEqual([call.args[3] for call in installer.execute.call_args_list],
                         ["--dry-run", "--apply"])
        self.assertEqual(marker.stat().st_mode & 0o777, 0o600)
        info = os.fstat(fd)
        self.assertEqual(marker.read_text(), f"amber-install-v1 {info.st_dev}:{info.st_ino}\n")


if __name__ == "__main__":
    unittest.main()
