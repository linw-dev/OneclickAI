"""Check the demo, published guides and measurements, then run a versioned Swift client."""
import base64
import csv
import hashlib
from html.parser import HTMLParser
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import zipfile

from source_archive import REFERENCE, ROOT, heading_ids


class DemoControls(HTMLParser):
    """The public preview only needs a checkbox template and preset actions."""

    def __init__(self):
        super().__init__()
        self.downloads = {}
        self.checkboxes = 0

    def handle_starttag(self, tag, attrs):
        fields = dict(attrs)
        if tag in {"form", "textarea", "iframe", "embed", "object"} or "contenteditable" in fields:
            raise SystemExit("Use only preset actions in the public demo")
        if tag == "input":
            if fields.get("type") != "checkbox":
                raise SystemExit("The demo must not accept real drafts")
            self.checkboxes += 1
        if tag == "a" and "download" in fields:
            key = fields.get("id")
            if key in self.downloads:
                raise SystemExit("Duplicate demo download link")
            self.downloads[key] = fields.get("href")


def check_demo(library, version):
    """Cross-check the built tour and the archived guides, without visiting any links."""
    demo = ROOT / "Build/Demo"
    page = (demo / "index.html").read_text(encoding="utf-8")
    preview = (library / "docs/images/social-preview.png").read_bytes()
    if (demo / ".nojekyll").read_bytes() or (demo / "social-preview.png").read_bytes() != preview:
        raise SystemExit("Check the Pages marker and social preview against the archive")

    digests = []
    # The first script holds JSON samples. Only the archived JavaScript may run.
    for element, extension, count in (("style", "css", 1), ("script", "js", 2)):
        text = "\n".join((library / "Demo" / f"{name}.{extension}").read_text(encoding="utf-8")
                         for name in ("review", "mac"))
        if len(re.findall(fr"<{element}\b", page)) != count or f"<{element}>{text}</{element}>" not in page:
            raise SystemExit(f"Demo page differs from the archived {extension} sources")
        digest = base64.b64encode(hashlib.sha256(text.encode("utf-8")).digest()).decode("ascii")
        digests.append(f"{element}-src 'sha256-{digest}'")
    policy = "default-src 'none'; img-src data:; " + "; ".join(digests) + "; base-uri 'none'; form-action 'none'"
    if f'http-equiv="Content-Security-Policy" content="{policy}"' not in page.partition("<style>")[0]:
        raise SystemExit("Demo policy must match the archived stylesheet and script")

    repo = "https://github.com/linw-dev/OneclickAI"
    site = "https://linw-dev.github.io/OneclickAI/"
    tag = f"v{version}"
    release = f"{repo}/releases/tag/{tag}"
    asset = f"{repo}/releases/download/{tag}/OneclickAI-{version}"
    archive = asset + "-source.zip"
    dmg = asset + "-macOS-universal-adhoc.dmg"
    reviewer = asset + "-offline.html"
    controls = DemoControls()
    controls.feed(page)
    controls.close()
    downloads = {"offline": reviewer, "checksum": reviewer + ".sha256",
                 "mac-download": dmg, "mac-checksum": dmg + ".sha256"}
    if controls.checkboxes != 1 or controls.downloads != downloads:
        raise SystemExit("Check the demo checkbox and versioned Mac and reviewer downloads")
    routes = {
        "README.md": ("en", "mac-app"),
        "README_ZH.md": ("zh", "mac-应用"),
        "docs/CLI.md": (None, "offline-review--离线审阅"),
        "Portable/README.md": (None, None),
    }
    examples = re.search(r'<script type="application/json" id="examples">(.*?)</script>', page, re.S)
    tabs = re.findall(r'<button role="tab" id="([^"]+)"', page)
    if not examples or not tabs or tabs[0] != "meeting" or len(set(tabs)) != len(tabs):
        raise SystemExit("Check the demo examples and tab IDs")
    data = json.loads(examples[1])
    if set(data) != {"en", "zh"} or any(set(items) != set(tabs) for items in data.values()):
        raise SystemExit("Demo tabs and bilingual samples must agree")

    links = set(re.findall(r'<a\b[^>]*\bhref="([^"]+)"', page))
    expected = {f"{repo}/blob/main/{file}" + ("#" + anchor if anchor else "")
                for file, (_, anchor) in routes.items()}
    expected.update({repo, release, f"{repo}/blob/main/docs/PERFORMANCE.md", "#zh", "#en", "#en/meeting", *downloads.values()})
    if links != expected or f"OneclickAI {tag}" not in page:
        raise SystemExit(f"Check the {tag} demo links to the release, quick starts and offline review")

    for file, (language, anchor) in routes.items():
        guide = (library / file).read_text(encoding="utf-8")
        if anchor and anchor not in heading_ids(guide):
            raise SystemExit(f"Missing demo destination in {file} at #{anchor}")
        urls = set(REFERENCE.findall(guide))
        downloads = set()
        if file != "Portable/README.md":
            downloads.update({archive, archive + ".sha256"})
        if file != "docs/CLI.md":
            downloads.update({reviewer, reviewer + ".sha256"})
        if language:
            downloads.update({release, dmg, dmg + ".sha256"})
            image = "docs/images/" + ("zh/" if language == "zh" else "") + "download-macos.svg"
            header = guide.partition("\n## ")[0]
            if (f'<a href="{dmg}"><img src="{image}"' not in header
                    or f'href="#{anchor}"' not in header or f'href="{dmg}.sha256"' not in header):
                raise SystemExit(f"Check the Mac download button and installation links in {file}")
            if re.findall(r"^git switch --detach (\S+)", guide, re.M) != [tag]:
                raise SystemExit(f"Check the {tag} checkout command in {file}")
            start = site + "#" + language
            timings = site + "benchmarks/#" + language
            valid = {start, timings} | {f"{start}/{name}" for name in tabs}
            if not {start, timings} <= urls or any(u not in valid for u in urls if u.startswith(site)):
                raise SystemExit(f"Check the {language} demo links in {file}")
        if {u for u in urls if u.startswith(repo + "/releases/")} != downloads:
            raise SystemExit(f"Check the {tag} release and download links in {file}")
    print(f"Verified {tag} demo assets, policy and bilingual links against the source archive.")


