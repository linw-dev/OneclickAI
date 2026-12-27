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

TEST = "Tests/OneclickAITests/NativeDraftBenchmarkTests.swift"
HEADER = ["batch", "commit", "fixture", "source_utf16", "target_utf16", "sample", "elapsed_ns"]
ORDER = (0, 1, 1, 0)
CASES = [("switch_short", 14), ("same_short", 14), ("switch_equal", 66_012)]
PREVIEW_RELEASES = {
    "v1.3.1": "bb1af36742e40e1503c99f00751b6c7d117e2881",
    "v1.4.0": "7253cd02f57fd3748dff475aa71ce2b8f2d22b3d",
    "v1.5.0": "5839e6214f97e5cb113988daa4187e50039bfd89",
}
IMPORT_RELEASES = {
    "v1.3.0": "df6ebe516b6ea51e0d45f6fe62714ac5940be677",
    **PREVIEW_RELEASES,
}
PREVIEW_TEST = "Tests/OneclickAITests/NativePreviewBenchmarkTests.swift"
LEGACY_HEADER = ["batch", "commit", "fixture", "input_bytes", "sample", "elapsed_ns", "reused"]
LEGACY_CASES = [(name, str(n)) for n in (65_536, 262_144) for name in ("front", "middle", "tail", "selected")]
PREVIEW_HEADER = LEGACY_HEADER + ["layout_reused"]
PREVIEW_CASES = [(name, str(n)) for n in (65_536, 262_144)
                 for name in ("front", "quarter", "middle", "tail", "selected", "selected_middle")]


def validate(rows):
    expected = [(batch, name, str(target), str(i)) for batch in range(1, 5)
                for name, target in CASES for i in range(1, 10)]
    if len(rows) != len(expected) or len(rows[0]) != len(HEADER):
        raise SystemExit("Expected 108 samples in four batches")
    version = next((v for v, commit in IMPORT_RELEASES.items() if rows[0][1] == commit), None)
    if version is None:
        raise SystemExit("Unexpected draft import baseline")
    commits = {0: IMPORT_RELEASES[version]}
    times = {}
    for line, (row, (batch, name, target, sample)) in enumerate(zip(rows, expected), 2):
        side = ORDER[batch - 1]
        if (len(row) != len(HEADER) or row[0] != str(batch) or not re.fullmatch("[0-9a-f]{40}", row[1])
                or commits.setdefault(side, row[1]) != row[1] or row[2:6] != [name, "66012", target, sample]
                or not re.fullmatch("[1-9][0-9]{0,19}", row[6]) or int(row[6]) >= 2**64):
            raise SystemExit(f"Unexpected sample on CSV line {line}")
        times.setdefault((name, side), []).append(int(row[6]))
    if commits[1] == commits[0]:
        raise SystemExit("Expected a second revision")
    return version, times


def validate_preview(rows, header=PREVIEW_HEADER):
    legacy = header == LEGACY_HEADER
    cases = LEGACY_CASES if legacy else PREVIEW_CASES
    expected = [(batch, name, size, str(i)) for batch in range(1, 5)
                for name, size in cases for i in range(1, 10)]
    if len(rows) != len(expected) or len(rows[0]) != len(header):
        raise SystemExit(f"Expected {len(expected)} preview samples in four batches")
    version = next((v for v, commit in PREVIEW_RELEASES.items() if rows[0][1] == commit), None)
    if version is None or (legacy and version != "v1.3.1"):
        raise SystemExit("Unexpected JSON preview baseline")
    commits = {0: PREVIEW_RELEASES[version]}
    groups = {}
    for line, (row, (batch, name, size, sample)) in enumerate(zip(rows, expected), 2):
        side = ORDER[batch - 1]
        if (len(row) != len(header) or row[0] != str(batch) or not re.fullmatch("[0-9a-f]{40}", row[1])
                or commits.setdefault(side, row[1]) != row[1] or row[2:5] != [name, size, sample]
                or not re.fullmatch("[1-9][0-9]{0,19}", row[5]) or int(row[5]) >= 2**64
                or any(flag not in ("0", "1") for flag in row[6:])):
            raise SystemExit(f"Unexpected preview sample on CSV line {line}")
        # v1.3.1 mounted a new pane. v1.4.0 could reuse the tail only.
        # From v1.5.0 a selected pane can transfer its layout, never its view.
        view, layout = int(row[6]), int(row[-1])
        modern = not legacy and (side == 1 or version == "v1.5.0")
        tail = name == "tail" and (side == 1 or version != "v1.3.1")
        same = tail or (modern and name in ("quarter", "middle"))
        transferred = modern and name in ("selected", "selected_middle")
        if (view and not same) or (view != layout and not transferred):
            raise SystemExit(f"Unexpected reuse flags on CSV line {line}")
        groups.setdefault((name, size, side), []).append((int(row[5]), view, layout))
    if commits[1] == commits[0]:
        raise SystemExit("Expected a second revision")
    return version, cases, groups


