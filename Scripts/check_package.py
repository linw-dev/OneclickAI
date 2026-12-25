"""Check archived benchmark data and run a client from a local versioned dependency."""
import csv
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import zipfile

from source_archive import ROOT


def check_benchmark_reports(library):
    """Exercise the shipped summary tools without Git history, AppKit or new measurements."""
    guide = (library / "docs/PERFORMANCE.md").read_text(encoding="utf-8")
    documented = set(re.findall(r"Scripts/benchmark_\w+\.py --summary docs/[\w.-]+\.csv\b", guide))
    count = 0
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
            count += 1
    if documented:
        raise SystemExit("Missing benchmark inputs for " + ", ".join(sorted(documented)))
    print(f"Verified {count} benchmark reports from the source archive.")


def main():
    version = (ROOT / "VERSION").read_text().strip()
    archive = ROOT / "Build" / f"OneclickAI-{version}-source.zip"
    with tempfile.TemporaryDirectory(prefix="oneclick-client-") as temp:
        workspace = Path(temp).resolve()
        with zipfile.ZipFile(archive) as source:
            source.extractall(workspace)
        library = workspace / "OneclickAI"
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
        manifest = (examples / "Package.swift").read_text()
        local = '.package(name: "OneclickAI", path: "..")'
        repository = '"https://github.com/linw-dev/OneclickAI.git"'
        published = f'.package(url: {repository}, from: "{version}")'
        documented = manifest.replace(local, published)
        guide = (library / "docs" / "CLI.md").read_text()
        if manifest.count(local) != 1 or f"```swift\n{documented}```" not in guide:
            raise SystemExit("Update the complete SwiftPM example in docs/CLI.md")
        client.mkdir()
        # SwiftPM can pass an escaped file URL to Git as a literal path, including %20.
        # A sibling URL still resolves the versioned dependency, even in a temporary path with spaces.
        (client / "Package.swift").write_text(documented.replace(repository, '"../OneclickAI"'))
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
        print(result.decode("utf-8"), end="")
        print(f"Verified a standalone SwiftPM client against the v{version} source archive.")


if __name__ == "__main__":
    main()
