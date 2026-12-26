"""Create a reproducible source-only archive without depending on a Git checkout."""
from hashlib import sha256
from pathlib import Path
import os
import re
import struct
import tempfile
import zipfile
import zlib

ROOT = Path(__file__).resolve().parents[1]
FIXED = """
    .gitattributes .gitignore ACKNOWLEDGEMENTS.md CHANGELOG.md CODE_OF_CONDUCT.md CONTRIBUTING.md
    LICENSE Makefile Package.swift PRIVACY.md README.md README_ZH.md SECURITY.md VERSION
    .github/ISSUE_TEMPLATE/bug_report.yml .github/ISSUE_TEMPLATE/config.yml
    .github/ISSUE_TEMPLATE/feature_request.yml .github/PULL_REQUEST_TEMPLATE.md
    .github/workflows/verify.yml
    Demo/README.md Demo/Samples.swift Demo/build.py Demo/index.html.in Demo/review.css Demo/review.js
    Demo/original.txt Demo/revision.txt
    Scripts/BenchmarkStream.swift Scripts/benchmark_stream.sh
    Scripts/BenchmarkWorkbench.swift Scripts/benchmark_workbench.py Scripts/benchmark_draft.py
    Scripts/ExerciseText.swift Scripts/ExerciseReview.swift
    Scripts/BenchmarkText.swift Scripts/benchmark_text.sh Scripts/check_cli.py
    Examples/Package.swift Examples/OfflineDemo.swift Scripts/check_package.py
    Scripts/check_loopback.py Scripts/package_app.sh Scripts/render_icon.swift Scripts/render_review.swift Scripts/source_archive.py
    Scripts/verify_bundle.sh Scripts/verify_source.py script/build_and_run.sh
    Sources/OneclickAI/Resources/ThirdPartyNotices.txt
    Vendor/KeyboardShortcuts/Package.swift Vendor/KeyboardShortcuts/README.md
    Vendor/KeyboardShortcuts/license
    docs/CLI.md docs/PERFORMANCE.md docs/benchmarks.txt docs/RELEASE_CHECKLIST.md docs/WORKFLOWS.md
    docs/benchmarks-v1.3.0.csv docs/benchmarks-v1.3.0.txt docs/images/app-icon.png
    docs/benchmarks-v1.3.1.csv docs/benchmarks-v1.3.1-vs-1.2.0.csv docs/draft-import-v1.3.1.csv
    docs/benchmarks-v1.4.0.csv docs/benchmarks-v1.4.0-vs-1.3.0.csv docs/benchmarks-v1.4.0-vs-1.2.0.csv
    docs/draft-import-v1.4.0.csv docs/draft-preview-v1.4.0.csv
""".split()
SCREENSHOTS = """
    workbench workbench-dark drafts drafts-dark review review-dark tasks tasks-dark final final-dark
    offline pipeline json-error mapping
    comparison provider menu menu-empty workflow-display workflow-write social-preview
""".split()
FIXED.extend(f"docs/images/{language}{name}.png"
             for language in ("", "zh/") for name in SCREENSHOTS)
PATTERNS = (
    "Sources/OneclickCore/*.swift",
    "Sources/OneclickReview/*.swift",
    "Sources/OneclickCLI/*.swift",
    "Sources/OneclickAI/**/*.swift",
    "Sources/OneclickAI/Resources/*.lproj/Localizable.strings",
    "Sources/OneclickAI/Resources/*.lproj/ServicesMenu.strings",
    "Sources/OneclickAI/Resources/*.lproj/InfoPlist.strings",
    "Tests/OneclickCoreTests/*.swift",
    "Tests/OneclickReviewTests/*.swift",
    "Tests/OneclickAITests/*.swift",
    "Vendor/KeyboardShortcuts/Sources/KeyboardShortcuts/**/*.swift",
    "Vendor/KeyboardShortcuts/Sources/KeyboardShortcuts/Localization/*.lproj/Localizable.strings",
)
SENSITIVE = re.compile(
    rb"-----BEGIN (?:[A-Z0-9]+ )?PRIVATE KEY-----|(?:gh[pousr]_|github_pat_|sk-)[A-Za-z0-9_-]{25,}"
    rb"|/Users/[a-zA-Z0-9._-]+/|/home/[a-zA-Z0-9._-]+/|AKIA[A-Z0-9]{16}"
)
REFERENCE = re.compile(r'(?:\]\(|(?:href|src|srcset)=")([^")\s]+)')


