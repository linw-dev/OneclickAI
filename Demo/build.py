"""Build the self-contained review tour with local Swift sources and the Python standard library."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

DEMO = Path(__file__).resolve().parent
ROOT = DEMO.parent
IMAGES = ROOT / "docs/images"
OUT = ROOT / "Build/Demo"


def samples():
    with tempfile.TemporaryDirectory(prefix="oneclick-examples-") as folder:
        binary = Path(folder) / "samples"
        sources = sorted((ROOT / "Sources/OneclickReview").glob("*.swift"))
        subprocess.run(["swiftc", "-swift-version", "6", "-parse-as-library",
                        DEMO / "Samples.swift", *sources, "-o", binary], check=True)
        data = json.loads(subprocess.check_output([binary]))

    # Keep the first demo in sync with the invitation visitors will see on Mac.
    app = ROOT / "Sources/OneclickAI"
    pair = (app / "View/Workbench/DraftComparison.swift").read_text(encoding="utf-8")
    english = (app / "Resources/en.lproj/Localizable.strings").read_text(encoding="utf-8")
    for endpoint in (0, -1):
        def quoted(locale):
            text = data[locale]["meeting"]["previews"][endpoint]["text"]
            return json.dumps(text, ensure_ascii=False)
        if quoted("zh") not in pair or f'{quoted("zh")} = {quoted("en")};' not in english:
            raise SystemExit("Update the meeting example to match the app in both languages.")
    payload = json.dumps(data, sort_keys=True, ensure_ascii=False, separators=(",", ":"))
    return payload.replace("<", r"\u003c")


def encode(data):
    return base64.b64encode(data).decode("ascii")


def digest(text):
    return encode(hashlib.sha256(text.encode("utf-8")).digest())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="exercise the samples in offscreen WebKit on macOS")
    args = parser.parse_args()
    if args.check and sys.platform != "darwin":
        raise SystemExit("The optional WebKit checks require macOS. Use make demo to build just the tour.")
    version = (ROOT / "VERSION").read_text().strip()
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Invalid VERSION")
    license_text = (ROOT / "LICENSE").read_text(encoding="utf-8").strip()
    if "--" in license_text or OUT.resolve() != OUT:
        raise SystemExit("Check the license comment and Build/Demo output path.")
    css = (DEMO / "review.css").read_text(encoding="utf-8")
    js = (DEMO / "review.js").read_text(encoding="utf-8")
    html = (DEMO / "index.html.in").read_text(encoding="utf-8")
    values = {
        "STYLE": css, "SCRIPT": js, "STYLE_HASH": digest(css), "SCRIPT_HASH": digest(js),
        "ICON": encode((IMAGES / "app-icon.png").read_bytes()), "VERSION": version,
        "SAMPLES": samples(), "LICENSE": license_text,
    }
    if set(re.findall(r"@@([A-Z_]+)@@", html)) != set(values):
        raise SystemExit("Check the placeholders in Demo/index.html.in")
    page = re.sub(r"@@([A-Z_]+)@@", lambda m: values[m[1]], html)
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as directory:
        for name, data in [("index.html", page.encode("utf-8")), (".nojekyll", b""),
                           ("social-preview.png", (IMAGES / "social-preview.png").read_bytes())]:
            stage = Path(directory) / name
            stage.write_bytes(data)
            stage.replace(OUT / name)
    print(f"Built Build/Demo/index.html ({len(page.encode('utf-8')):,} bytes). Open it offline in a browser.", flush=True)
    if args.check:
        with tempfile.TemporaryDirectory(prefix="oneclick-tour-") as temp:
            fixture = Path(temp) / "example.html"
            fixture.write_bytes(page.encode("utf-8"))
            subprocess.run(["swift", "-swift-version", "6", ROOT / "Scripts/check_browser.swift", "demo", fixture],
                           check=True, cwd=ROOT, timeout=180)


if __name__ == "__main__":
    main()
