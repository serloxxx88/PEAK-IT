import os
import unittest
from unittest.mock import patch

import check_release_signer as signer


class ReleaseSignerTest(unittest.TestCase):
    def test_exactly_one_pinned_signer(self):
        valid = f"Signer #1 certificate SHA-256 digest: {signer.APPROVED}"
        signer.check_signers(valid)
        for report in ("", valid.replace(signer.APPROVED, "0" * 64),
                       valid + "\n" + valid.replace("#1", "#2")):
            with self.assertRaises(SystemExit):
                signer.check_signers(report)

    @patch.dict(os.environ, PEAKIT_ANDROID_KEYSTORE="fixture", ANDROID_KEY_ALIAS="fixture")
    @patch.object(signer.subprocess, "run")
    def test_other_keystore_and_export_error_fail_closed(self, export):
        export.return_value.stdout = b"unapproved"
        for code in (0, 1):
            export.return_value.returncode = code
            with self.assertRaises(SystemExit):
                signer.check_keystore()
