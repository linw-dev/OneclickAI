"""Exercise the compiled oneclick filter with synthetic stdin and closed pipes."""
from pathlib import Path
import os
import resource
import subprocess
import sys
import tempfile


def check(binary, tools, data, code=0, expected=b"", message=b""):
    stream = {"input": data} if isinstance(data, bytes) else {"stdin": data}
    run = subprocess.run(
        [binary, *tools], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        timeout=15, check=False, **stream,
    )
    if run.returncode != code:
        raise SystemExit(f"{tools} returned {run.returncode}, expected {code}")
    if expected is not None and run.stdout != expected:
        raise SystemExit(f"Unexpected stdout for {tools}")
    if message not in run.stderr or (code in (0, 1) and run.stderr):
        raise SystemExit(f"Unexpected diagnostic for {tools}")
    if code and b"private sample" in run.stderr:
        raise SystemExit("Diagnostic echoed private input")


def check_stream_limits(binary):
    # Generate a sparse NUL stream without holding 64 MiB in the test runner.
    limit = 64 * 1_024 * 1_024
    with tempfile.TemporaryFile() as source:
        source.truncate(limit)
        source.seek(0)
        check(binary, ["--check", "unique-lines"], source)
        # Leave a sentinel after the first excess byte. On a live pipe the
        # producer might not send another byte until it sees the rejection.
        source.truncate(limit + 2)
        source.seek(0)
        check(binary, ["--check", "unique-lines"], source, code=65, message=b"64 MiB")
        if source.tell() != limit + 1:
            raise SystemExit("Read past the first excess byte")


def check_nonblocking_input(binary):
    # EAGAIN may be reported as an I/O error or the read may wait. It must
    # never be treated as EOF while the producer still has a suffix to send.
    reader, writer = os.pipe()
    with os.fdopen(reader, "rb", 0) as source, os.fdopen(writer, "wb", 0) as upstream:
        os.set_blocking(reader, False)
        upstream.write(b"private sample")
        with subprocess.Popen(
            [binary, "clean-spacing"], stdin=source, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        ) as run:
            try:
                output, error = run.communicate(timeout=0.25)
            except subprocess.TimeoutExpired:
                upstream.write(b" end")
                upstream.close()
                try:
                    output, error = run.communicate(timeout=15)
                except subprocess.TimeoutExpired:
                    run.kill()
                    raise
        if os.get_blocking(reader):
            raise SystemExit("Changed shared stdin flags")
        if run.returncode == 74 and not output and b"text stream" in error and b"private sample" not in error:
            return
        if run.returncode != 0 or output != b"private sample end" or error:
            raise SystemExit("Unexpected result from a nonblocking input pipe")


def check_delayed_reader(binary):
    # Fill a nonblocking pipe before collecting output. The filter must deliver
    # the entire result across short writes once the consumer resumes.
    data = b"x" * (512 * 1_024 - 1) + "🍵".encode()
    with tempfile.TemporaryFile() as source:
        source.write(data)
        source.seek(0)
        with subprocess.Popen(
            [binary, "clean-spacing"], stdin=source, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, preexec_fn=lambda: os.set_blocking(1, False),
        ) as run:
            try:
                run.wait(timeout=0.05)
            except subprocess.TimeoutExpired:
                pass
            try:
                output, diagnostic = run.communicate(timeout=15)
            except subprocess.TimeoutExpired:
                run.kill()
                raise
            if run.returncode != 0 or output != data or diagnostic:
                raise SystemExit("Unexpected output after a delayed pipe read")


def check_pipe_errors(binary):
    # The write end is unreadable and has no downstream reader.
    reader, writer = os.pipe()
    os.close(reader)
    with os.fdopen(writer, "wb") as pipe:
        check(binary, ["clean-spacing"], pipe, code=74, message=b"text stream")
        for tool in ("clean-spacing", "--help", "--version"):
            run = subprocess.run(
                [binary, tool], input=b"private sample", stdout=pipe,
                stderr=subprocess.PIPE, timeout=15, check=False,
            )
            if run.returncode != 74 or b"private sample" in run.stderr:
                raise SystemExit(f"Unexpected closed pipe behavior for {tool} ({run.returncode})")