# Publishing requires complete paired runs. The standalone summary tools
# also accept short exploratory runs and source copies without Git history.
RELEASE_REPORTS = {
    "benchmarks-v1.5.0.csv": ("v1.4.0", 78, 780),
    "benchmarks-v1.5.0-cli.csv": ("v1.4.0", 32, 320),
    "benchmarks-v1.5.0-cli-file.csv": ("v1.4.0", 33, 330),
    "benchmarks-v1.5.0-stream.csv": ("v1.4.0", 11, 110),
    "draft-import-v1.5.0.csv": ("v1.4.0", 3, 108),
    "draft-preview-v1.5.0.csv": ("v1.4.0", 12, 432),
    "benchmarks-v1.6.0.csv": ("v1.5.0", 95, 950),
    "benchmarks-v1.6.0-cli.csv": ("v1.5.0", 43, 430),
    "benchmarks-v1.6.0-cli-file.csv": ("v1.5.0", 44, 440),
    "benchmarks-v1.6.0-stream.csv": ("v1.5.0", 11, 110),
    "draft-import-v1.6.0.csv": ("v1.5.0", 3, 108),
    "draft-preview-v1.6.0.csv": ("v1.5.0", 12, 432),
}


def check_release_data(path, summaries, guide):
    with path.open(encoding="utf-8", newline="") as stream:
        records = list(csv.DictReader(stream))
    baseline, metrics, samples = RELEASE_REPORTS[path.name]
    if (len(summaries) != metrics or len(records) != samples
            or not all(r.get(f"{baseline}_p50_ms") and r.get("current_p50_ms") for r in summaries)):
        raise SystemExit(f"Expected a complete {baseline} comparison in {path.name}")
    if path.name.startswith("draft-"):
        # The native runner already checks every batch, revision and case.
        measured = {r["commit"] for r in records if r["batch"] in {"2", "3"}}
        if len(measured) != 1 or not all(f"/commit/{commit})" in guide for commit in measured):
            raise SystemExit(f"Document the measured revision in {path.name}")
        return
    fixtures = {r["fixture"] for r in summaries}
    if path.name.endswith("-stream.csv"):
        peaks = fixtures
        if not all(name.startswith("stream_") for name in fixtures):
            raise SystemExit(f"Expected stream measurements in {path.name}")
    elif path.name.endswith(("-cli.csv", "-cli-file.csv")):
        peaks = set()
        regular = path.name.endswith("-cli-file.csv")
        if not all(name.startswith("cli_") and name.startswith("cli_file_") == regular for name in fixtures):
            raise SystemExit(f"Wrong CLI input method in {path.name}")
    else:
        peaks = {"unique_500k", "unique_repeated_500k"}
        if not peaks <= fixtures:
            raise SystemExit(f"Missing deduplication measurements in {path.name}")
    for row in records:
        name = row["fixture"]
        if bool(row["peak_KiB"]) != (name in peaks):
            raise SystemExit(f"Check peak memory data for {name} in {path.name}")
        comparison = name == "sentence" or name.startswith(("review_", "notes_"))
        if bool(row["edits"]) != comparison:
            raise SystemExit(f"Check edit counts for {name} in {path.name}")


