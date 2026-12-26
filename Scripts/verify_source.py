"""Compare a release ZIP against a trusted local commit, without extracting it."""
import argparse
from hashlib import sha256
from io import BytesIO
import os
from pathlib import Path
import re
import subprocess

from source_archive import ROOT, build, write_archive


def git(*args, data=None):
    # Stay in this checkout and never fetch missing objects from a partial clone.
    env = dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")
    return subprocess.run(["git", "--no-replace-objects", "--git-dir=.git", *args], cwd=ROOT,
                          input=data, stdout=subprocess.PIPE, check=True, env=env).stdout


def tree(ref):
    if not (ROOT / ".git").exists():
        raise SystemExit("Run verification in a trusted Git checkout. An extracted ZIP can use make source-archive.")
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
        header = objects.readline().split()
        if len(header) != 3 or header[:2] != [oid, b"blob"]:
            raise SystemExit(f"Missing local Git object for {name}")
        payload = objects.read(int(header[2]))
        if objects.read(1) != b"\n":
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
    parser.add_argument("--build", action="store_true", help="Check a fresh staged pair against HEAD before replacing it")
    args = parser.parse_args()
    if args.build and (args.archive is not None or args.ref != "HEAD"):
        parser.error("--build verifies the working tree against HEAD and writes to Build")
    commit, files = tree(args.ref)
    if "VERSION" not in files:
        raise SystemExit("The selected commit has no VERSION file")
    version = files["VERSION"][1].decode().strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise SystemExit("Invalid VERSION")
    expected = f"OneclickAI-{version}-source.zip"
    archive = args.archive or ROOT / "Build" / expected
    if archive.name != expected:
        raise SystemExit(f"Expected {expected}")
    if args.build:
        build(check=lambda staged: verify(staged, files))
    digest = verify(archive, files)
    print(f"Verified SHA-256, paths, modes and bytes of {len(files)} files against {commit}.")
    print(f"SHA-256  {digest}")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError:
        raise SystemExit("Check the local Git reference and required objects.") from None
    except OSError as error:
        raise SystemExit(f"Cannot verify source archive. {error}") from None