def measure(preview, version):
    if sys.platform != "darwin":
        raise SystemExit("Measuring the SwiftUI editor requires macOS. Use --summary to read existing results.")
    from verify_source import tree

    # Use trusted, committed packages. Never extract a downloaded archive.
    baseline, test, selector, marker, header, check = (
        (PREVIEW_RELEASES[version], PREVIEW_TEST, "benchmarkJSONPreviewUpdate", "JSONPreview", PREVIEW_HEADER, validate_preview)
        if preview else (IMPORT_RELEASES[version], TEST, "benchmarkNativeDraftImport", "NativeDraft", HEADER, validate)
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
            if preview and commit == PREVIEW_RELEASES["v1.3.1"]:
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
        if header in (LEGACY_HEADER, PREVIEW_HEADER):
            version, cases, groups = validate_preview(list(reader), header)
            columns = f"fixture,input_bytes,n_per_revision,{version}_p50_ms,current_p50_ms,median_ratio,current_reused"
            print(columns + (",baseline_layout_reused,current_layout_reused" if header == PREVIEW_HEADER else ""))
            for name, size in cases:
                first, second = (groups[name, size, i] for i in (0, 1))
                old, new = (median(row[0] for row in samples) for samples in (first, second))
                reused = sum(row[1] for row in second)
                line = f"{name},{size},18,{old / 1e6:.6f},{new / 1e6:.6f},{old / new:.2f},{reused}"
                if header == PREVIEW_HEADER:
                    line += f",{sum(row[2] for row in first)},{sum(row[2] for row in second)}"
                print(line)
            return
        if header != HEADER:
            raise SystemExit("Expected the CSV from benchmark_draft.py")
        version, times = validate(list(reader))
    print(f"fixture,source_utf16,target_utf16,n_per_revision,{version}_p50_ms,current_p50_ms,median_ratio")
    for name, target in CASES:
        old, new = (median(times[name, i]) for i in (0, 1))
        print(f"{name},66012,{target},18,{old / 1e6:.6f},{new / 1e6:.6f},{old / new:.2f}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--summary", type=Path, metavar="CSV", help="summarize either saved comparison without building")
    mode.add_argument("--preview", action="store_true", help="compare local JSON preview updates (default baseline v1.4.0)")
    parser.add_argument("--baseline", choices=IMPORT_RELEASES,
                        help="pinned release (default v1.3.0 for imports, v1.4.0 for --preview)")
    options = parser.parse_args()
    if options.summary and options.baseline:
        parser.error("--summary reads the baseline from the CSV")
    if options.preview and options.baseline and options.baseline not in PREVIEW_RELEASES:
        parser.error("JSON preview comparisons require v1.3.1 or later")
    try:
        if options.summary:
            summarize(options.summary)
        else:
            measure(options.preview, options.baseline or ("v1.4.0" if options.preview else "v1.3.0"))
    except (OSError, UnicodeError, csv.Error, subprocess.CalledProcessError) as error:
        parser.error(str(error))
