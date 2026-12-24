"""Compare real editor and offline paths with v1.2.0. Only use local Git objects."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BASE = "020e02555bf82844eb2ab2e84cf58f5b43796b0c"
LEGACY = "Sources/OneclickAI/Service/Workflow/LocalTextAction.swift"
WORKBENCH = "Sources/OneclickAI/View/Workbench"
SOURCES = {
    "Sources/OneclickCore/JSONFormatter.swift": "e16b59b569bc4cb3a91137a2fa11c117969ce547b55889dcba30e0eab577d0f7",
    "Sources/OneclickCore/TextLines.swift": "e774c04bfd491e6424ed3dcd3b285113b3d2a2a2c9a729827a7e1c33b133f1a2",
    "Sources/OneclickCore/TextTool.swift": "f493091040ad03b51597fe8a5b46e1af4722f8513975f3e515de3219a758bfe5",
    LEGACY: "88f0e78c9efb51608d60091397bb6b1941eadb24495a25bb78be4a3710c8f008",
    f"{WORKBENCH}/DraftReview.swift": "cea596073f3eab4b02bafba4d466dd73fd60bfd0d3a6150759816250987e4fb9",
}


def baseline(folder):
    git = ["git", "--no-replace-objects", "cat-file"]
    env = dict(os.environ, GIT_NO_LAZY_FETCH="1")
    if not (ROOT / ".git").exists() or not shutil.which("git") or subprocess.run(
        [*git, "-e", BASE], cwd=ROOT, env=env, stderr=subprocess.DEVNULL
    ).returncode:
        print("Local v1.2.0 history unavailable. Measuring current sources only.", file=sys.stderr)
        return None
    files = []
    for name, expected in SOURCES.items():
        data = subprocess.check_output([*git, "blob", f"{BASE}:{name}"], cwd=ROOT, env=env)
        if hashlib.sha256(data).hexdigest() != expected:
            raise SystemExit(f"Unexpected baseline source for {name}")
        if name == LEGACY:
            # Extract the exact selection method, excluding localized app UI.
            start = data.index(b"extension JSONIssue {")
            end = data.index(b"    var userMessage:", start)
            data = b"import Foundation\n" + data[start:end] + b"}\n"
        target = folder / Path(name).name
        target.write_bytes(data)
        files.append(target)
    return files


def current(folder):
    # Compile both versions as one module with the same optimization settings.
    view = ROOT / WORKBENCH
    selection = folder / "JSONSelection.swift"
    selection.write_bytes((view / selection.name).read_bytes().replace(b"import OneclickCore\n", b""))
    return [*sorted((ROOT / "Sources/OneclickCore").glob("*.swift")),
            *sorted((ROOT / "Sources/OneclickReview").glob("*.swift")), selection]


def measure(folder, rounds):
    binaries = []
    for label, sources in [("v1.2.0", baseline(folder)), ("current", current(folder))]:
        if not sources:
            continue
        binary = folder / label
        subprocess.run(["swiftc", "-swift-version", "6", "-O", "-whole-module-optimization",
                        ROOT / "Scripts/BenchmarkWorkbench.swift", *sources, "-o", binary], check=True)
        binaries.append(binary)

    print("round,version,fixture,input_bytes,samples,p50_ns,p95_ns,edits,peak_KiB", flush=True)
    for index in range(rounds):
        for binary in binaries if index % 2 == 0 else reversed(binaries):
            for suite in ("editor", "unique"):
                output = subprocess.check_output([binary, suite], text=True)
                for line in output.splitlines():
                    print(f"{index + 1},{binary.name},{line}", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rounds", type=int, choices=range(1, 10), default=3)
    options = parser.parse_args()
    build = ROOT / ".build"
    build.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="workbench-", dir=build) as scratch:
        measure(Path(scratch), options.rounds)