def check_image(name, data):
    """Only public sRGB exports. Reject comments, display profiles and unknown metadata."""
    def require(condition):
        if not condition:
            raise SystemExit(f"Invalid PNG or unexpected metadata in {name}")

    require(data.startswith(b"\x89PNG\r\n\x1a\n"))
    offset, seen = 8, set()
    while offset + 12 <= len(data):
        length, kind = struct.unpack_from(">I4s", data, offset)
        end = offset + 8 + length
        require(end + 4 <= len(data))
        checksum = struct.unpack_from(">I", data, end)[0]
        require(zlib.crc32(data[offset + 4:end]) == checksum)
        chunk = data[offset + 8:end]
        require(kind == b"IDAT" or kind not in seen)
        if kind == b"IHDR":
            require(not seen and length == 13)
            width, height = struct.unpack_from(">II", chunk)
            require(0 < width <= 4096 and 0 < height <= 4096)
            if name.endswith("social-preview.png"):
                require((width, height) == (1280, 640) and len(data) < 1_000_000)
        elif kind == b"sRGB":
            require(length == 1 and chunk[0] <= 3)
        elif kind == b"eXIf" and b"IHDR" in seen:
            # AppKit adds a big-endian TIFF header and three tags only.
            metadata = struct.pack(">2sHIH", b"MM", 42, 8, 1)
            metadata += struct.pack(">HHIIIH", 0x8769, 4, 1, 26, 0, 3)
            metadata += struct.pack(">HHIHH", 0xA001, 3, 1, 1, 0)  # sRGB
            metadata += struct.pack(">HHII", 0xA002, 4, 1, width)
            metadata += struct.pack(">HHIII", 0xA003, 4, 1, height, 0)
            require(chunk == metadata)
        elif kind == b"IEND":
            require(length == 0 and end + 4 == len(data))
        else:
            require(kind == b"IDAT")
        seen.add(kind)
        offset = end + 4
    require({b"IHDR", b"sRGB", b"IDAT", b"IEND"} <= seen)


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
            check_image(name, payload)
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


def write_archive(output, files):
    # Fixed metadata and stored entries make the bytes independent of zlib
    # versions. Both the release builder and verifier use this public layout.
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_STORED) as archive:
        for name, (mode, data) in sorted(files.items()):
            info = zipfile.ZipInfo("OneclickAI/" + name, date_time=(1980, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = mode << 16
            archive.writestr(info, data)


def main():
    version = (ROOT / "VERSION").read_text().strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise SystemExit("Invalid VERSION")
    files = collect()
    output = ROOT / "Build" / f"OneclickAI-{version}-source.zip"
    output.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        staging = Path(temp) / output.name
        write_archive(staging, {path: (0o100755 if path.endswith(".sh") else 0o100644, data)
                                for path, data in files.items()})
        with zipfile.ZipFile(staging) as archive:
            if len(archive.namelist()) != len(files) or archive.testzip() is not None:
                raise SystemExit("Archive verification failed")
        digest = sha256(staging.read_bytes()).hexdigest()
        checksum = staging.with_suffix(".zip.sha256")
        checksum.write_bytes(f"{digest}  {output.name}\n".encode())
        staging.replace(output)
        checksum.replace(output.with_suffix(".zip.sha256"))
    print(f"Verified {len(files)} files in Build/{output.name} ({output.stat().st_size:,} bytes)")
    print(f"SHA-256  {digest}")


if __name__ == "__main__":
    main()
