"""Build the v1.5.0 / v1.6.0 timing explorer from the six published CSVs."""
import argparse
import base64
import csv
from hashlib import sha256
from io import StringIO
import json
from pathlib import Path
import re
from statistics import median
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUTPUT = ROOT / "Build/Demo/benchmarks/index.html"
BASE = "5839e6214f97e5cb113988daa4187e50039bfd89"
MEASURED = "5795e857f08f7c2330fb32e28aaea32463de269a"

# Labels and links describe a specific release. Do not pick up new or local
# measurements that happen to share its file names.
REPORTS = {
    "core": ("benchmarks-v1.6.0.csv", "005dce8cf4e45f4ded0b4737994a1e81eac0d053f10bd23137f58d0be5e5cc0a"),
    "pipe": ("benchmarks-v1.6.0-cli.csv", "5179c1b4279bd3c30fe54dca2e029b7f107e20b2496d96192638d13d03476ae6"),
    "file": ("benchmarks-v1.6.0-cli-file.csv", "a372607a788c08ede16a6b22d651810a7e915322395fd8b4522f09c40d632247"),
    "stream": ("benchmarks-v1.6.0-stream.csv", "24db85d3eb2aef4c393882097831519d9c70889b49749f8d36f235f4550fe87a"),
    "replace": ("draft-import-v1.6.0.csv", "00f846d4176b90273fb6d7c6c87b517af63209288b12ae89c7951f6a49b4b9e3"),
    "preview": ("draft-preview-v1.6.0.csv", "19bdf11a1b3cde565737548ac6a2b10aef6264eb1af4dc79cbbeae81f407ebe6"),
}


def read(path):
    if path.resolve() != path:
        raise ValueError(f"Unexpected link in {path.name}")
    return path.read_bytes().decode("utf-8")


def case(group, name, size, sides):
    """Keep separate round medians for paired data and single samples for Mac views."""
    native = group in {"replace", "preview"}
    field = "elapsed_ns" if native else "p50_ns"
    times = [[int(row[field]) for row in side] for side in sides]
    old, new = (median(series) for series in times)
    item = dict(id=f"{group}-{name}-{size}", group=group, key=name, input=size,
                a=old / 1e6, b=new / 1e6, times=[[n / 1e6 for n in series] for series in times])
    if native:
        item["ratio"] = old / new
        if group == "preview":
            item["layouts"] = [sum(int(row["layout_reused"]) for row in side) for side in sides]
        return item

    # Divide matched rounds before taking the median. Dividing the two
    # displayed medians can change even the direction of a small difference.
    ratios = [a / b for a, b in zip(*times)]
    item.update(ratio=median(ratios), wins=sum(r > 1 for r in ratios), losses=sum(r < 1 for r in ratios),
                tails=[median(int(row["p95_ns"]) for row in side) / 1e6 for side in sides])
    if sides[0][0]["edits"]:
        item["choices"] = [int(side[0]["edits"]) for side in sides]
    if sides[0][0]["peak_KiB"]:
        item["peak"] = [median(int(row["peak_KiB"]) for row in side) / 1024 for side in sides]
    return item


def dataset(folder):
    rows, files = [], {}
    records = 0
    for group, (name, digest) in REPORTS.items():
        raw = read(folder / name)
        if sha256(raw.encode("utf-8")).hexdigest() != digest:
            raise ValueError(f"Expected the published v1.6.0 copy of {name}")
        files[group] = name
        native = group in {"preview", "replace"}
        keys = ("batch", "sample") if native else ("round",)
        versions = (BASE, MEASURED) if native else ("v1.5.0", "current")
        buckets = {}
        for row in csv.DictReader(StringIO(raw)):
            key = row["fixture"], int(row["target_utf16" if group == "replace" else "input_bytes"])
            version = row["commit" if native else "version"]
            which = versions.index(version)
            buckets.setdefault(key, ([], []))[which].append(row)
            records += 1
        for (fixture, size), sides in buckets.items():
            for i, side in enumerate(sides):
                positions = [tuple(int(r[k]) for k in keys) for r in side]
                expected = [(n,) for n in range(1, 6)]
                if native:
                    expected = [(b, n) for b in ((1, 4), (2, 3))[i] for n in range(1, 10)]
                if positions != expected:
                    raise ValueError(f"Missing or unordered observations in {name} for {fixture}")
            rows.append(case(group, fixture, size, sides))
    if records != 2470 or len(rows) != len({r["id"] for r in rows}) or len(rows) != 208:
        raise ValueError("Expected 208 distinct cases and 2,470 records")
    return dict(base=BASE, head=MEASURED, files=files, records=records, rows=rows)


def csp(text):
    return "'sha256-" + base64.b64encode(sha256(text.encode("utf-8")).digest()).decode("ascii") + "'"


def build():
    data = dataset(ROOT / "docs")
    css = read(HERE / "viewer.css")
    js = read(HERE / "viewer.js")
    template = read(HERE / "index.html.in")
    license_text = read(ROOT / "LICENSE").strip()
    if "</script" in js.lower() or "</style" in css.lower() or "--" in license_text:
        raise ValueError("Unexpected closing delimiter in the page sources")
    fields = dict(LICENSE=license_text, BASE=BASE, REV=MEASURED, STYLE=css, MAIN=js,
                  STYLE_HASH=csp(css), CODE_HASH=csp(js), RECORDS=f"{data['records']:,}",
                  CASES=str(len(data["rows"])),
                  DATA=json.dumps(data, separators=(",", ":"), allow_nan=False).replace("<", r"\u003c"))
    pattern = r"%%([A-Z_]+)%%"
    if set(re.findall(pattern, template)) != set(fields):
        raise ValueError("Check benchmark template placeholders")
    return re.sub(pattern, lambda m: fields[m[1]], template).encode("utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="exercise both languages in offscreen WebKit on macOS")
    args = parser.parse_args()
    if args.check and sys.platform != "darwin":
        raise SystemExit("Use make benchmarks-page to build the page without WebKit.")
    if OUTPUT.resolve() != OUTPUT:
        raise SystemExit("Check the Build/Demo/benchmarks path")
    page = build()
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT.parent) as directory:
        stage = Path(directory) / OUTPUT.name
        stage.write_bytes(page)
        stage.replace(OUTPUT)
    print(f"Built {OUTPUT.relative_to(ROOT)} ({len(page):,} bytes).", flush=True)
    if args.check:
        with tempfile.TemporaryDirectory(prefix="oneclick-benchmarks-") as folder:
            fixture = Path(folder) / "benchmarks.html"
            fixture.write_bytes(page)
            subprocess.run(["swift", "-swift-version", "6", ROOT / "Scripts/check_browser.swift", "benchmarks", fixture],
                           check=True, cwd=ROOT, timeout=180)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        raise SystemExit(f"Cannot build benchmark viewer. {error}") from None
