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
MANIFEST = "Scripts/source-files.txt"
SENSITIVE = re.compile(
    rb"-----BEGIN (?:[A-Z0-9]+ )?PRIVATE KEY-----|(?:gh[pousr]_|github_pat_|sk-)[A-Za-z0-9_-]{25,}"
    rb"|/Users/[a-zA-Z0-9._-]+/|/home/[a-zA-Z0-9._-]+/|AKIA[A-Z0-9]{16}"
)
REFERENCE = re.compile(r'(?:\]\(|(?:href|src|srcset)=")([^")\s]+)')


def heading_ids(guide):
    """Fragment names for the simple ATX headings used as guide destinations."""
    headings = re.findall(r"^#{1,6} +(.+)$", guide, re.M)
    return {re.sub(r"[^\w -]", "", heading.strip().lower()).replace(" ", "-") for heading in headings}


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


def read_source(name):
    path = ROOT / name
    if not path.is_file() or path.resolve() != path:
        raise SystemExit(f"Missing or unsafe file {name}")
    return path.read_bytes()


def collect():
    # A source ZIP has no Git index. Use the same explicit set in both
    # environments so a local Swift file or translation cannot slip in.
    manifest = read_source(MANIFEST)
    names = manifest.decode("utf-8").splitlines()
    if (names != sorted(names) or len(set(s.casefold() for s in names)) != len(names)
            or not {MANIFEST, "VERSION", "LICENSE", "Package.swift"}.issubset(names)):
        raise SystemExit(f"Check the sorted, unique paths in {MANIFEST}")
    files = {}
    for name in names:
        parts = name.split("/")
        if (not re.fullmatch(r"[A-Za-z0-9_./+-]+", name)
                or any(not part or (part.startswith(".") and part not in
                       {".github", ".gitattributes", ".gitignore"}) for part in parts)):
            raise SystemExit(f"Unsafe path in {MANIFEST}: {name!r}")
        payload = manifest if name == MANIFEST else read_source(name)
        if name.endswith(".png"):
            check_image(name, payload)
        else:
            payload.decode("utf-8")
            if SENSITIVE.search(payload):
                raise SystemExit(f"Possible private key, token or local path in {name}")
        files[name] = payload

    guides = {name: data.decode("utf-8") for name, data in files.items() if name.endswith(".md")}
    sections = {name: heading_ids(text) for name, text in guides.items()}
    for name, text in guides.items():
        for reference in REFERENCE.findall(text):
            if reference.startswith(("https://", "http://", "mailto:")):
                continue
            path, _, fragment = reference.partition("#")
            target = os.path.normpath(os.path.join(os.path.dirname(name), path)) if path else name
            if target not in files and not any(p.startswith(target + "/") for p in files):
                raise SystemExit(f"Broken relative link in {name} to {target}")
            if fragment and target in sections and fragment not in sections[target]:
                raise SystemExit(f"Missing section in {name} link to {reference}")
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


def build(check=None):
    files = collect()
    version = files["VERSION"].decode("utf-8").strip()
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Invalid VERSION")
    output = ROOT / "Build" / f"OneclickAI-{version}-source.zip"
    if output.parent.is_symlink():
        raise SystemExit("Build must be a local directory")
    output.parent.mkdir(exist_ok=True)
    sidecar = output.with_suffix(".zip.sha256")
    if any(p.is_symlink() or (p.exists() and not p.is_file()) for p in (output, sidecar)):
        raise SystemExit("Expected regular files for the source ZIP and checksum")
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
        if check is not None:
            check(staging)
        staging.replace(output)
        checksum.replace(sidecar)
    print(f"Verified {len(files)} files in Build/{output.name} ({output.stat().st_size:,} bytes)")
    print(f"SHA-256  {digest}")


if __name__ == "__main__":
    build()
