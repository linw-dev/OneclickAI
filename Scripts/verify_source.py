"""Compare a release ZIP against a trusted local commit, without extracting it."""
import argparse
from hashlib import sha256
from io import BytesIO
from pathlib import Path
import re
import subprocess

from source_archive import ROOT, write_archive


def git(*args, data=None):
    return subprocess.run(["git", *args], cwd=ROOT, input=data,
                          stdout=subprocess.PIPE, check=True).stdout


def tree(ref):
    commit = git("rev-parse", "--verify", "--end-of-options", ref + "^{commit}").decode().strip()
    entries = {}
    for item in git("ls-tree", "-rz", commit).split(b"\0"):
        if not item:
            continue
        description, path = item.split(b"\t", 1)
        mode, kind, oid = description.split()
        if kind != b"blob" or mode not in (b"100644", b"100755"):
            raise SystemExit("Only regular files can be packaged")
        entries[path.decode()] = (int(mode, 8), oid)
    # One subprocess, with blob IDs from Git, never untrusted ZIP paths.
    objects = BytesIO(git("cat-file", "--batch", data=b"".join(oid + b"\n" for _, oid in entries.values())))
    files = {}
    for name, (mode, oid) in entries.items():
        actual, kind, size = objects.readline().split()
        payload = objects.read(int(size))
        if kind != b"blob" or actual != oid or objects.read(1) != b"\n":
            raise SystemExit(f"Cannot read Git object for {name}")
        files[name] = (mode, payload)
    return commit, files


def verify(archive, files):
    # Compare the complete container, including modes, directory and any
    # trailing data. Never decompress or execute a downloaded file.
    reference = BytesIO()
    write_archive(reference, files)
    expected = reference.getbuffer()
    if archive.stat().st_size != len(expected) or archive.read_bytes() != expected:
        raise SystemExit("Archive differs from the Git tree or expected ZIP layout")
    digest = sha256(expected).hexdigest()
    if archive.with_suffix(".zip.sha256").read_bytes() != f"{digest}  {archive.name}\n".encode():
        raise SystemExit("Release checksum or filename mismatch")
    return digest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, nargs="?")
    parser.add_argument("--ref", default="HEAD", help="Trusted local tag or commit (default HEAD)")
    args = parser.parse_args()
    commit, files = tree(args.ref)
    version = files["VERSION"][1].decode().strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise SystemExit("Invalid VERSION")
    expected = f"OneclickAI-{version}-source.zip"
    archive = args.archive or ROOT / "Build" / expected
    if archive.name != expected:
        raise SystemExit(f"Expected {expected}")
    digest = verify(archive, files)
    print(f"Verified SHA-256, paths, modes and bytes of {len(files)} files against {commit}.")
    print(f"SHA-256  {digest}")


if __name__ == "__main__":
    main()
