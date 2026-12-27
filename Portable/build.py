"""Build the optional offline HTML with a matching local Swift WebAssembly SDK."""
import argparse
import base64
import gzip
import hashlib
import html
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zlib


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
OUT = ROOT / "Build/Portable"
TARGET = "wasm32-unknown-wasip1"
WASM_HEADER = bytes.fromhex("0061736d01000000")
ENGINE_PIN = HERE / "engine.sha256"


def read(path):
    return path.read_text(encoding="utf-8")


def encode(payload):
    return base64.b64encode(payload).decode("ascii")


def digest(text):
    return encode(hashlib.sha256(text.encode("utf-8")).digest())


def compiler(name):
    tool = shutil.which(os.environ.get(name, "swiftc"))
    if not tool:
        raise SystemExit(f"Set {name} to a working swiftc. See Portable/README.md.")
    return os.path.abspath(tool)  # Preserve the swiftc symlink name.


def export_review(temp):
    # Only the native tool needs Foundation. Use the same CLI controls, styles
    # and currency identifiers as the native review on this build machine.
    cli = ROOT / "Sources/OneclickCLI"
    shared = [cli / f"Review{part}.swift" for part in ("Page", "Script", "Style")]
    options = ["-swift-version", "6", "-parse-as-library"]
    export = temp / "export"
    subprocess.run([compiler("SWIFTC"), *options, *shared, HERE / "Export.swift", "-o", export], check=True)
    subprocess.run([export, temp], check=True)


def compile_engine(temp):
    if not os.environ.get("WASM_SDK"):
        raise SystemExit(f"Set WASM_SDK to the SDK's {TARGET} directory. See Portable/README.md.")
    sdk = Path(os.environ["WASM_SDK"]).resolve()
    libs = sdk / "swift.xctoolchain/usr/lib"
    if not all(folder.is_dir() for folder in (sdk / "WASI.sdk", libs / "swift_static", libs / "clang")):
        raise SystemExit(f"Missing WASI.sdk or runtime files. Check WASM_SDK in Portable/README.md.")

    export_review(temp)
    options = ["-swift-version", "6", "-parse-as-library"]
    swiftc = compiler("WASM_SWIFTC")
    env = os.environ.copy()
    env.pop("SDKROOT", None)
    env["PATH"] = os.path.dirname(swiftc) + os.pathsep + env.get("PATH", "")
    sources = [ROOT / name for name in read(ROOT / "Scripts/source-files.txt").splitlines()
               if name.startswith("Sources/OneclickReview/") and name.endswith(".swift")]
    if sorted((ROOT / "Sources/OneclickReview").glob("*.swift")) != sources:
        raise SystemExit("Check the review sources against Scripts/source-files.txt.")
    # The compiler records input names in the module hash. Avoid baking a
    # different temporary directory into otherwise identical releases.
    inputs = sources + [HERE / "Engine.swift"]
    for source in inputs:
        shutil.copyfile(source, temp / source.name)
    flags = ["--export=drafts", "--export=compare", "--strip-all", "--max-memory=134217728",
             "-z", "stack-size=1048576", "--compress-relocations"]
    wasm = temp / "engine.wasm"
    target = [
        swiftc, "-target", TARGET, "-sdk", sdk / "WASI.sdk", "-resource-dir", libs / "swift_static",
        "-static-stdlib", *options, "-Osize", "-whole-module-optimization",
    ]
    # A single compile-and-link command gives the object a random path in
    # .swift_modhash. Keep both the input and output names stable instead.
    obj = "OneclickReview.o"
    subprocess.run([
        *target, "-module-name", "OneclickReview", "-D", "ONECLICK_PORTABLE",
        *(source.name for source in inputs), "Currencies.swift", "-c", "-o", obj,
    ], check=True, cwd=temp, env=env)
    subprocess.run([
        *target, "-Xclang-linker", f"-resource-dir={libs / 'clang'}",
        "-Xclang-linker", "-mexec-model=reactor", obj,
        *(part for flag in flags for part in ("-Xlinker", flag)), "-o", wasm.name,
    ], check=True, cwd=temp, env=env)
    data = wasm.read_bytes()
    if not data.startswith(WASM_HEADER) or len(data) > 8 * 1024 * 1024:
        raise SystemExit("Unexpected WebAssembly format or size.")
    if any(os.fsencode(folder) in data for folder in (ROOT, temp, sdk)):
        raise SystemExit("Check the WebAssembly module for local paths.")
    return data


def page(temp, data, version):
    stream = io.BytesIO()
    with gzip.GzipFile(filename="", fileobj=stream, mode="wb", compresslevel=9, mtime=0) as output:
        output.write(data)
    packed = stream.getvalue()
    print(f"Swift engine  {len(data):,} bytes ({len(packed):,} gzip)  {hashlib.sha256(data).hexdigest()}")
    return render(temp, packed, len(data), version)