def check_benchmark_reports(library):
    """Exercise the shipped summary tools without Git history, AppKit or new measurements."""
    guide = (library / "docs/PERFORMANCE.md").read_text(encoding="utf-8")
    documented = set(re.findall(r"Scripts/benchmark_\w+\.py --summary docs/[\w.-]+\.csv\b", guide))
    seen = set()
    published = {}
    for pattern, runner in (("benchmarks-v*.csv", "benchmark_workbench.py"),
                            ("draft-import-v*.csv", "benchmark_draft.py"),
                            ("draft-preview-v*.csv", "benchmark_draft.py")):
        script = library / "Scripts" / runner
        reports = sorted((library / "docs").glob(pattern))
        if not script.is_file() or not reports:
            raise SystemExit(f"Missing benchmark script or data for {runner}")
        for path in reports:
            # Check the documented invocation, but never execute a command taken from Markdown.
            args = [f"Scripts/{runner}", "--summary", f"docs/{path.name}"]
            command = " ".join(args)
            if command not in documented:
                raise SystemExit(f"Update the benchmark command for {path.name} in docs/PERFORMANCE.md")
            documented.remove(command)
            result = subprocess.run([sys.executable, "-IB", *args], cwd=library, text=True,
                                    stdout=subprocess.PIPE, timeout=30)
            rows = list(csv.DictReader(result.stdout.splitlines()))
            if result.returncode or not rows or not all(row.get("median_ratio") for row in rows):
                raise SystemExit(f"Expected paired benchmark results for {path.name}")
            if path.name in RELEASE_REPORTS:
                check_release_data(path, rows, guide)
                if RELEASE_REPORTS[path.name][0] == "v1.5.0":
                    published[path.name] = rows
            seen.add(path.name)
    missing = RELEASE_REPORTS.keys() - seen
    if missing:
        raise SystemExit("Missing release reports for " + ", ".join(sorted(missing)))
    if documented:
        raise SystemExit("Missing benchmark inputs for " + ", ".join(sorted(documented)))
    print(f"Verified {len(seen)} benchmark reports from the source archive.")
    check_explorer(library, published)


