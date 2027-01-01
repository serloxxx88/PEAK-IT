"""Build and optionally switch PEAK-IT QA on a Galaxy S23. No release publishing."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
APP = (ROOT / "android/application-id.txt").read_text(encoding="utf-8").strip()
if APP not in {"com.example.peakit", "com.peakit.app"}:
    raise RuntimeError("Unknown PEAK-IT application ID.")
PACKAGE = APP + ".debug"


def run(*args):
    result = subprocess.run(args, capture_output=True, encoding="utf-8", errors="replace",
                            timeout=120)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip() or "Command failed")
    return result.stdout.strip()


def inspect(apk, tools, java):
    info = run(tools / "aapt.exe", "dump", "badging", apk)
    match = re.search(r"^package: name='([^']+)' versionCode='(\d+)' versionName='([^']*)'", info)
    if not match or match[1] != PACKAGE:
        raise RuntimeError(f"Unexpected APK package. Only {PACKAGE} is allowed.")
    certs = run(java, "-jar", tools / "lib/apksigner.jar", "verify", "--print-certs", apk)
    signatures = re.findall(r"^Signer #\d+ certificate SHA-256 digest: ([0-9a-f]{64})$", certs, re.M)
    if len(signatures) != 1:
        raise RuntimeError("Cannot verify a single APK signer.")
    return int(match[2]), match[3], signatures[0]


def check_update(old, new):
    if old[2] != new[2] or old[0] > new[0]:
        raise RuntimeError("Incompatible signature or lower versionCode. QA data left intact.")


def select_phone(adb, serial):
    devices = [line.split()[0] for line in run(adb, "devices").splitlines()
               if line.endswith("\tdevice")]
    phones = []
    for device in devices:
        if serial and device != serial:
            continue
        def prop(key):
            return run(adb, "-s", device, "shell", "getprop", key)
        if (prop("ro.product.manufacturer").lower() == "samsung"
                and prop("ro.product.model") == "SM-S911B"
                and prop("ro.kernel.qemu") != "1"):
            phones.append(device)
    if len(phones) != 1:
        raise RuntimeError("Expected one authorized SM-S911B. Check adb devices -l or --serial.")
    return phones[0]


AVD = Path(r"E:\AndroidDev\PeakIT\PeakIT.avd")


def select_avd(adb, serial):
    if not serial or not re.fullmatch(r"emulator-\d+", serial):
        raise RuntimeError("Specify the PeakIT emulator using --serial emulator-NNNN.")

    def call(*args):
        return run(adb, "-s", serial, *args)

    def avd_info(key):
        lines = [line.strip() for line in call("emu", "avd", key).splitlines() if line.strip()]
        if len(lines) != 2 or lines[1] != "OK":
            raise RuntimeError("Cannot verify AVD identity.")
        return lines[0]

    if (avd_info("name") != "PeakIT" or Path(avd_info("path")) != AVD
            or "avd.ini.displayname=PEAK-IT Galaxy S23 API 37" not in
            (AVD / "config.ini").read_text(encoding="utf-8-sig").splitlines()
            or call("shell", "getprop", "ro.kernel.qemu") != "1"
            or call("shell", "getprop", "ro.build.version.sdk") != "37"
            or call("shell", "wm", "size") != "Physical size: 1080x2340"
            or call("shell", "wm", "density") != "Physical density: 480"):
        raise RuntimeError("Expected the configured PeakIT Galaxy S23 API 37 AVD.")
    return serial


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def install(adb, serial, apk, tools, java, *, avd=False):
    device = select_avd(adb, serial) if avd else select_phone(adb, serial)

    def call(*args):
        return run(adb, "-s", device, *args)

    def pull(target):
        paths = call("shell", "pm", "path", "--user", "0", PACKAGE).splitlines()
        if len(paths) != 1 or not re.fullmatch(r"package:/data/app/[^ ]+/base\.apk", paths[0]):
            raise RuntimeError("Expected a single QA base APK.")
        call("pull", paths[0][8:], target)

    with tempfile.TemporaryDirectory(dir=apk.parent) as folder:
        local = Path(folder) / "qa.apk"
        previous = Path(folder) / "installed.apk"
        shutil.copyfile(apk, local)
        new = inspect(local, tools, java)
        if call("shell", "am", "get-current-user") != "0":
            raise RuntimeError("Switch to the main Android user before updating QA.")
        pull(previous)
        check_update(inspect(previous, tools, java), new)
        if "Success" not in call("install", "-r", "--user", "0", local).splitlines():
            raise RuntimeError("QA install did not return Success.")
        pull(previous)
        if digest(previous) != digest(local):
            raise RuntimeError("Installed APK differs from the requested build.")
        status = call("shell", "am", "start", "--user", "0", "-W", "-n", PACKAGE + "/com.example.peakit.MainActivity")
        if "Status: ok" not in status.splitlines():
            raise RuntimeError("QA installed, launch not confirmed.")
        print("Installed and launched PEAK-IT QA on " + ("PeakIT AVD" if avd else "SM-S911B"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["debug", "profile", "release"])
    parser.add_argument("--build-only", action="store_true")
    parser.add_argument("--serial")
    parser.add_argument("--peakit-avd", action="store_true", help="Update the existing PeakIT AVD only")
    args = parser.parse_args()
    if args.peakit_avd and (args.build_only or args.mode != "release"):
        parser.error("--peakit-avd is only for local QA Release installation")
    os.chdir(ROOT)
    settings = Path(os.getenv("APPDATA", ".")) / ".flutter_settings"
    config = json.loads(settings.read_text(encoding="utf-8")) if settings.exists() else {}
    sdk = Path(config.get("android-sdk") or os.getenv("ANDROID_HOME", ""))
    tools = max((d for d in (sdk / "build-tools").glob("*") if re.fullmatch(r"\d+\.\d+\.\d+", d.name)),
                key=lambda d: tuple(map(int, d.name.split("."))), default=None)
    if not tools:
        raise RuntimeError("Set ANDROID_HOME and install Android SDK Build Tools.")
    jdk = config.get("jdk-dir") or os.getenv("JAVA_HOME")
    java = Path(jdk) / "bin/java.exe" if jdk else "java"
    adb = sdk / "platform-tools/adb.exe"
    select = select_avd if args.peakit_avd else select_phone
    serial = None if args.build_only else select(adb, args.serial)
    apk = ROOT / f"build/app/outputs/flutter-apk/app-qa-{args.mode}.apk"
    flutter = shutil.which("flutter.bat")
    if not flutter:
        raise RuntimeError("Flutter SDK missing from PATH.")
    # flutter.bat retries forever if it cannot open its SDK lock.
    lock = Path(flutter).parent / "cache/flutter.bat.lock"
    if lock.exists():
        try:
            with lock.open("r+b"):
                pass
        except PermissionError as error:
            raise RuntimeError("Flutter SDK cache is locked or read-only.") from error
    subprocess.run([flutter, "build", "apk", "--flavor", "qa", "--" + args.mode],
                   env=dict(os.environ, PEAKIT_LOCAL_QA="true"),
                   check=True, timeout=1200)
    code, version, signer = inspect(apk, tools, java)
    print(f"{apk}\n{PACKAGE} {version} ({code})\nSHA-256 {digest(apk)}\nSigner {signer}")
    if serial:
        install(adb, serial, apk, tools, java, avd=args.peakit_avd)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(f"QA stopped: {error}")
