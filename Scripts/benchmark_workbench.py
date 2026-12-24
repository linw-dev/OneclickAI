"""Compare editor and offline paths with a pinned release. Only use local Git objects."""
import argparse
import csv
import hashlib
import os
from pathlib import Path
import re
import shutil
from statistics import median
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DEFAULT = "v1.2.0"
HEADER = "round,version,fixture,input_bytes,samples,p50_ns,p95_ns,edits,peak_KiB"
LEGACY = "Sources/OneclickAI/Service/Workflow/LocalTextAction.swift"
WORKBENCH = "Sources/OneclickAI/View/Workbench"
SELECTION = f"{WORKBENCH}/JSONSelection.swift"
SOURCES_12 = {
    "Sources/OneclickCore/JSONFormatter.swift": "e16b59b569bc4cb3a91137a2fa11c117969ce547b55889dcba30e0eab577d0f7",
    "Sources/OneclickCore/TextLines.swift": "e774c04bfd491e6424ed3dcd3b285113b3d2a2a2c9a729827a7e1c33b133f1a2",
    "Sources/OneclickCore/TextTool.swift": "f493091040ad03b51597fe8a5b46e1af4722f8513975f3e515de3219a758bfe5",
    LEGACY: "88f0e78c9efb51608d60091397bb6b1941eadb24495a25bb78be4a3710c8f008",
    f"{WORKBENCH}/DraftReview.swift": "cea596073f3eab4b02bafba4d466dd73fd60bfd0d3a6150759816250987e4fb9",
}
SOURCES_13 = {
    "Sources/OneclickCore/JSONFormatter.swift": "db5bb8ee5537b8c22c64cb1be1406a04e852e554059f74c597cbe6f2b036dc24",
    "Sources/OneclickCore/TextLines.swift": "a4354bf33c7bc2e1ae6e230a525b8729f82162afa53fa60576bfa63967add0a4",
    "Sources/OneclickCore/TextTool.swift": "0c740447935d8fdfd9962c4dffe97664cc8370fdac12436432a244d2e2ff330f",
    "Sources/OneclickReview/DraftReview.swift": "1bf27515e67c9204f82236acf849c3a526216be63237b8a875541f3c3cedb640",
    "Sources/OneclickReview/ReviewDetails.swift": "403700e5ea7bc0840577d4ddfcd43343483817707ec436b94548994a18b8ed12",
    "Sources/OneclickReview/ReviewRegion.swift": "8f1a0d08e28afc4cd5cec0a5c1edd9a4b6eddfe85d8295a5d68c2ea589656862",
    SELECTION: "d669cc8e5f6c479ca6a6c6045f6058fc51c665eb552a0ec85cb8670488dd87f3",
}
BASELINES = {
    "v1.2.0": ("020e02555bf82844eb2ab2e84cf58f5b43796b0c", SOURCES_12),
    "v1.3.0": ("df6ebe516b6ea51e0d45f6fe62714ac5940be677", SOURCES_13),
}