def check_explorer(library, reports):
    """Rebuild without Git or Swift and check every displayed case against the release summary tools."""
    relative = "Build/Demo/benchmarks/index.html"
    subprocess.run([sys.executable, "-IB", "Demo/Benchmarks/build.py"], cwd=library, check=True, timeout=30)
    source = (library / relative).read_bytes()
    if source != (ROOT / relative).read_bytes():
        raise SystemExit("The benchmark page differs from the archived sources")
    page = source.decode("utf-8")
    embedded = re.findall(r'<script id="bench" type="application/json">(.+?)</script>', page)
    if len(embedded) != 1 or page.count("<script") != 2:
        raise SystemExit("Expected only benchmark data and the viewer script")
    for tag, file in [("style", "viewer.css"), ("script", "viewer.js")]:
        text = (library / "Demo/Benchmarks" / file).read_bytes()
        code = base64.b64encode(hashlib.sha256(text).digest()).decode("ascii")
        if (f"{tag}-src 'sha256-{code}'" not in page.partition("<style>")[0]
                or f"<{tag}>{text.decode('utf-8')}</{tag}>" not in page):
            raise SystemExit(f"Check the benchmark page policy and archived {file}")

    data = json.loads(embedded[0])
    groups = data["files"]
    rows = data["rows"]
    count = sum(RELEASE_REPORTS[name][2] for name in reports)
    if (len(groups) != 6 or set(groups.values()) != set(reports) or data["records"] != count
            or len(rows) != len({r["id"] for r in rows}) or len(rows) != sum(map(len, reports.values()))
            or f"The {count:,} records" not in page or f"原始 {count:,} 行" not in page):
        raise SystemExit("Incomplete benchmark page or incorrect observation counts")
    ids = set()
    for group, name in groups.items():
        items = [r for r in rows if r["group"] == group]
        if len(items) != len(reports[name]):
            raise SystemExit(f"Check the benchmark group for {name}")
        for item, expected in zip(items, reports[name]):
            size = int(expected["target_utf16" if group == "replace" else "input_bytes"])
            key = expected["fixture"]
            samples = int(expected.get("n_per_revision", "5"))
            case = f"{group}-{key}-{size}"
            ids.add(case)
            if (item["id"] != case or item["key"] != key or item["input"] != size
                    or [len(side) for side in item["times"]] != [samples, samples]
                    or f"{item['ratio']:.2f}" != expected["median_ratio"]):
                raise SystemExit(f"Check benchmark identity, samples and ratio for {case}")
            for side, tag in enumerate(("v1.5.0", "current")):
                # Even sample counts can put the median halfway between nanoseconds.
                actual = item["ab"[side]]
                if abs(actual - float(expected[tag + "_p50_ms"])) > 0.000000501:
                    raise SystemExit(f"Check p50 in {case}")
                if samples == 5:
                    peak = f"{item['peak'][side]:.1f}" if "peak" in item else ""
                    edits = str(item["choices"][side]) if "choices" in item else ""
                    if (f"{item['tails'][side]:.6f}" != expected[tag + "_p95_ms"]
                            or peak != expected[tag + "_peak_MiB"] or edits != expected[tag + "_edits"]):
                        raise SystemExit(f"Check p95, edits and peak memory for {case}")
                elif group == "preview":
                    field = ("baseline", "current")[side] + "_layout_reused"
                    if item["layouts"][side] != int(expected[field]):
                        raise SystemExit(f"Check layout reuse for {case}")

    prefix = "https://linw-dev.github.io/OneclickAI/benchmarks/"
    routes = {prefix + "#" + lang + suffix for lang in ("en", "zh") for suffix in [""] + ["/" + k for k in ids]}
    for file in ("docs/PERFORMANCE.md", "Demo/README.md", "PRIVACY.md"):
        links = set(REFERENCE.findall((library / file).read_text(encoding="utf-8")))
        if any(u not in routes for u in links if u.startswith(prefix)):
            raise SystemExit(f"Check benchmark links in {file}")
    print(f"Verified {len(ids)} interactive benchmarks against {count:,} records from the source archive.")


def check_rebuild(library, archive):
    # A local fixture must not enter a second-generation ZIP. Check from
    # the extracted source before creating a Git repository in it.
    with tempfile.NamedTemporaryFile(dir=library / "Tests/OneclickReviewTests", suffix=".swift") as extra:
        extra.write(b"// A private test draft.\n")
        extra.flush()
        subprocess.run([sys.executable, "-IB", "Scripts/source_archive.py"], cwd=library,
                       stdout=subprocess.PIPE, timeout=60, check=True)
    for path in (archive, archive.with_suffix(".zip.sha256")):
        if (library / "Build" / path.name).read_bytes() != path.read_bytes():
            raise SystemExit("The source ZIP or checksum changed after extraction")
    print("Rebuilt the same ZIP and checksum with an unlisted Swift file present.")


