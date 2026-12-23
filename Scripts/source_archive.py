"""Create a reproducible source-only archive without depending on a Git checkout."""
from hashlib import sha256
from pathlib import Path
import os
import re
import stat
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
FIXED = """
    .gitattributes .gitignore ACKNOWLEDGEMENTS.md CHANGELOG.md CONTRIBUTING.md
    LICENSE Makefile Package.swift PRIVACY.md README.md README_ZH.md SECURITY.md VERSION
    .github/ISSUE_TEMPLATE/bug_report.md .github/ISSUE_TEMPLATE/config.yml
    .github/ISSUE_TEMPLATE/feature_request.md .github/PULL_REQUEST_TEMPLATE.md
    .github/workflows/verify.yml
    Scripts/BenchmarkStream.swift Scripts/benchmark_stream.sh
    Scripts/ExerciseText.swift Scripts/BenchmarkText.swift Scripts/benchmark_text.sh Scripts/check_cli.py
    Examples/OfflineDemo.swift Scripts/check_package.py
    Scripts/check_loopback.py Scripts/package_app.sh Scripts/render_icon.swift Scripts/source_archive.py
    Scripts/verify_bundle.sh script/build_and_run.sh
    Sources/OneclickAI/Resources/ThirdPartyNotices.txt
    Vendor/KeyboardShortcuts/Package.swift Vendor/KeyboardShortcuts/README.md
    Vendor/KeyboardShortcuts/license
    docs/PERFORMANCE.md docs/benchmarks.txt docs/RELEASE_CHECKLIST.md docs/WORKFLOWS.md
    docs/images/app-icon.png docs/images/comparison.png docs/images/menu.png
    docs/images/provider.png docs/images/workbench.png docs/images/workbench-dark.png
    docs/images/social-preview.png
""".split()
PATTERNS = (
    "Sources/OneclickCore/*.swift",
    "Sources/OneclickCLI/*.swift",
    "Sources/OneclickAI/**/*.swift",
    "Sources/OneclickAI/Resources/*.lproj/Localizable.strings",
    "Sources/OneclickAI/Resources/*.lproj/ServicesMenu.strings",
    "Sources/OneclickAI/Resources/*.lproj/InfoPlist.strings",
    "Tests/OneclickCoreTests/*.swift",
    "Tests/OneclickAITests/*.swift",
    "Vendor/KeyboardShortcuts/Sources/KeyboardShortcuts/**/*.swift",
    "Vendor/KeyboardShortcuts/Sources/KeyboardShortcuts/Localization/*.lproj/Localizable.strings",
)
SENSITIVE = re.compile(
    rb"-----BEGIN (?:[A-Z0-9]+ )?PRIVATE KEY-----|(?:gh[pousr]_|github_pat_|sk-)[A-Za-z0-9_-]{25,}"
    rb"|/Users/[a-zA-Z0-9._-]+/|/home/[a-zA-Z0-9._-]+/|AKIA[A-Z0-9]{16}"
)
REFERENCE = re.compile(r'(?:\]\(|(?:href|src|srcset)=")([^")\s]+)')


def collect():
    paths = {ROOT / name for name in FIXED}
    for pattern in PATTERNS:
        matches = set(ROOT.glob(pattern))
        if not matches:
            raise SystemExit(f"No files for {pattern}")
        paths.update(matches)
    files = {}
    for path in sorted(paths):
        name = path.relative_to(ROOT).as_posix()
        if not path.is_file() or path.resolve() != path or any(
            part.startswith(".") and part not in (".github", ".gitattributes", ".gitignore")
            for part in path.relative_to(ROOT).parts
        ):
            raise SystemExit(f"Missing or unsafe file {name}")
        payload = path.read_bytes()
        if path.suffix == ".png":
            if not payload.startswith(b"\x89PNG\r\n\x1a\n"):
                raise SystemExit(f"Invalid PNG {name}")
        else:
            payload.decode("utf-8")
            if SENSITIVE.search(payload):
                raise SystemExit(f"Possible private key, token or local path in {name}")
        files[name] = payload

    for name, data in files.items():
        if not name.endswith(".md"):
            continue
        for reference in REFERENCE.findall(data.decode("utf-8")):
            if reference.startswith(("https://", "http://", "#", "mailto:")):
                continue
            target = os.path.normpath(os.path.join(os.path.dirname(name), reference.split("#")[0]))
            if target not in files and not any(p.startswith(target + "/") for p in files):
                raise SystemExit(f"Broken relative link in {name} to {target}")
    return files


def main():
    version = (ROOT / "VERSION").read_text().strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise SystemExit("Invalid VERSION")
    files = collect()
    output = ROOT / "Build" / f"OneclickAI-{version}-source.zip"
    output.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        staging = Path(temp) / output.name
        with zipfile.ZipFile(staging, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            for name, data in sorted(files.items()):
                info = zipfile.ZipInfo("OneclickAI/" + name, date_time=(1980, 1, 1, 0, 0, 0))
                info.create_system = 3
                mode = 0o755 if name.endswith(".sh") else 0o644
                info.external_attr = (stat.S_IFREG | mode) << 16
                archive.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
        with zipfile.ZipFile(staging) as archive:
            if len(archive.namelist()) != len(files) or archive.testzip() is not None:
                raise SystemExit("Archive verification failed")
        staging.replace(output)
    digest = sha256(output.read_bytes()).hexdigest()
    output.with_suffix(".zip.sha256").write_text(f"{digest}  {output.name}\n")
    print(f"Verified {len(files)} files in Build/{output.name} ({output.stat().st_size:,} bytes)")
    print(f"SHA-256  {digest}")


if __name__ == "__main__":
    main()