def baseline(folder, label):
    if not (ROOT / ".git").exists() or not shutil.which("git"):
        return None
    commit, sources = BASELINES[label]
    # Also deny transports on older Git versions without GIT_NO_LAZY_FETCH.
    env = dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")
    files = []
    for name, expected in sources.items():
        blob = subprocess.run(["git", "--no-replace-objects", "cat-file", "blob", f"{commit}:{name}"],
                              cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        if blob.returncode:
            return None  # A shallow or partial checkout may lack individual objects.
        data = blob.stdout
        if hashlib.sha256(data).hexdigest() != expected:
            raise SystemExit(f"Unexpected baseline source for {name}")
        if name == LEGACY:
            # Extract the exact selection method, excluding localized app UI.
            start = data.index(b"extension JSONIssue {")
            end = data.index(b"    var userMessage:", start)
            data = b"import Foundation\n" + data[start:end] + b"}\n"
        elif name == SELECTION:
            data = data.replace(b"import OneclickCore\n", b"")
        target = folder / Path(name).name
        target.write_bytes(data)
        files.append(target)
    return files


def current(folder):
    # Compile both versions as one module with the same optimization settings.
    selection = folder / Path(SELECTION).name
    selection.write_bytes((ROOT / SELECTION).read_bytes().replace(b"import OneclickCore\n", b""))
    return [*sorted((ROOT / "Sources/OneclickCore").glob("*.swift")),
            *sorted((ROOT / "Sources/OneclickReview").glob("*.swift")), selection]


def measure(folder, rounds, version, extended):
    # Both v1.3.0 and current stage JSONSelection.swift. Keep their inputs separate.
    pinned = folder / "baseline"
    pinned.mkdir()
    files = baseline(pinned, version)
    if not files:
        print(f"Local {version} history unavailable. Measuring current sources only.", file=sys.stderr)
    binaries = []
    for label, sources in [(version, files), ("current", current(folder))]:
        if not sources:
            continue
        binary = folder / label
        subprocess.run(["swiftc", "-swift-version", "6", "-O", "-whole-module-optimization",
                        ROOT / "Scripts/BenchmarkWorkbench.swift", *sources, "-o", binary], check=True)
        binaries.append(binary)

    suites = ("editor", "unique", "extended", "duplicates") if extended else ("editor", "unique")
    print(HEADER, flush=True)
    for index in range(rounds):
        for binary in binaries if index % 2 == 0 else reversed(binaries):
            for suite in suites:
                output = subprocess.check_output([binary, suite], text=True)
                for line in output.splitlines():
                    print(f"{index + 1},{binary.name},{line}", flush=True)


def summarize(path):
    """Recreate the table without compiling Swift. Pair the same round before rounding."""
    measurements, runs, versions, sizes, edits = {}, set(), set(), {}, {}
    with path.open(encoding="utf-8", newline="") as stream:
        reader = csv.DictReader(stream)
        if reader.fieldnames != HEADER.split(","):
            raise SystemExit("Expected the CSV from make benchmark-workbench")
        for row in reader:
            name, version = row["fixture"], row["version"]
            if None in row or None in row.values() or not re.fullmatch(r"[a-z0-9_]+", name):
                raise SystemExit(f"Invalid result on CSV line {reader.line_num}")
            try:
                run, size, samples, p50, p95 = (int(row[k]) for k in
                                                ("round", "input_bytes", "samples", "p50_ns", "p95_ns"))
                count = int(row["edits"]) if row["edits"] else None
                peak = int(row["peak_KiB"]) if row["peak_KiB"] else None
            except (TypeError, ValueError):
                raise SystemExit(f"Invalid number on CSV line {reader.line_num}") from None
            key = (name, version, run)
            if (key in measurements or version not in (*BASELINES, "current") or
                    run < 1 or size < 1 or samples != 21 or not 0 < p50 <= p95 < 2**64 or
                    size != sizes.setdefault(name, size) or count != edits.setdefault((name, version), count) or
                    (count is not None and count < 0) or (peak is not None and not 0 < peak < 2**63)):
                raise SystemExit(f"Inconsistent results on CSV line {reader.line_num}")
            measurements[key] = p50, p95, peak
            runs.add(run)
            versions.add(version)
    if ("current" not in versions or min(runs) != 1 or max(runs) != len(runs) or
            len(measurements) != len(runs) * len(versions) * len(sizes)):
        raise SystemExit("Missing a round, version or fixture")

    if len(versions) > 2:
        raise SystemExit("Expected at most one baseline per CSV")
    label = next(iter(versions - {"current"}), DEFAULT)
    pair = (label, "current")
    print(f"fixture,input_bytes,{label}_p50_ms,current_p50_ms,{label}_p95_ms,current_p95_ms,median_ratio,"
          f"{label}_edits,current_edits,{label}_peak_MiB,current_peak_MiB")
    for name, size in sizes.items():
        def times(version, index):
            return [measurements[name, version, run][index] for run in sorted(runs)] if version in versions else []

        cells = [times(version, index) for index in (0, 1) for version in pair]
        ratios = [old / new for old, new in zip(cells[0], cells[1])]
        values = [f"{median(data) / 1e6:.6f}" if data else "" for data in cells]
        values.append(f"{median(ratios):.2f}" if ratios else "")
        for version in pair:
            count = edits.get((name, version))
            values.append(str(count) if count is not None else "")
        for version in pair:
            peaks = times(version, 2)
            values.append(f"{median(peaks) / 1024:.1f}" if peaks and None not in peaks else "")
        print(",".join([name, str(size), *values]))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", choices=BASELINES, help=f"local release to compare (default: {DEFAULT})")
    parser.add_argument("--extended", action="store_true", help="add five field review, spacing and deduplication cases")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--rounds", type=int, choices=range(1, 10), help="measurement rounds (default: 3)")
    mode.add_argument("--summary", type=Path, metavar="CSV", help="summarize p50, p95 and paired ratios in an existing CSV")
    options = parser.parse_args()
    if options.summary:
        if options.baseline or options.extended:
            parser.error("--summary reads the versions and fixtures from the CSV")
        try:
            summarize(options.summary)
        except (OSError, UnicodeError, csv.Error) as error:
            parser.error(str(error))
        sys.exit(0)
    build = ROOT / ".build"
    build.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="workbench-", dir=build) as scratch:
        measure(Path(scratch), options.rounds or 3, options.baseline or DEFAULT, options.extended)
