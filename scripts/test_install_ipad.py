from datetime import datetime
import json
from pathlib import Path
import plistlib
import runpy
import sys
import tempfile
import unittest
from unittest.mock import patch

import install_ipad as installer


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.mini = dict(modelName="iPad mini (A20 Pro)", simulator=False, available=True, identifier="mini1")
        self.others = [dict(self.mini, simulator=True, identifier="simulator"),
                       dict(self.mini, modelName="iPhone", identifier="phone"),
                       dict(self.mini, modelName="iPad Pro", identifier="pad")]

    def test_local_identifier_override_is_optional_and_validated(self):
        with tempfile.TemporaryDirectory() as folder:
            config = Path(folder)
            (config / "App.xcconfig").write_text("TAILREMOTE_BUNDLE_IDENTIFIER = org.example.Pulpit\n")
            self.assertEqual(installer.bundle_identifier(config), "org.example.Pulpit")
            local = config / "Signing.xcconfig"
            local.write_text("TAILREMOTE_BUNDLE_IDENTIFIER = org.example.Custom\n")
            self.assertEqual(installer.bundle_identifier(config), "org.example.Custom")
            local.write_text("TAILREMOTE_BUNDLE_IDENTIFIER = invalid id\n")
            with self.assertRaises(ValueError):
                installer.bundle_identifier(config)

    def test_only_selects_one_physical_mini(self):
        self.assertEqual(installer.choose_mini([self.mini] + self.others), self.mini)
        with self.assertRaisesRegex(ValueError, "unavailable"):
            installer.choose_mini([dict(self.mini, available=False)] + self.others)
        with self.assertRaisesRegex(ValueError, "multiple"):
            installer.choose_mini([self.mini, dict(self.mini, identifier="mini2")])

    @staticmethod
    def details(udid="mini1", mode="enabled"):
        return json.dumps({"result": {"hardwareProperties": {"udid": udid},
                                      "deviceProperties": {"developerModeStatus": mode}}})

    @patch.object(installer, "output")
    def test_live_developer_mode_is_checked_for_the_correct_device(self, output):
        output.return_value = self.details(udid="phone")
        with self.assertRaisesRegex(ValueError, "device changed"):
            installer.check_developer_mode(self.mini)
        output.return_value = self.details()
        installer.check_developer_mode(self.mini)
        self.assertIn("mini1", output.call_args.args)

    @patch.object(installer.shutil, "which", return_value="/tools/idevicedevmodectl")
    @patch.object(installer.subprocess, "run")
    @patch.object(installer, "output")
    def test_missing_menu_is_only_revealed_during_install_and_never_automatically_enabled(self, output, run, which):
        output.return_value = self.details(mode="disabled")
        with self.assertRaisesRegex(ValueError, "Developer Mode"):
            installer.check_developer_mode(self.mini)
        run.assert_not_called()
        with self.assertRaisesRegex(ValueError, "Developer Mode"):
            installer.check_developer_mode(self.mini, reveal=True)
        self.assertEqual(run.call_args.args[0], [which.return_value, "--udid", "mini1", "reveal"])

    @patch.object(installer, "output")
    def test_profile_requires_the_right_target_and_current_signature(self, output):
        team = "ABCDEFGHIJ"
        profile = {"ProvisionedDevices": ["mini1"], "TeamIdentifier": [team],
                   "Entitlements": {"application-identifier": team + "." + installer.bundle_identifier()},
                   "ExpirationDate": datetime(2099, 1, 1)}
        output.return_value = plistlib.dumps(profile).decode()
        installer.verify_profile(Path("test.app"), "mini1", team)
        with self.assertRaisesRegex(ValueError, "does not match"):
            installer.verify_profile(Path("test.app"), "phone", team)
        with self.assertRaisesRegex(ValueError, "does not match"):
            installer.verify_profile(Path("test.app"), "mini1", "OTHERTEAM1")
        profile["ExpirationDate"] = datetime(2000, 1, 1)
        output.return_value = plistlib.dumps(profile).decode()
        with self.assertRaisesRegex(ValueError, "expired"):
            installer.verify_profile(Path("test.app"), "mini1", team)

    @patch.object(installer, "install")
    @patch.object(installer, "signing_team", return_value="ABCDEFGHIJ")
    @patch.object(installer, "check_mac")
    @patch.object(installer, "output")
    def test_check_does_not_build_or_provision(self, output, check, team, install):
        output.side_effect = [json.dumps([self.mini]), self.details()]
        with patch.object(sys, "argv", ["install_ipad.py", "--check"]):
            installer.main()
        install.assert_not_called()

    @patch.object(installer, "verify_profile", return_value=datetime(2099, 1, 1))
    @patch.object(installer.subprocess, "run")
    def test_same_target_for_build_install_launch_and_wrong_bundle_stops_before_install(self, run, verify):
        run.return_value.returncode = 0
        with tempfile.TemporaryDirectory() as app, patch.object(installer, "APP", Path(app)):
            info = Path(app) / "Info.plist"
            info.write_bytes(plistlib.dumps({"CFBundleIdentifier": "another-app"}))
            with self.assertRaisesRegex(ValueError, "bundle identifier"):
                installer.install(self.mini, "ABCDEFGHIJ")
            self.assertEqual(run.call_count, 1)
            run.reset_mock()
            info.write_bytes(plistlib.dumps({"CFBundleIdentifier": installer.bundle_identifier()}))
            installer.install(self.mini, "ABCDEFGHIJ")
        verify.assert_called_once_with(Path(app), "mini1", "ABCDEFGHIJ")
        build, install, launch = [item.args[0] for item in run.call_args_list]
        self.assertIn("platform=iOS,id=mini1", build)
        self.assertIn("DEVELOPMENT_TEAM=ABCDEFGHIJ", build)
        self.assertIn("Release", build)
        self.assertEqual(install[-3:], ["--device", "mini1", app])
        self.assertEqual(launch[-3:], ["--device", "mini1", installer.bundle_identifier()])

    def test_local_profile_contains_only_my_mac_and_no_peers(self):
        make = runpy.run_path(str(Path(__file__).with_name("prepare-mac.py")))["profile"]
        source = {"BackendState": "Running", "Self": {"Online": True, "TailscaleIPs": ["fd00::1", "100.72.5.4"]},
                  "Peer": {"other": {"TailscaleIPs": ["100.72.5.5"]}}}
        self.assertEqual(make(source, "tester", "MacBook"), "PULPIT_HOST = 100.72.5.4\nPULPIT_NAME = MacBook\nPULPIT_USER = tester\n")
        self.assertNotIn("$(HOME)", make(source, "tester", "$(HOME)"))
        with self.assertRaises(ValueError):
            make(source, "tester\nTEAM = example", "Mac")
        with self.assertRaises(ValueError):
            make(dict(source, BackendState="Stopped"), "tester", "Mac")


if __name__ == "__main__":
    unittest.main()