def check_make_paths(library, version):
    # Skip compilation and install a placeholder inside a disposable directory.
    with tempfile.TemporaryDirectory() as folder:
        # Nested make calls must not inherit an installation path or make
        # options from the developer's shell or the outer invocation.
        env = {"HOME": folder, "TMPDIR": folder, "PATH": os.environ.get("PATH", os.defpath)}
        prefix = 'tools "$5"'
        staged = Path(folder) / "Build/bin/oneclick"
        staged.parent.mkdir(parents=True)
        staged.write_bytes(b"sample")
        subprocess.run(["make", "-f", library / "Makefile", "-o", "cli", "install-cli", f"PREFIX={prefix}"],
                       cwd=folder, env=env, check=True, stdout=subprocess.PIPE, timeout=15)
        installed = Path(folder) / prefix / "bin/oneclick"
        if not installed.is_file() or installed.read_bytes() != staged.read_bytes():
            raise SystemExit("Check install-cli with a literal PREFIX")

        # Reaching the missing checksum proves the verifier found the right file.
        html = Path(folder) / prefix / f"OneclickAI-{version}-offline.html"
        html.write_bytes(b"sample")
        result = subprocess.run(["make", "verify-portable", f"PORTABLE_HTML={html}"],
                                cwd=library, env=env, capture_output=True, timeout=15)
        if not result.returncode or b"Check the HTML checksum file." not in result.stderr:
            raise SystemExit("Check verify-portable with a literal PORTABLE_HTML")


def main():
    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    archive = ROOT / "Build" / f"OneclickAI-{version}-source.zip"
    with tempfile.TemporaryDirectory(prefix="oneclick-client-") as temp:
        workspace = Path(temp).resolve()
        with zipfile.ZipFile(archive) as source:
            source.extractall(workspace)
        library = workspace / "OneclickAI"
        check_rebuild(library, archive)
        check_make_paths(library, version)
        check_demo(library, version)
        check_benchmark_reports(library)
        # Keep the generated repository, dummy identity and tag in the temp dir.
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        env.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1",
                   GIT_ALLOW_PROTOCOL="file", GIT_TERMINAL_PROMPT="0")
        for args in (["init", "--quiet"], ["add", "."],
                     ["-c", "user.name=OneclickAI test", "-c", "user.email=test@example.invalid",
                      "commit", "--quiet", "-m", "Package fixture"],
                     ["tag", "v" + version]):
            subprocess.run(["git", *args], cwd=library, check=True, env=env)
        client = workspace / "Consumer"
        examples = library / "Examples"
        manifest = (examples / "Package.swift").read_text(encoding="utf-8")
        local = '.package(name: "OneclickAI", path: "..")'
        repository = '"https://github.com/linw-dev/OneclickAI.git"'
        published = f'.package(url: {repository}, from: "{version}")'
        documented = manifest.replace(local, published)
        guide = (library / "docs" / "CLI.md").read_text(encoding="utf-8")
        if manifest.count(local) != 1 or f"```swift\n{documented}```" not in guide:
            raise SystemExit("Update the complete SwiftPM example in docs/CLI.md")
        client.mkdir()
        # SwiftPM can pass an escaped file URL to Git as a literal path, including %20.
        # A sibling URL still resolves the versioned dependency, even in a temporary path with spaces.
        (client / "Package.swift").write_text(documented.replace(repository, '"../OneclickAI"'), encoding="utf-8")
        (client / "OfflineDemo.swift").write_bytes((examples / "OfflineDemo.swift").read_bytes())

        def run_demo(folder):
            return subprocess.run(["swift", "run", "OfflineDemo"], cwd=folder, env=env, check=True,
                                  stdout=subprocess.PIPE, timeout=300).stdout

        # Also exercise the documented, offline checkout path. No GitHub fetch.
        result = run_demo(client)
        resolved = client / "Package.resolved"
        pins = json.loads(resolved.read_bytes())["pins"] if resolved.is_file() else []
        if not any(pin["identity"] == "oneclickai" and pin["state"].get("version") == version for pin in pins):
            raise SystemExit(f"SwiftPM did not select OneclickAI {version}")
        if run_demo(examples) != result:
            raise SystemExit("Different results from local and versioned Swift packages")
        sys.stdout.flush()
        sys.stdout.buffer.write(result)
        print(f"Verified a standalone SwiftPM client against the v{version} source archive.")


if __name__ == "__main__":
    main()
