"""Verify the offline license data consumed by Flutter's showLicensePage."""

import gzip
import json
import sys
from pathlib import Path
from urllib.parse import urljoin, urlparse
from urllib.request import url2pathname
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
ASSETS = "assets/flutter_assets/"
SEPARATOR = "\n" + "-" * 80 + "\n"


def runtime_packages():
    graph = json.loads((ROOT / ".dart_tool/package_graph.json").read_text(encoding="utf-8"))
    deps = {p["name"]: p["dependencies"] for p in graph["packages"]}
    pending = list(graph["roots"])
    seen = set()
    while pending:
        name = pending.pop()
        if name not in seen:
            seen.add(name)
            pending.extend(deps[name])
    return seen.difference(graph["roots"])


def entries(text, default=None):
    # Flutter splits on literal LF, including on Windows.
    if default and SEPARATOR not in text:
        yield default, text.strip()
        return
    for entry in text.split(SEPARATOR):
        names, _, body = entry.partition("\n\n")
        for name in names.split("\n"):
            if name and body.strip():
                yield name, body.strip()


def verify_dependencies(included):
    config = ROOT / ".dart_tool/package_config.json"
    packages = json.loads(config.read_text(encoding="utf-8"))["packages"]
    required = runtime_packages()
    missing = required - {name for name, _ in included}
    if missing:
        raise SystemExit(f"Missing APK license entries: {sorted(missing)}")
    for package in packages:
        name = package["name"]
        if name not in required:
            continue
        uri = urljoin(config.as_uri(), package["rootUri"])
        root = Path(url2pathname(urlparse(uri).path))
        # Match the Flutter license collector's precedence and preserve CRLF.
        source = root / "NOTICES"
        if not source.exists():
            source = root / "LICENSE"
        if source.exists():
            text = source.read_bytes().decode("utf-8")
            if not included.issuperset(entries(text, name)):
                raise SystemExit(f"Incomplete APK license text: {name}")


def check(apk):
    with ZipFile(apk) as bundle:
        notices = gzip.decompress(bundle.read(ASSETS + "NOTICES.Z")).decode("utf-8")
        fonts = {
            path for path in bundle.namelist()
            if path.lower().endswith((".otf", ".ttf", ".ttc", ".woff", ".woff2"))
        }
        if fonts != {ASSETS + "fonts/MaterialIcons-Regular.otf"}:
            raise SystemExit(f"Review APK font licenses: {sorted(fonts)}")

    included = set(entries(notices))
    for name in ("material_icons", "apache-2.0", "android", "dart"):
        expected = (ROOT / "licenses" / f"{name}.txt").read_text(encoding="utf-8")
        required = set(entries(expected))
        if not required or not included.issuperset(required):
            raise SystemExit(f"Missing or incomplete APK license notice: {name}")

    verify_dependencies(included)
    packages = {name for name, _ in included}
    print(f"APK licenses OK: {len(packages)} component names, {len(fonts)} font")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python tool/check_apk_licenses.py <apk>")
    check(sys.argv[1])
