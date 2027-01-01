import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import qa


class QaTest(unittest.TestCase):
    def test_build_only_uses_qa_for_every_mode(self):
        with patch.object(qa.shutil, "which", return_value="flutter.bat"), \
                patch.object(qa.Path, "glob", return_value=[Path("36.0.0")]), \
                patch.object(qa.subprocess, "run") as build, \
                patch.object(qa, "inspect", return_value=(52, "beta", "key")), \
                patch.object(qa, "digest", return_value="hash"), \
                patch.object(qa, "select_phone") as phone, patch("builtins.print"):
            for mode in ("debug", "profile", "release"):
                with patch.object(qa.sys, "argv", ["qa.py", mode, "--build-only"]):
                    qa.main()
                self.assertEqual(build.call_args.args[0], [
                    "flutter.bat", "build", "apk", "--flavor", "qa", "--" + mode])
                self.assertEqual(build.call_args.kwargs["env"]["PEAKIT_LOCAL_QA"], "true")
            phone.assert_not_called()

    def test_reject_personal_apk(self):
        self.assertEqual(qa.PACKAGE, "com.peakit.app.debug")
        for package in ("com.peakit.app", "com.example.peakit", "com.example.peakit.debug"):
            info = f"package: name='{package}' versionCode='64' versionName='0.2-beta'"
            with self.subTest(package=package), patch.object(qa, "run", return_value=info):
                with self.assertRaisesRegex(RuntimeError, "package"):
                    qa.inspect("test.apk", Path("."), "java")

    def test_no_downgrade_or_resign(self):
        old = (52, "beta", "key")
        qa.check_update(old, old)
        qa.check_update(old, (53, "beta", "key"))
        for candidate in [(51, "beta", "key"), (53, "beta", "other")]:
            with self.assertRaises(RuntimeError):
                qa.check_update(old, candidate)

    def test_only_named_avd_with_known_geometry(self):
        replies = ["PeakIT\nOK", str(qa.AVD)+"\nOK", "1", "37",
                   "Physical size: 1080x2340", "Physical density: 480"]
        serial = "emulator-5554"
        with patch.object(Path, "read_text", return_value="avd.ini.displayname=PEAK-IT Galaxy S23 API 37"):
            with patch.object(qa, "run", side_effect=replies):
                self.assertEqual(qa.select_avd("adb", serial), serial)
            for i in range(len(replies)):
                changed = replies.copy()
                changed[i] += "\noverride"
                with patch.object(qa, "run", side_effect=changed), self.assertRaises(RuntimeError):
                    qa.select_avd("adb", serial)
        with patch.object(qa, "run") as run:
            for other in [None, "SM-S911B", "abc"]:
                with self.assertRaises(RuntimeError):
                    qa.select_avd("adb", other)
            run.assert_not_called()

    def test_wrong_device(self):
        with patch.object(qa, "run", side_effect=["abc\tdevice", "samsung", "SM-S918B"]):
            with self.assertRaises(RuntimeError):
                qa.select_phone("adb", None)

    def test_ambiguous_device(self):
        with patch.object(qa, "run", side_effect=["a\tdevice\nb\tdevice"] + ["samsung", "SM-S911B", "0"] * 2):
            with self.assertRaises(RuntimeError):
                qa.select_phone("adb", None)

    def test_reject_other_user_or_missing_installation(self):
        for replies in [["150"], ["0", ""]]:
            with tempfile.TemporaryDirectory(dir=qa.ROOT) as folder, \
                    patch.object(qa, "select_phone", return_value="s23"), \
                    patch.object(qa, "inspect", return_value=(52, "beta", "key")), \
                    patch.object(qa, "run", side_effect=replies) as adb:
                apk = Path(folder) / "qa.apk"
                apk.write_bytes(b"test")
                with self.assertRaises(RuntimeError):
                    qa.install("adb", "s23", apk, None, None)
                self.assertEqual(adb.call_count, len(replies))

    def test_switch_without_clear(self):
        installed = b"old"
        switches = []

        def fake(adb, flag, device, *args):
            nonlocal installed
            self.assertEqual((flag, device), ("-s", "s23"))
            if args == ("shell", "am", "get-current-user"):
                return "0"
            if args == ("shell", "pm", "path", "--user", "0", qa.PACKAGE):
                return "package:/data/app/test/base.apk"
            if args[0] == "pull":
                args[2].write_bytes(installed)
                return ""
            if args[:2] == ("install", "-r"):
                self.assertEqual(args[2:4], ("--user", "0"))
                installed = args[4].read_bytes()
                switches.append(installed)
                return "Success"
            if args[:3] == ("shell", "am", "start"):
                self.assertTrue(args[-1].startswith(qa.PACKAGE + "/"))
                return "Status: ok"
            self.fail(args)

        with tempfile.TemporaryDirectory(dir=qa.ROOT) as folder, patch.object(qa, "run", fake), \
                patch("builtins.print"), \
                patch.object(qa, "select_phone", return_value="s23"), \
                patch.object(qa, "inspect", return_value=(52, "beta", "key")):
            apk = Path(folder) / "qa.apk"
            modes = [b"debug", b"profile", b"release", b"debug"]
            for mode in modes:
                apk.write_bytes(mode)
                qa.install("adb", "s23", apk, None, None)
            self.assertEqual(switches, modes)


if __name__ == "__main__":
    unittest.main()