def check_output_limits(binary):
    # Simulate a file-size limit in the child only. A short write may leave a
    # prefix in the file, but the caller must still receive the I/O exit code.
    def cap_files():
        resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
        resource.setrlimit(resource.RLIMIT_FSIZE, (8, 8))

    for tool in ("clean-spacing", "--help", "--version"):
        with tempfile.TemporaryFile() as output:
            run = subprocess.run(
                [binary, tool], input=b"private sample", stdout=output,
                stderr=subprocess.PIPE, timeout=15, check=False, preexec_fn=cap_files,
            )
            if run.returncode != 74 or b"text stream" not in run.stderr or b"private sample" in run.stderr:
                raise SystemExit(f"Unexpected capped output behavior for {tool} ({run.returncode})")

    # Truncating a diagnostic must not replace the original error status.
    with tempfile.TemporaryFile() as diagnostic:
        run = subprocess.run(
            [binary, "format-json"], input=b"private sample", stderr=diagnostic,
            stdout=subprocess.PIPE, timeout=15, check=False, preexec_fn=cap_files,
        )
        if run.returncode != 65 or run.stdout:
            raise SystemExit(f"Unexpected capped diagnostic status ({run.returncode})")


def check_documented_pipe(binary, root):
    # Derive the copyable example without executing commands from Markdown.
    examples = [
        (" green   tea\ngreen tea\n茶\n", ["clean-spacing", "unique-lines"], "green tea\n茶\n"),
        ("green tea\n", ["--check", "clean-spacing"], ""),
    ]
    for text, tools, expected in examples:
        quoted = text.replace("\n", r"\n")
        command = f"printf '{quoted}' | Build/bin/oneclick {' '.join(tools)}"
        for guide in ("README.md", "README_ZH.md", "docs/CLI.md"):
            if command not in (root / guide).read_text(encoding="utf-8").splitlines():
                raise SystemExit(f"Check the cleanup example and newline escapes in {guide}")
        check(binary, tools, text.encode(), expected=expected.encode())


def main():
    binary = str(Path(sys.argv[1]).resolve(strict=True))
    root = Path(__file__).resolve().parents[1]
    version = (root / "VERSION").read_text().strip()
    check(binary, ["--version"], b"", expected=f"oneclick {version}\n".encode())
    check_documented_pipe(binary, root)
    check(binary, [], b"", code=64, message=b"Usage")
    check(binary, ["--check"], b"private sample", code=64, message=b"Usage")
    check(binary, ["--check", "--check", "clean-spacing"], b"private sample", code=64, message=b"Usage")
    check(binary, ["--help"], b"", expected=None)
    check(binary, ["unknown"], b"private sample", code=64, message=b"Usage")
    boundary = b"x" * (64 * 1_024 - 1)
    valid = boundary + "🍵\x00e\u0301\ufffd".encode()
    check(binary, ["clean-spacing"], valid, expected=valid)
    check(binary, ["--check", "clean-spacing"], valid)
    check(binary, ["--check", "clean-spacing"], boundary + b"\tX", code=1)
    marker = b"private sample\x00"
    truncated = boundary[len(marker):] + b"\xf0\x90"
    for invalid in (b"\xff", b"\xc0\xaf", b"\xed\xa0\x80", b"\xf4\x90\x80\x80", truncated):
        check(binary, ["clean-spacing"], marker + invalid, code=65, message=b"UTF-8")
    check(binary, ["clean-spacing"], b"\xef\xbb\xbfabc", expected=b"\xef\xbb\xbfabc")
    check(binary, ["--check", "clean-spacing"], b"\xef\xbb\xbfabc")
    check(binary, ["format-json"], b"\xef\xbb\xbfnull", expected=b"null")
    check(binary, ["--check", "format-json"], b"\xef\xbb\xbf\xef\xbb\xbfnull", code=65, message=b"Invalid JSON")
    check(binary, ["clean-spacing", "unique-lines"], b"red    tea\r\nred tea\r\n", expected=b"red tea\n")
    check(binary, ["join-lines"], "甲\n乙\n\nNext\nline".encode(), expected="甲乙\n\nNext line".encode())
    check(binary, ["format-json"], b'{"a":1e9000,"a":-0}', expected=b'{\n  "a": 1e9000,\n  "a": -0\n}')
    check(binary, ["format-json"], b"", code=65, message=b"Invalid JSON")
    late_error = b'["private sample",' + b"0," * 65_536 + b"]"
    check(binary, ["format-json"], late_error, code=65, message=b"Invalid JSON")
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
    check_stream_limits(binary)
    check_pipe_errors(binary)
    check_delayed_reader(binary)
    check_nonblocking_input(binary)
    check_output_limits(binary)
    print("Verified CLI version, UTF-8, size limits, pipelines, --check, diagnostics, pipes and exit statuses.")


if __name__ == "__main__":
    main()
