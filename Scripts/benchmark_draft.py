"""Compare native draft import in v1.3.0 and local HEAD, or summarize a saved CSV."""
import argparse
import csv
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import sys
import tempfile

BASELINE = "df6ebe516b6ea51e0d45f6fe62714ac5940be677"
TEST = "Tests/OneclickAITests/NativeDraftBenchmarkTests.swift"
HEADER = ["batch", "commit", "fixture", "source_utf16", "target_utf16", "sample", "elapsed_ns"]
ORDER = (0, 1, 1, 0)
CASES = [("switch_short", 14), ("same_short", 14), ("switch_equal", 66_012)]


def validate(rows):
    expected = [(batch, name, str(target), str(i)) for batch in range(1, 5)
                for name, target in CASES for i in range(1, 10)]
    if len(rows) != len(expected):
        raise SystemExit("Expected 108 samples in four batches")
    commits = {0: BASELINE}
    times = {}
    for line, (row, (batch, name, target, sample)) in enumerate(zip(rows, expected), 2):
        side = ORDER[batch - 1]
        if (len(row) != len(HEADER) or row[0] != str(batch) or not re.fullmatch("[0-9a-f]{40}", row[1])
                or commits.setdefault(side, row[1]) != row[1] or row[2:6] != [name, "66012", target, sample]
                or not re.fullmatch("[1-9][0-9]{0,19}", row[6]) or int(row[6]) >= 2**64):
            raise SystemExit(f"Unexpected sample on CSV line {line}")
        times.setdefault((name, side), []).append(int(row[6]))
    if commits[1] == BASELINE:
        raise SystemExit("Expected a second revision")
    return times


def measure():
    if sys.platform != "darwin":
        raise SystemExit("Measuring the SwiftUI editor requires macOS. Use --summary to read existing results.")
    from verify_source import tree

    # Use trusted, committed packages. Never extract a downloaded archive.
    revisions = [tree(BASELINE), tree("HEAD")]
    if TEST not in revisions[1][1]:
        raise SystemExit(f"Commit {TEST} before running this comparison")
    rows = []
    with tempfile.TemporaryDirectory(prefix="oneclick-draft-") as tmp:
        work = Path(tmp).resolve()
        home = work / "home"
        home.mkdir()
        env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home), TMPDIR=str(work),
                   ONECLICK_BENCHMARK="1", GIT_ALLOW_PROTOCOL="", GIT_NO_LAZY_FETCH="1")
        args = ["swift", "test", "--disable-automatic-resolution", "--disable-index-store", "-j", "2",
                "--disable-xctest", "-c", "release", "--no-parallel", "--filter", "benchmarkNativeDraftImport"]
        for commit, files in revisions:
            print(f"Building and warming {commit}", file=sys.stderr)
            package = work / commit
            files[TEST] = revisions[1][1][TEST]
            for name, (_, contents) in files.items():
                if name != "Package.swift" and not name.startswith(("Sources/", "Tests/", "Vendor/")):
                    continue
                if ".." in Path(name).parts:
                    raise SystemExit("Invalid source path")
                target = package / name
                target.parent.mkdir(exist_ok=True, parents=True)
                target.write_bytes(contents)
            subprocess.run(args, cwd=package, env=env, check=True, stdout=subprocess.DEVNULL)
        for batch, side in enumerate(ORDER, 1):
            commit = revisions[side][0]
            result = subprocess.check_output(args + ["--skip-build"], cwd=work / commit, env=env, text=True)
            report = [line.split(",")[1:] for line in result.splitlines() if line.startswith("NativeDraft,")]
            if not report or report[0] != HEADER[2:]:
                raise SystemExit(f"Missing NativeDraft output in batch {batch}")
            rows.extend([str(batch), commit, *sample] for sample in report[1:])
    validate(rows)
    csv.writer(sys.stdout, lineterminator="\n").writerows([HEADER, *rows])


def summarize(path):
    with path.open(encoding="utf-8", newline="") as file:
        reader = csv.reader(file)
        if next(reader, None) != HEADER:
            raise SystemExit("Expected the CSV from benchmark_draft.py")
        times = validate(list(reader))
    print("fixture,source_utf16,target_utf16,n_per_revision,v1.3.0_p50_ms,current_p50_ms,median_ratio")
    for name, target in CASES:
        old, new = (median(times[name, i]) for i in (0, 1))
        print(f"{name},66012,{target},18,{old / 1e6:.6f},{new / 1e6:.6f},{old / new:.2f}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--summary", type=Path, metavar="CSV", help="summarize a saved comparison without building")
    options = parser.parse_args()
    try:
        if options.summary:
            summarize(options.summary)
        else:
            measure()
    except (OSError, UnicodeError, csv.Error, subprocess.CalledProcessError) as error:
        parser.error(str(error))
