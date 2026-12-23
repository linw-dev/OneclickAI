"""Exercise the compiled oneclick filter with synthetic stdin and closed pipes."""
from pathlib import Path
import os
import subprocess
import sys


def check(binary, tools, data, code=0, expected=b"", message=b""):
    run = subprocess.run(
        [binary, *tools], input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        timeout=15, check=False,
    )
    if run.returncode != code:
        raise SystemExit(f"{tools} returned {run.returncode}, expected {code}")
    if expected is not None and run.stdout != expected:
        raise SystemExit(f"Unexpected stdout for {tools}")
    if message not in run.stderr or (code in (0, 1) and run.stderr):
        raise SystemExit(f"Unexpected diagnostic for {tools}")
    if code and b"private sample" in run.stderr:
        raise SystemExit("Diagnostic echoed private input")


def main():
    binary = str(Path(sys.argv[1]).resolve(strict=True))
    version = (Path(__file__).resolve().parents[1] / "VERSION").read_text().strip()
    check(binary, ["--version"], b"", expected=f"oneclick {version}\n".encode())
    check(binary, [], b"", code=64, message=b"Usage")
    check(binary, ["--check"], b"private sample", code=64, message=b"Usage")
    check(binary, ["--check", "--check", "clean-spacing"], b"private sample", code=64, message=b"Usage")
    check(binary, ["--help"], b"", expected=None)
    check(binary, ["unknown"], b"private sample", code=64, message=b"Usage")
    check(binary, ["clean-spacing"], b"\xff", code=65, message=b"UTF-8")
    check(binary, ["clean-spacing"], b"\xef\xbb\xbfabc", expected=b"\xef\xbb\xbfabc")
    check(binary, ["--check", "format-json"], b"\xef\xbb\xbf\xef\xbb\xbfnull", code=65, message=b"Invalid JSON")
    check(binary, ["clean-spacing", "unique-lines"], b"red    tea\r\nred tea\r\n", expected=b"red tea\n")
    check(binary, ["join-lines"], "甲\n乙\n\nNext\nline".encode(), expected="甲乙\n\nNext line".encode())
    check(binary, ["format-json"], b'{"a":1e9000,"a":-0}', expected=b'{\n  "a": 1e9000,\n  "a": -0\n}')
    check(binary, ["format-json"], b"", code=65, message=b"Invalid JSON")
    for tools in (["clean-spacing", "format-json"], ["format-json", "unique-lines"]):
        check(binary, tools, b'["private    sample"]', code=64, message=b"on its own")
    check(binary, ["--check", "format-json"], b'["private sample",]', code=65, message=b"line 1")
    check(binary, ["--check", "format-json"], b'["private sample"]', code=1)
    check(binary, ["--check", "format-json"], b'[\n  "private sample"\n]')
    check(binary, ["--check", "format-json"], b"\xef\xbb\xbfnull", code=1)
    check(binary, ["--check", "clean-spacing"], b"private sample\r\n", code=1)
    check(binary, ["--check", "clean-spacing", "unique-lines"], b"a    b\na b", code=1)
    check(binary, ["--check", "clean-spacing", "unique-lines"], b"a b\n")
    check(binary, ["--check", "clean-spacing"], b"")
    long_value = ("提案  🌍  demo\n" * 5_000).encode()
    check(binary, ["clean-spacing"], long_value, expected=("提案 🌍 demo\n" * 5_000).encode())
    # Close the read end before starting the child to avoid a timing race.
    reader, writer = os.pipe()
    os.close(reader)
    with os.fdopen(writer, "wb") as closed_pipe:
        run = subprocess.run(
            [binary, "clean-spacing"], input=b"private sample", stdout=closed_pipe,
            stderr=subprocess.PIPE, timeout=15, check=False,
        )
        if run.returncode != 74 or b"private sample" in run.stderr:
            raise SystemExit(f"Unexpected closed pipe behavior ({run.returncode})")
    print("Verified CLI version, UTF-8, pipelines, --check, diagnostics, closed pipes and exit statuses.")


if __name__ == "__main__":
    main()
