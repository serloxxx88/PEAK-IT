"""Pin the public release certificate for com.peakit.app (Beta #64 and RuStore #65)."""
import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys

APPROVED = "209daffc19d6049da7d809151fdc590a1d1418626074f054c4e1e7d137055629"


def check_signers(report):
    digests = re.findall(r"^Signer #\d+ certificate SHA-256 digest: (\S+)", report, re.M)
    if digests != [APPROVED]:
        raise SystemExit("APK: expected exactly one approved PEAK-IT release signer.")


def check_keystore():
    # Keep passwords out of command arguments and diagnostics.
    result = subprocess.run([
        "keytool", "-exportcert", "-keystore", os.environ["PEAKIT_ANDROID_KEYSTORE"],
        "-storepass:env", "ANDROID_KEYSTORE_PASSWORD",
        "-alias", os.environ["ANDROID_KEY_ALIAS"],
    ], capture_output=True)
    if result.returncode or hashlib.sha256(result.stdout).hexdigest() != APPROVED:
        raise SystemExit("Signing certificate unavailable or different from the approved com.peakit.app signer.")


def check_apk(apk):
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "36.0.0"
    signer = tools / ("apksigner.bat" if os.name == "nt" else "apksigner")
    report = subprocess.check_output([signer, "verify", "--print-certs", apk], text=True)
    check_signers(report)
    print("Approved release certificate SHA-256:", APPROVED)


if __name__ == "__main__":
    if sys.argv[1:] == ["--keystore"]:
        check_keystore()
    elif len(sys.argv) == 3 and sys.argv[1] == "--apk":
        check_apk(sys.argv[2])
    else:
        sys.exit("Expected --keystore or --apk PATH")