def render(temp, packed, length, version):
    if len(encode(packed)) >= 6 * 1024 * 1024:
        raise SystemExit("Compressed module exceeds the worker limit.")
    css = "\n".join(read(path) for path in [temp / "review.css", HERE / "compare.css", HERE / "edit.css"])
    js = "\n".join(read(path) for path in [
        temp / "review.js", HERE / "engine.js", HERE / "edit.js", HERE / "compare.js",
    ])
    if "</script" in js.lower() or "</style" in css.lower():
        raise SystemExit("Check the bundled script or stylesheet for closing tags.")
    examples = [read(ROOT / "Demo" / f"{key}.txt") for key in ("original", "revision")]
    values = {
        "VERSION": version,
        "LICENSES": html.escape(read(ROOT / "LICENSE") + "\n" + read(HERE / "NOTICE.txt"), quote=False),
        "ICON": encode((ROOT / "docs/images/app-icon.png").read_bytes()),
        "INTERFACE": read(temp / "review.html"),
        "EXAMPLES": html.escape(json.dumps(examples, ensure_ascii=False), quote=False),
        "ENGINE": encode(packed), "LENGTH": str(length),
        "STYLE": css, "STYLE_HASH": digest(css), "SCRIPT": js, "SCRIPT_HASH": digest(js),
    }
    template = read(HERE / "index.html.in")
    pattern = r"@@([A-Z_]+)@@"
    if set(re.findall(pattern, template)) != set(values):
        raise SystemExit("Check placeholder names in index.html.in.")
    return re.sub(pattern, lambda match: values[match[1]], template).encode("utf-8")


def verify(artifact, version, name):
    """Match the interface and pinned engine to trusted sources without running the download."""
    def require(ok, why):
        if not ok:
            raise SystemExit(why)

    sidecar = artifact.with_name(artifact.name + ".sha256")
    require(artifact.name == name, f"Expected {name} for these sources.")
    require(artifact.is_file() and not artifact.is_symlink()
            and 0 < artifact.stat().st_size <= 16 * 1024 * 1024, "Invalid HTML file or size.")
    payload = artifact.read_bytes()
    checksum = f"{hashlib.sha256(payload).hexdigest()}  {name}\n".encode("ascii")
    require(sidecar.is_file() and not sidecar.is_symlink() and sidecar.stat().st_size == len(checksum)
            and sidecar.read_bytes() == checksum, "Check the HTML checksum file.")
    header = rb'<template id="engine" data-size="([1-9][0-9]{0,6})">'
    starts = list(re.finditer(header, payload))
    require(len(starts) == 1, "Expected one embedded module.")
    length = int(starts[0][1])
    start = starts[0].end()
    end = payload.find(b"</template>", start)
    require(0 < end - start < 6 * 1024 * 1024 and length <= 8 * 1024 * 1024, "Check the module size.")
    packed = base64.b64decode(payload[start:end], validate=True)
    stream = zlib.decompressobj(wbits=31)
    module = stream.decompress(packed, length + 1)
    require(len(module) == length and stream.eof and not stream.unused_data
            and module.startswith(WASM_HEADER), "Check the gzip stream and module header.")

    # Recomputing the neighboring checksum cannot authorize a different
    # engine. The digest covers the actual Wasm, independent of zlib version.
    sha = hashlib.sha256(module).hexdigest()
    require(ENGINE_PIN.read_bytes() == f"{sha}  engine.wasm\n".encode("ascii"),
            "The embedded WebAssembly module does not match Portable/engine.sha256.")

    # Re-render the local interface using only the inert compressed payload.
    # This also checks the icon, licenses, CSP, version and fictional examples.
    with tempfile.TemporaryDirectory(prefix="oneclick-verify-") as work:
        temp = Path(work)
        export_review(temp)
        require(render(temp, packed, length, version) == payload,
                "The HTML interface does not match this checkout.")
    print(f"Verified the checksum, HTML interface and pinned module. Module SHA-256  {sha}", flush=True)
    return payload


def screenshots(payload):
    """Use an isolated copy of exactly the bytes checked by verify()."""
    if sys.platform != "darwin":
        raise SystemExit("The optional WebKit screenshots require macOS.")
    with tempfile.TemporaryDirectory(prefix="oneclick-screen-") as work:
        trusted = Path(work) / "example.html"
        trusted.write_bytes(payload)
        subprocess.run(["swift", "-swift-version", "6", ROOT / "Scripts/check_browser.swift", "portable", trusted],
                       check=True, cwd=ROOT, timeout=180)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--verify", type=Path, metavar="HTML",
                        help="check the checksum, HTML and pinned module without running the download")
    action.add_argument("--screenshots", type=Path, metavar="HTML",
                        help="verify first, then run the sample in offscreen WebKit on macOS")
    args = parser.parse_args()
    version = read(ROOT / "VERSION").strip()
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Invalid VERSION.")
    name = f"OneclickAI-{version}-offline.html"
    if args.verify is not None:
        verify(args.verify, version, name)
        return
    if args.screenshots is not None:
        screenshots(verify(args.screenshots, version, name))
        return
    outputs = (OUT / name, OUT / (name + ".sha256"))
    if OUT.resolve() != OUT or any(path.is_symlink() or (path.exists() and not path.is_file()) for path in outputs):
        raise SystemExit("Check the Build/Portable output path.")
    with tempfile.TemporaryDirectory(prefix="oneclick-portable-") as work:
        temp = Path(work)
        payload = page(temp, compile_engine(temp), version)

    checksum = f"{hashlib.sha256(payload).hexdigest()}  {name}\n"
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as folder:
        for destination, content in zip(outputs, (payload, checksum.encode("ascii"))):
            staged = Path(folder) / destination.name
            staged.write_bytes(content)
            staged.replace(destination)
    print(f"Local HTML    {len(payload):,} bytes\n{checksum}", end="")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, zlib.error, subprocess.SubprocessError) as error:
        raise SystemExit(f"Portable review failed. {error}") from None
