"""Measure native import or JSON preview latency against a pinned release. Summaries need only a CSV."""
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
PREVIEW_BASELINE = "bb1af36742e40e1503c99f00751b6c7d117e2881"
PREVIEW_TEST = "Tests/OneclickAITests/NativePreviewBenchmarkTests.swift"
PREVIEW_HEADER = ["batch", "commit", "fixture", "input_bytes", "sample", "elapsed_ns", "reused"]
PREVIEW_CASES = [(name, str(n)) for n in (65_536, 262_144) for name in ("front", "middle", "tail", "selected")]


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


def validate_preview(rows):
    expected = [(batch, name, size, str(i)) for batch in range(1, 5)
                for name, size in PREVIEW_CASES for i in range(1, 10)]
    if len(rows) != len(expected):
        raise SystemExit("Expected 288 preview samples in four batches")
    commits = {0: PREVIEW_BASELINE}
    groups = {}
    for line, (row, (batch, name, size, sample)) in enumerate(zip(rows, expected), 2):
        side = ORDER[batch - 1]
        if (len(row) != len(PREVIEW_HEADER) or row[0] != str(batch) or not re.fullmatch("[0-9a-f]{40}", row[1])
                or commits.setdefault(side, row[1]) != row[1] or row[2:5] != [name, size, sample]
                or not re.fullmatch("[1-9][0-9]{0,19}", row[5]) or int(row[5]) >= 2**64
                or row[6] not in ("0", "1") or (row[6] == "1" and (not side or name != "tail"))):
            raise SystemExit(f"Unexpected preview sample on CSV line {line}")
        groups.setdefault((name, size, side), []).append((int(row[5]), int(row[6])))
    if commits[1] == PREVIEW_BASELINE:
        raise SystemExit("Expected a second revision")
    return groups


def measure(preview):
    if sys.platform != "darwin":
        raise SystemExit("Measuring the SwiftUI editor requires macOS. Use --summary to read existing results.")
    from verify_source import tree

    # Use trusted, committed packages. Never extract a downloaded archive.
    baseline, test, selector, marker, header, check = (
        (PREVIEW_BASELINE, PREVIEW_TEST, "benchmarkJSONPreviewUpdate", "JSONPreview", PREVIEW_HEADER, validate_preview)
        if preview else (BASELINE, TEST, "benchmarkNativeDraftImport", "NativeDraft", HEADER, validate)
    )
    revisions = [tree(baseline), tree("HEAD")]
    if baseline == revisions[1][0] or test not in revisions[1][1]:
        raise SystemExit(f"Commit {test} before running this comparison")
    rows = []
    with tempfile.TemporaryDirectory(prefix="oneclick-draft-") as tmp:
        work = Path(tmp).resolve()
        home = work / "home"
        home.mkdir()
        env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home), TMPDIR=str(work),
                   ONECLICK_BENCHMARK="1", GIT_ALLOW_PROTOCOL="", GIT_NO_LAZY_FETCH="1")
        args = ["swift", "test", "--disable-automatic-resolution", "--disable-index-store", "-j", "2",
                "--disable-xctest", "-c", "release", "--no-parallel", "--filter", selector]

        def command(commit):
            if preview and commit == baseline:
                return args + ["-Xswiftc", "-DLEGACY_JSON_PREVIEW"]
            return args

        for commit, files in revisions:
            print(f"Building and warming {commit}", file=sys.stderr)
            package = work / commit
            files[test] = revisions[1][1][test]
            for name, (_, contents) in files.items():
                if name != "Package.swift" and not name.startswith(("Sources/", "Tests/", "Vendor/")):
                    continue
                if ".." in Path(name).parts:
                    raise SystemExit("Invalid source path")
                target = package / name
                target.parent.mkdir(exist_ok=True, parents=True)
                target.write_bytes(contents)
            subprocess.run(command(commit), cwd=package, env=env, check=True, stdout=subprocess.DEVNULL)
        for batch, side in enumerate(ORDER, 1):
            commit = revisions[side][0]
            result = subprocess.check_output(command(commit) + ["--skip-build"], cwd=work / commit, env=env, text=True)
            report = [line.split(",")[1:] for line in result.splitlines() if line.startswith(marker + ",")]
            if not report or report[0] != header[2:]:
                raise SystemExit(f"Missing {marker} output in batch {batch}")
            rows.extend([str(batch), commit, *sample] for sample in report[1:])
    check(rows)
    csv.writer(sys.stdout, lineterminator="\n").writerows([header, *rows])


def summarize(path):
    with path.open(encoding="utf-8", newline="") as file:
        reader = csv.reader(file)
        header = next(reader, None)
        if header == PREVIEW_HEADER:
            groups = validate_preview(list(reader))
            print("fixture,input_bytes,n_per_revision,v1.3.1_p50_ms,current_p50_ms,median_ratio,current_reused")
            for name, size in PREVIEW_CASES:
                old, new = (median(t for t, _ in groups[name, size, i]) for i in (0, 1))
                reused = sum(flag for _, flag in groups[name, size, 1])
                print(f"{name},{size},18,{old / 1e6:.6f},{new / 1e6:.6f},{old / new:.2f},{reused}")
            return
        if header != HEADER:
            raise SystemExit("Expected the CSV from benchmark_draft.py")
        times = validate(list(reader))
    print("fixture,source_utf16,target_utf16,n_per_revision,v1.3.0_p50_ms,current_p50_ms,median_ratio")
    for name, target in CASES:
        old, new = (median(times[name, i]) for i in (0, 1))
        print(f"{name},66012,{target},18,{old / 1e6:.6f},{new / 1e6:.6f},{old / new:.2f}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--summary", type=Path, metavar="CSV", help="summarize either saved comparison without building")
    mode.add_argument("--preview", action="store_true", help="compare local JSON preview updates with v1.3.1")
    options = parser.parse_args()
    try:
        if options.summary:
            summarize(options.summary)
        else:
            measure(options.preview)
    except (OSError, UnicodeError, csv.Error, subprocess.CalledProcessError) as error:
        parser.error(str(error))
