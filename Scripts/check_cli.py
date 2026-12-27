"""Exercise the compiled oneclick filter with synthetic files, stdin and closed pipes."""
from pathlib import Path
import base64
import hashlib
import json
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
    return run.stdout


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

        # A descriptor may start well inside a larger file. Count only unread
        # bytes and preserve the short tail exactly, including its leading BOM.
        offset = limit + 2
        tail = "\ufeff草稿\x00e\u0301".encode()
        source.seek(offset)
        source.write(tail)
        source.seek(offset)
        check(binary, ["clean-spacing"], source, expected=tail)
        if source.tell() != offset + len(tail):
            raise SystemExit("Unexpected offset after a short read")
        source.write(b"\xff")
        source.seek(offset)
        check(binary, ["--check", "clean-spacing"], source, code=65, message=b"UTF-8")


def check_nonblocking_input(binary):
    # Wait across a producer pause without changing flags on the shared pipe.
    tea = "🍵".encode()
    for args, prefix, suffix, expected in (
        (["clean-spacing"], b"private  sample", b" end", b"private sample end"),
        (["unique-lines"], tea[:-1], tea[-1:], tea),
        (["review", "--keep-flagged"], b"", b'["Send at 15:00.","Share at 16:00."]', b"Share at 15:00."),
        (["clean-spacing"], b"", b"", b""),
    ):
        reader, writer = os.pipe()
        with os.fdopen(reader, "rb", 0) as source, os.fdopen(writer, "wb", 0) as upstream:
            os.set_blocking(reader, False)
            upstream.write(prefix)
            with subprocess.Popen(
                [binary, *args], stdin=source, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            ) as run:
                try:
                    run.communicate(timeout=0.15)
                    raise SystemExit("Exited before the nonblocking producer closed stdin")
                except subprocess.TimeoutExpired:
                    upstream.write(suffix)
                    upstream.close()
                    try:
                        output, error = run.communicate(timeout=15)
                    except subprocess.TimeoutExpired:
                        run.kill()
                        raise
            if os.get_blocking(reader):
                raise SystemExit("Changed shared stdin flags")
            if run.returncode or output != expected or error:
                raise SystemExit(f"Unexpected result from a nonblocking pipe for {args}")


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


def output_examples():
    for tool in ("clean-spacing", "--help", "--version"):
        yield [tool], b"private sample"
    for options in (["review"], ["review", "--keep-flagged"]):
        yield options, b'["private sample 9 AM","private sample 9 PM"]'


def check_unreadable_files(binary):
    # TemporaryFile may grant read access even with "wb". Open the file directly.
    with tempfile.TemporaryDirectory() as folder:
        with (Path(folder) / "stream").open("wb", buffering=0) as sink:
            for chunk in (b"", b"private sample"):
                sink.write(chunk)  # Remain at EOF for both the empty and nonempty file.
                for args in (["--check", "clean-spacing"], ["review"]):
                    check(binary, args, sink, code=74, message=b"text stream")


def check_pipe_errors(binary):
    # The write end is unreadable and has no downstream reader.
    reader, writer = os.pipe()
    os.close(reader)
    with os.fdopen(writer, "wb") as pipe:
        check(binary, ["clean-spacing"], pipe, code=74, message=b"text stream")
        for args, data in output_examples():
            run = subprocess.run(
                [binary, *args], input=data, stdout=pipe,
                stderr=subprocess.PIPE, timeout=15, check=False,
            )
            if run.returncode != 74 or b"private sample" in run.stderr:
                raise SystemExit(f"Unexpected closed pipe behavior for {args} ({run.returncode})")


def check_output_limits(binary):
    # Simulate a file-size limit in the child only. A short write may leave a
    # prefix in the file, but the caller must still receive the I/O exit code.
    def cap_files():
        resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
        resource.setrlimit(resource.RLIMIT_FSIZE, (8, 8))

    for args, data in output_examples():
        with tempfile.TemporaryFile() as output:
            run = subprocess.run(
                [binary, *args], input=data, stdout=output,
                stderr=subprocess.PIPE, timeout=15, check=False, preexec_fn=cap_files,
            )
            if run.returncode != 74 or b"text stream" not in run.stderr or b"private sample" in run.stderr:
                raise SystemExit(f"Unexpected capped output behavior for {args} ({run.returncode})")

    # Truncating a diagnostic must not replace the original error status.
    with tempfile.TemporaryFile() as diagnostic:
        run = subprocess.run(
            [binary, "format-json"], input=b"private sample", stderr=diagnostic,
            stdout=subprocess.PIPE, timeout=15, check=False, preexec_fn=cap_files,
        )
        if run.returncode != 65 or run.stdout:
            raise SystemExit(f"Unexpected capped diagnostic status ({run.returncode})")


def check_reviews(binary):
    """Reconstruct draft pairs from the report without asking for text excerpts."""
    report = ["review"]
    keep = ["review", "--keep-flagged"]
    verify = ["--check", "review"]
    flagged = [*verify, "--flagged"]

    def pair(a, b, escape=False):
        return json.dumps([a, b], ensure_ascii=escape, separators=(",", ":")).encode()

    def inspect(a, b, expected, flags=None, lines=None, grouped=False):
        data = pair(a, b)
        result = check(binary, report, data, expected=None)
        if not result.endswith(b"\n") or result.count(b"\n") != 1 or b"private sample" in result:
            raise SystemExit("Expected one report without draft text")
        obj = json.loads(result)
        if set(obj) != {"edits", "flagged", "grouped", "unit"} or obj["unit"] != "utf16":
            raise SystemExit("Unexpected review schema")
        edits = obj["edits"]
        if len(edits) > 256 or obj["grouped"] is not grouped or bool(edits) != (a != b):
            raise SystemExit("Unexpected edit count or grouping")
        if obj["flagged"] != sum(bool(edit["flags"]) for edit in edits):
            raise SystemExit("Unexpected number of flagged edits")
        if flags is not None and [edit["flags"] for edit in edits] != flags:
            raise SystemExit("Unexpected review flags")
        if lines is not None and [edit["line"] for edit in edits] != lines:
            raise SystemExit("Unexpected original line numbers")
        drafts = [value.encode("utf-16-le") for value in (a, b)]
        cursor, text = [0, 0], bytearray()
        for edit in edits:
            if set(edit) != {"line", "flags", "original", "revision"} or edit["line"] < 1:
                raise SystemExit("Unexpected edit keys")
            if edit["flags"] not in ([], ["number"], ["link"], ["number", "link"]):
                raise SystemExit("Unexpected flag order")
            shared, parts = [], []
            for i, key in enumerate(("original", "revision")):
                span = edit[key]
                if set(span) != {"offset", "length"}:
                    raise SystemExit("Unexpected range keys")
                start = 2 * span["offset"]
                end = start + 2 * span["length"]
                if not cursor[i] <= start <= end <= len(drafts[i]):
                    raise SystemExit("Range outside draft")
                shared.append(drafts[i][cursor[i]:start])
                parts.append(drafts[i][start:end])
                cursor[i] = end
            if shared[0] != shared[1] or parts[0] == parts[1]:
                raise SystemExit("Incorrect changed spans")
            text += shared[0] + (parts[0] if edit["flags"] else parts[1])
        if drafts[0][cursor[0]:] != drafts[1][cursor[1]:]:
            raise SystemExit("Mismatch after last edit")
        text += drafts[0][cursor[0]:]
        if text.decode("utf-16-le") != expected:
            raise SystemExit("Mixed preview disagrees with the reported ranges")
        check(binary, keep, data, expected=expected.encode())
        check(binary, verify, data, code=int(a != b))
        check(binary, flagged, data, code=int(obj["flagged"] > 0))

    inspect("Send the draft at 15:00.", "Share the draft at 15:00.",
            "Share the draft at 15:00.", [[]])
    inspect("Send the draft at 15:00.", "Share the draft at 16:00.",
            "Share the draft at 15:00.", [[], ["number"]], [1, 1])
    inspect("private sample 🍵\r\n20°C", "private sample 🍵\r\n20°F",
            "private sample 🍵\r\n20°C", [["number"]], [2])
    inspect("See https://a.example.invalid/v2", "See https://b.example.invalid/v3",
            "See https://a.example.invalid/v2", [["number", "link"]])
    inspect("https://a.example.invalid", "https://b.example.invalid",
            "https://a.example.invalid", [["link"]])
    inspect("Send the draft at 15:00.\r\n明天 15:00 发稿。", "Share the draft at 16:00.\r\n明天 16:00 交稿。",
            "Share the draft at 15:00.\r\n明天 15:00 交稿。", [[], ["number"], ["number"], []], [1, 1, 2, 2])
    inspect("明天 9:00 发送时间。", "明天 10:00 提交时间。", "明天 9:00 发送时间。", [["number"]])
    inspect("上午八点二十分", "下午两点五十分", "上午八点二十分", [["number"]])
    inspect("Store at 20°C.", "Keep at 20 °F.", "Keep at 20°C.", [[], ["number"]])
    inspect("目标均速16 km/h", "建议速度5 m/s", "建议速度16 km/h", [[], ["number"]])
    inspect("建议速度5 m/s", "目标均速16 km/h", "目标均速5 m/s", [[], ["number"]])
    inspect("Store at 20°C.", "Keep at 20 °C.", "Keep at 20 °C.", [[], []])
    inspect("Original weight is 12 kg.", "Listed weight is 12.", "Listed weight is 12 kg.", [[], ["number"]])
    inspect("Listed weight is 12.", "Original weight is 12 kg.", "Original weight is 12.", [[], ["number"]])
    inspect("前件净重 2 kg。", "新件净重 2。", "新件净重 2 kg。", [[], ["number"]])
    inspect("Tag 145ft.", "Tag 145.", "Tag 145.", [[]])
    inspect("Pack\r\n12 kg\r\n19", "Send\r\n12\r\n19 公升",
            "Send\r\n12 kg\r\n19", [[], ["number"], ["number"]], [1, 2, 3])
    inspect("价格为２５．５元/公斤，自提。", "价格为４０．７元/斤，送货。",
            "价格为２５．５元/公斤，送货。", [["number"], []])
    inspect("café", "cafe\u0301", "cafe\u0301", [[]])
    inspect("", "", "", [])
    inspect("draft", "", "")
    inspect("", "👩🏽‍💻\x00\n", "👩🏽‍💻\x00\n")
    inspect("Tea\n" * 1000, "Juice\n" * 1000, "Juice\n" * 1000, grouped=True)
    inspect("20°C\n" * 1000, "68°F\n" * 1000, "20°C\n" * 1000, grouped=True)
    # Each input fits exactly. Combining longer edits can exceed the input limit.
    prefix = "z" * (128 * 1024 - 7)
    original = prefix + "\n10\nred"
    mixed = prefix + "\n10\nblue"
    inspect(original, prefix + "\n9\nblue", mixed, [["number"], []], [2, 3])
    check(binary, verify, pair(original, mixed), code=65, message=b"128 KiB")
    maximum = "\x00" * (128 * 1024)
    check(binary, keep, pair(maximum, maximum, True), expected=maximum.encode())
    exact = "\ufeff新稿🍵\x00e\u0301\r\n"
    check(binary, keep, b"\xef\xbb\xbf" + pair(exact, exact, True), expected=exact.encode())
    check(binary, verify, b'["\\u0061", "a"]')
    for tools in (report, keep, verify, flagged):
        for invalid in (b"", b"null", b"{}", b"[]", b'["private sample"]', b'["","",0]',
                        b'["private sample", false]', b'["", "",]', b'["",""][]',
                        br'["\ud800",""]', b'["\x00",""]', b"\xff", '["",""]'.encode("utf-16-le")):
            check(binary, tools, invalid, code=65)
        for a, b, role in (("x", maximum + "x", "revision"), (maximum + "x", "x", "original")):
            check(binary, tools, pair(a, b), code=65, message=f"{role} draft exceeds 128 KiB".encode())
    for bad in (["review", "join-lines"], ["--keep-flagged"], ["--check", *keep],
                ["review", "private sample"], ["format-json", "review"]):
        check(binary, bad, b"private sample", code=64, message=b"Usage")
    document = pair("Draft", "Draft")
    size = 2 * 1024 * 1024
    check(binary, verify, document.ljust(size))
    with tempfile.TemporaryFile() as source:
        source.truncate(size + 2)
        source.seek(0)
        check(binary, verify, source, code=65, message=b"2 MiB. Use --files ORIGINAL REVISION")
        if source.tell() != size + 1:
            raise SystemExit("Read past the review envelope limit")


def check_review_files(binary):
    """Compare the explicit read-only file mode with the original JSON pipe."""
    report = ["review"]
    keep = ["review", "--keep-flagged"]
    verify = ["--check", "review"]
    flagged = [*verify, "--flagged"]
    with tempfile.TemporaryDirectory() as folder, tempfile.TemporaryFile() as unused:
        path = Path(folder) / "private sample"
        path.mkdir()
        left, right = path / "原稿 1.txt", path / "-draft 2.txt"
        names = ["--files", left, right]
        unused.write(b"private sample")
        unused.seek(0)

        def snapshot():
            return [(p.read_bytes(), p.stat().st_mtime_ns) for p in (left, right)]

        maximum = b"\0" * (128 * 1024)
        for a, b in [
            (b"Send at 15:00.\r\n", b"Share at 16:00.\r\n"),
            ("\ufeff草稿 e\u0301 🪴\x00\r\n".encode(), "\ufeff草稿 é 🪴\x00\n".encode()),
            (b"", b""), (b"", b"draft"), (b"draft", b""),
            (maximum, maximum),
        ]:
            left.write_bytes(a)
            right.write_bytes(b)
            before = snapshot()
            data = json.dumps([a.decode(), b.decode()]).encode()
            for mode in (report, keep, verify):
                status = int(mode == verify and a != b)
                expected = check(binary, mode, data, code=status, expected=None)
                check(binary, mode + names, unused, code=status, expected=expected)
                if mode == report:
                    check(binary, flagged + names, unused, code=int(json.loads(expected)["flagged"] > 0))
            if snapshot() != before or unused.tell():
                raise SystemExit("Modified a source draft or consumed stdin in --files mode")

        # A FIFO with no writer must fail immediately. Paths and excerpts stay private.
        fifo = path / "fifo"
        os.mkfifo(fifo)
        for mode in (report, keep, verify, flagged):
            for bad in (path, fifo, path / "missing"):
                check(binary, mode + ["--files", bad, right], unused, code=74, message=b"original")
                check(binary, mode + ["--files", left, bad], unused, code=74, message=b"revision")
            for bad, message in [(maximum + b"x", b"128 KiB"), (b"private sample\xff", b"UTF-8")]:
                invalid = path / "invalid"
                invalid.write_bytes(bad)
                check(binary, mode + ["--files", invalid, right], unused, code=65, message=message)
                check(binary, mode + ["--files", left, invalid], unused, code=65, message=message)
        for args in (names, report + [left, right], report + names[:-1], report + names + [right],
                     ["--check", *keep, *names], ["review", "--files", "--check", right],
                     flagged + names[:-1], flagged + ["--flagged"], flagged + ["--keep-flagged"],
                     flagged + ["--html", path / "new.html"], flagged + ["--output", path / "new.txt"]):
            check(binary, args, unused, code=64, message=b"Usage")
        # A combining mark can join the first dash into one grapheme.
        # Prefix every such path with ./ to distinguish it from an option.
        for name in ("-name", "-\u0301name"):
            (path / name).write_bytes(b"same")
            for value, code in [(name, 64), ("./" + name, 0)]:
                run = subprocess.run([binary, *verify, "--files", value, value],
                                     cwd=path, stdin=unused, capture_output=True, timeout=5)
                if run.returncode != code or run.stdout or (b"Usage" in run.stderr) != bool(code):
                    raise SystemExit("Unexpected handling of a dash-prefixed path")
        if unused.tell():
            raise SystemExit("An invalid file request consumed stdin")


def check_review_pages(binary, sample_files):
    """The portable view is explicit. Neither drafts nor file paths belong in diagnostics."""
    start, end = b'<template id="drafts">', b'</template>'
    shell = None

    def inspect(path, pair, moves):
        nonlocal shell
        if path.stat().st_mode & 0o077:
            raise SystemExit("Review page is readable by other users")
        page = path.read_bytes()
        before, data = page.split(start)
        payload, after = data.split(end)
        if shell is not None and shell != before + after:
            raise SystemExit("Draft content outside the review data")
        shell = before + after
        if any(marker in shell for marker in (b"private sample", b"innerHTML", b"<script src=", b"unsafe-inline")):
            raise SystemExit("Unexpected text or markup in review")
        digests = []
        for tag in ("style", "script"):
            content = shell.split(f"<{tag}>".encode())[1].split(f"</{tag}>".encode())[0]
            digest = base64.b64encode(hashlib.sha256(content).digest()).decode()
            digests.append(f"{tag}-src 'sha256-{digest}'")
        policy = "default-src 'none'; img-src data:; " + "; ".join(digests) + "; base-uri 'none'; form-action 'none'"
        if f'http-equiv="Content-Security-Policy" content="{policy}"'.encode() not in before:
            raise SystemExit(f"Check the review page policy in ReviewPage.swift. Expected {policy}")
        data = json.loads(base64.b64decode(payload, validate=True))
        report = check(binary, ["review"], json.dumps(pair).encode(), expected=None)
        expected = dict(original=pair[0], revision=pair[1], report=json.loads(report), moves=moves)
        if data != expected:
            raise SystemExit("Review page differs from the two inputs or the text-free report")

    with tempfile.TemporaryDirectory() as folder, tempfile.TemporaryFile() as unused:
        directory = Path(folder) / "private sample"
        directory.mkdir()
        left, right = directory / "原稿.html", directory / "修订.txt"
        files = ["--files", left, right]
        page = ["review", "--html"]
        sample_page = directory / "review.html"
        check(binary, [*page, sample_page, "--files", *sample_files], b"")
        inspect(sample_page, [path.read_bytes().decode("utf-8") for path in sample_files], [])
        maximum = "\x00" * (128 * 1024)
        examples = [
            (["", ""], []),
            (["\ufeff旧稿 e\u0301 🪴\x00\r\n", "\ufeff新稿 é 🪴\x00\n"], []),
            (["private sample </script></template>", "<b>Send at 3:30 PM</b>\u2028"], []),
            (["09:00 Paint\n10:00 Meet", "09:00 Meet\n10:00 Paint"], [[0, 1], [1, 0]]),
            (["会前\n１）灯光\n２）座位", "会前\n１）座位\n２）灯光"], [[0, 1], [1, 0]]),
            (["１）三脚架\n２）灯光", "１）灯光\n２）三脚架"], [[0, 1], [1, 0]]),
            ([maximum, maximum], []),
        ]
        unused.write(b"private sample")
        unused.seek(0)
        for i, (pair, moves) in enumerate(examples):
            data = json.dumps(pair).encode()
            left.write_bytes(pair[0].encode())
            right.write_bytes(pair[1].encode())
            a, b = directory / f"审阅 {i}.html", directory / f"{i}.HTML"
            check(binary, [*page, a], data)
            check(binary, [*page, b, *files], unused)
            inspect(a, pair, moves)
            if a.read_bytes() != b.read_bytes() or b.stat().st_mode & 0o077:
                raise SystemExit("Different review pages for stdin and files")
            check(binary, [*page, left, *files], unused, code=74, message=b"new .html")
            if unused.tell() or [p.read_bytes().decode() for p in (left, right)] != pair:
                raise SystemExit("File-based review changed an input or consumed stdin")

        output = directory / "new.html"
        for args in (page, ["--html", output], [*page, ""], [*page, "-\u0301data.html"],
                     [*page, directory / "review.txt"], ["--check", *page, output],
                     [*page, output, "--keep-flagged"], ["review", "--keep-flagged", "--html", output],
                     [*page, output, *files[:-1]]):
            check(binary, args, unused, code=64, message=b"Usage")
        check(binary, [*page, output], b'["private sample",]', code=65)
        check(binary, [*page, output], json.dumps(["", maximum + "a"]).encode(), code=65)
        check(binary, [*page, output, "--files", left, output], unused, code=74)
        if output.exists() or unused.tell():
            raise SystemExit("Invalid request wrote a file or consumed unexpected input")
        fifo, link, dangling = [directory / f"{name}.html" for name in ("pipe", "link", "dangling")]
        os.mkfifo(fifo)
        link.symlink_to(a)
        dangling.symlink_to(output)
        before = a.read_bytes()
        for existing in (a, fifo, link, dangling, directory / "absent" / "file.html"):
            check(binary, [*page, existing], b'["private sample","x"]', code=74, message=b"new .html")
        if a.read_bytes() != before or not link.is_symlink() or output.exists():
            raise SystemExit("Existing review or symbolic link was modified")

        # Fail partway through the page. No complete review should survive.
        result = subprocess.run(
            [binary, *page, output], input=b'["private sample","x"]', capture_output=True, timeout=15,
            preexec_fn=lambda: resource.setrlimit(resource.RLIMIT_FSIZE, (512, 512)),
        )
        if result.returncode != 74 or result.stdout or b"private sample" in result.stderr or output.stat().st_size:
            raise SystemExit("Unexpected behavior on short review write")


def check_review_output(binary):
    """Save exactly the kept bytes, only after both drafts pass validation."""
    keep = ["review", "--keep-flagged"]
    save = [*keep, "--output"]
    with tempfile.TemporaryDirectory() as folder, tempfile.TemporaryFile() as unused:
        directory = Path(folder) / "private sample"
        directory.mkdir()
        left, right = directory / "原稿 1.txt", directory / "修订稿 2.txt"
        files = ["--files", left, right]
        unused.write(b"private sample")
        unused.seek(0)
        exact = "\ufeff草稿 🍵\x00e\u0301\r\n"
        maximum = "\0" * (128 * 1024)
        for i, pair in enumerate([
            ["", ""], ["Old", ""], ["", "New"], [exact, exact], [maximum, maximum],
            ["Send at 15:00.\r\n", "Share at 16:00.\r\n"],
            ["x\n" + "1" * 90_000, "Y" * 90_000 + "\n2"],
        ]):
            data = json.dumps(pair).encode()
            left.write_bytes(pair[0].encode())
            right.write_bytes(pair[1].encode())
            final = check(binary, keep, data, expected=None)
            a, b = directory / f"定稿 {i}.txt", directory / f"final {i}.TXT"
            check(binary, [*save, a], data)
            check(binary, [*save, b, *files], unused)
            if any(path.read_bytes() != final or path.stat().st_mode & 0o077 for path in (a, b)):
                raise SystemExit("Check saved text bytes and permissions")
            for source in (left, right):
                check(binary, [*save, source, *files], unused, code=74, message=b"new .txt")
            if unused.tell() or [path.read_bytes().decode() for path in (left, right)] != pair:
                raise SystemExit("Saving the kept draft changed an input or consumed stdin")

        # A restrictive caller umask must not hide an overly permissive creation mode.
        mode_test = directory / "permissions.txt"
        result = subprocess.run(
            [binary, *save, mode_test], input=b'["","abc"]', capture_output=True, timeout=15,
            preexec_fn=lambda: os.umask(0),
        )
        if (result.returncode or result.stdout or result.stderr or mode_test.read_bytes() != b"abc" or
                mode_test.stat().st_mode & 0o777 != 0o600):
            raise SystemExit("Expected a private final text file even with umask 000")

        output = directory / "new.txt"
        page = directory / "new.html"
        for args in (save, [*save, ""], [*save, "-\u0301name.txt"], [*save, page], [*save, output, *files[:-1]],
                     [*save, output, "--output", output], ["review", "--output", output],
                     ["--check", *save, output], [*save, output, "--html", page],
                     ["review", "--html", page, "--output", output], [*keep, *files, "--output", output]):
            check(binary, args, unused, code=64, message=b"Usage")
        check(binary, [*save, output], b'["private sample",]', code=65)
        check(binary, [*save, output], b" " * (2 * 1024 * 1024 + 1), code=65, message=b"2 MiB")
        check(binary, [*save, output], json.dumps(["", maximum + "x"]).encode(), code=65, message=b"revision")
        check(binary, [*save, output, "--files", left, output], unused, code=74, message=b"revision")
        invalid = directory / "invalid.txt"
        invalid.write_bytes(b"private sample\xff")
        check(binary, [*save, output, "--files", invalid, right], unused, code=65, message=b"original")
        invalid.write_bytes(maximum.encode() + b"x")
        check(binary, [*save, output, "--files", left, invalid], unused, code=65, message=b"revision draft exceeds")
        if output.exists() or page.exists() or unused.tell():
            raise SystemExit("Invalid save created a file or consumed unexpected input")

        fifo, link, dangling, alias = [directory / f"{name}.txt" for name in ("pipe", "link", "dangling", "alias")]
        os.mkfifo(fifo)
        link.symlink_to(a)
        dangling.symlink_to(output)
        os.link(a, alias)
        before = a.read_bytes()
        # Validation comes before checking whether a destination exists.
        check(binary, [*save, a], b'["private sample",]', code=65)
        for existing in (a, fifo, link, dangling, alias, directory / "absent" / "file.txt"):
            check(binary, [*save, existing], b'["private sample","x"]', code=74, message=b"new .txt")
        if a.read_bytes() != before or not link.is_symlink() or output.exists():
            raise SystemExit("Existing final text or symbolic link was modified")

        # The child alone gets the file size limit. A failed write leaves no partial draft.
        result = subprocess.run(
            [binary, *save, output], input=b'["private sample","private sample"]', capture_output=True,
            timeout=15, preexec_fn=lambda: resource.setrlimit(resource.RLIMIT_FSIZE, (8, 8)),
        )
        if result.returncode != 74 or result.stdout or b"private sample" in result.stderr or output.stat().st_size:
            raise SystemExit("Unexpected behavior on short final text write")


def check_review_guidance(binary):
    """Common option mistakes and an interactive stdin need short, actionable diagnostics."""
    with tempfile.TemporaryDirectory() as folder:
        target = Path(folder) / "private sample.txt"
        reader, terminal = os.openpty()
        try:
            for args in (["review"], ["--check", "review"], ["--check", "review", "--flagged"],
                         ["review", "--keep-flagged", "--output", target],
                         ["review", "--html", target.with_suffix(".html")]):
                check(binary, args, terminal, code=64, message=b"JSON or use --files ORIGINAL REVISION")
        finally:
            os.close(terminal)
            os.close(reader)
        if target.exists() or target.with_suffix(".html").exists():
            raise SystemExit("An interactive review created an output file")
        for args, hint in [
            (["review", "--check"], b"--check review"),
            (["review", "--flagged"], b"--check review --flagged"),
            (["--check", "--flagged", "review"], b"--check review --flagged"),
            (["--check", "review", "--files", target, target, "--flagged"], b"--check review --flagged"),
            (["review", "--html", target], b"--html NEW.html"),
            (["review", "--output", target], b"--keep-flagged --output NEW.txt"),
            (["review", "--files", target, target, "--keep-flagged"], b"review --keep-flagged"),
        ]:
            result = subprocess.run([binary, *args], input=b"private sample", capture_output=True, timeout=15)
            if (result.returncode != 64 or result.stdout or hint not in result.stderr or
                    b"private sample" in result.stderr or len(result.stderr.splitlines()) > 3):
                raise SystemExit("Check the short review usage hints")


def check_documented_examples(binary, root):
    # Derive the copyable example without executing commands from Markdown.
    draft = '["Send the draft at 15:00.","Share the draft at 16:00."]'
    sample = f"printf '%s' '{draft}' | Build/bin/oneclick review --keep-flagged"
    guides = {name: (root / name).read_text(encoding="utf-8")
              for name in ("README.md", "README_ZH.md", "docs/CLI.md")}
    for guide, body in guides.items():
        if sample not in body.splitlines():
            raise SystemExit(f"Check the draft example in {guide}")
    blocks = guides["docs/CLI.md"].split("```json\n")[1:]
    reports = [part.split("\n```", 1)[0] for part in blocks
               if part.startswith('{\n  "edits":')]
    raw = check(binary, ["review"], draft.encode(), expected=None)
    if len(reports) != 1 or json.loads(reports[0]) != json.loads(raw):
        raise SystemExit("Update the sample draft report in docs/CLI.md")
    check(binary, ["review", "--keep-flagged"], draft.encode(), expected=b"Share the draft at 15:00.")

    for name, pair, result in [
        ("rate", '["价格为２５．５元/公斤，自提。","价格为４０．７元/斤，送货。"]', "价格为２５．５元/公斤，送货。"),
        ("unit", r'["Pack ice\n12 kg\n","Bring ice\n12\n"]', "Bring ice\n12 kg\n"),
        ("weight", '["前件净重 2 kg。","新件净重 2。"]', "新件净重 2 kg。"),
        ("time", '["At 9:00 send the draft.","At 10:00 share the draft."]', "At 9:00 share the draft."),
        ("action", '["明天 15:00 发稿。","明天 16:00 交稿。"]', "明天 15:00 交稿。"),
        ("percentage", '["Save 10 % today","Earn 10 ‰ tomorrow"]', "Earn 10 % tomorrow"),
        ("order", '["Ship PO-123-A today","Send SO-123-B tomorrow"]', "Send PO-123-A tomorrow"),
    ]:
        command = f"printf '%s' '{pair}' | Build/bin/oneclick review --keep-flagged"
        output = f"```text\n{result}```" if "\n" in result else f"`{result}`"
        if command not in guides["docs/CLI.md"].splitlines() or output not in guides["docs/CLI.md"]:
            raise SystemExit(f"Check the {name} example in docs/CLI.md")
        check(binary, ["review", "--keep-flagged"], pair.encode(), expected=result.encode())

    # The bilingual example is also safe to open in the Mac comparison window.
    paths = ["Demo/original.txt", "Demo/revision.txt"]
    files = "--files " + " ".join(paths)
    for guide, body in guides.items():
        if f"Build/bin/oneclick review --keep-flagged --output Build/final.txt {files}" not in body.splitlines():
            raise SystemExit(f"Check the two-file text export in {guide}")
        # An old page can still exist when compilation or export fails.
        # Only report success after both steps and name the actual output.
        created = "已创建" if guide == "README_ZH.md" else "Created"
        html = "\n".join([
            "```sh", "make cli &&", "review_page='Build/review.html' &&",
            f'Build/bin/oneclick review --html "$review_page" {files} &&',
            f"printf '{created} %s\\n' \"$review_page\"", "```",
        ])
        if body.count(html) != 1:
            raise SystemExit(f"Check the HTML export and success message in {guide}")
    source = (root / paths[0]).read_bytes().decode("utf-8")
    expected = source.replace("send", "share").replace("发送", "分享")
    if expected.count("15:00") != 2 or expected.count("20°C") != 2:
        raise SystemExit("Check the original invitation")
    wording = '["Send the draft at 15:00.","Share the draft at 15:00."]'
    # Both silent status codes must be visible when pasting the block in a
    # shell with errexit. Check the capture, order and output as one example.
    flags = "\n".join([
        "```sh", "make cli && (", "  meeting=0",
        f"  Build/bin/oneclick --check review --flagged {files} || meeting=$?",
        "  wording=0", f"  printf '%s' '{wording}' |",
        "    Build/bin/oneclick --check review --flagged || wording=$?",
        "  printf 'meeting %s\\nwording %s\\n' \"$meeting\" \"$wording\"", ")", "```",
    ])
    if guides["docs/CLI.md"].count(flags) != 1:
        raise SystemExit("Check both exit codes in the flag example in docs/CLI.md")
    examples = ("Build/bin/oneclick review --keep-flagged --files " + " ".join(paths),
                "Build/bin/oneclick --check clean-spacing < Demo/original.txt",
                """printf '%s' '{"n":1}' | Build/bin/oneclick --check format-json""")
    if not all(command in guides["docs/CLI.md"].splitlines() for command in examples):
        raise SystemExit("Check the non-writing examples in docs/CLI.md")
    with (root / paths[0]).open("rb") as notice:
        check(binary, ["--check", "clean-spacing"], notice, code=int("\r" in source))
    check(binary, ["--check", "format-json"], b'{"n":1}', code=1)
    sample_files = [root / p for p in paths]
    files = ["--files", *sample_files]
    report = json.loads(check(binary, ["review", *files], b"", expected=None))
    if len(report["edits"]) != 6 or report["flagged"] != 4 or report["grouped"]:
        raise SystemExit("Check the flagged times and units in the sample files")
    check(binary, ["review", "--keep-flagged", *files], b"", expected=expected.encode())
    check(binary, ["--check", "review", *files], b"", code=1)
    check(binary, ["--check", "review", "--flagged", *files], b"", code=1)
    check(binary, ["--check", "review", "--flagged"], wording.encode())
    check(binary, ["--check", "review", "--flagged"], b'["Do not send.","Do send."]')
    with tempfile.TemporaryDirectory() as folder:
        target = Path(folder) / "final.txt"
        args = ["review", "--keep-flagged", "--output", target, *files]
        check(binary, args, b"")
        check(binary, args, b"", code=74, message=b"exists")
        if target.read_bytes() != expected.encode():
            raise SystemExit("Check the saved example in both languages")
    check_review_pages(binary, sample_files)

    examples = [
        (" green   tea\ngreen tea\n茶\n", ["clean-spacing", "unique-lines"], "green tea\n茶\n"),
        ("green tea\n", ["--check", "clean-spacing"], ""),
    ]
    for text, tools, expected in examples:
        quoted = text.replace("\n", r"\n")
        command = f"printf '{quoted}' | Build/bin/oneclick {' '.join(tools)}"
        for guide, body in guides.items():
            line = command + " &&" if guide == "docs/CLI.md" else command
            if line not in body.splitlines():
                raise SystemExit(f"Check the cleanup example and newline escapes in {guide}")
        check(binary, tools, text.encode(), expected=expected.encode())


def main():
    binary = str(Path(sys.argv[1]).resolve(strict=True))
    root = Path(__file__).resolve().parents[1]
    version = (root / "VERSION").read_text().strip()
    check(binary, ["--version"], b"", expected=f"oneclick {version}\n".encode())
    check_documented_examples(binary, root)
    check_reviews(binary)
    check_review_files(binary)
    check_review_output(binary)
    check_review_guidance(binary)
    check(binary, [], b"", code=64, message=b"Usage")
    check(binary, ["--check"], b"private sample", code=64, message=b"Usage")
    check(binary, ["--check", "--check", "clean-spacing"], b"private sample", code=64, message=b"Usage")
    usage = check(binary, ["--help"], b"", expected=None)
    if b"--check review --flagged" not in usage:
        raise SystemExit("Check the flagged review example in --help")
    if b"./-review.html" not in usage or b"--keep-flagged --output" not in usage or b"> formatted.json" in usage:
        raise SystemExit("Check the output examples in --help")
    check(binary, ["unknown"], b"private sample", code=64, message=b"Usage")
    boundary = b"x" * (64 * 1_024 - 1)
    valid = boundary + "🍵\x00e\u0301\ufffd".encode()
    check(binary, ["clean-spacing"], valid, expected=valid)
    check(binary, ["--check", "clean-spacing"], valid)
    check(binary, ["--check", "clean-spacing"], boundary + b"\tX", code=1)
    # A UTF-8 scalar can straddle a pipe block. Preserve embedded BOM, NUL,
    # real replacement characters and the original spelling of combining marks.
    for split in (1, 2, 3, 4):
        prefix = b"\xef\xbb\xbf".ljust(64 * 1_024 - split, b"x")
        text = prefix + "🛶\ufeff\x00e\u0301\ufffd".encode() + boundary
        check(binary, ["unique-lines"], text, expected=text)
    # Drain malformed input until EOF or the first excess byte. A size error
    # has priority even when the malformed sequence was in an earlier block.
    check(binary, ["--check", "review"], b"\xff" + b"z" * (2 * 1_024 * 1_024),
          code=65, message=b"Input exceeds 2 MiB")
    check(binary, ["unique-lines"], b"\x80" * (2 * 64 * 1_024), code=65, message=b"Expected UTF-8")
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
    check(binary, ["--check", "join-lines"], "１）三脚架\n２）灯光".encode())
    for mark in ("．", "）"):
        old = ["１" + mark + "灯光", "２" + mark + "座位"]
        new = ["１" + mark + "座位", "２" + mark + "灯光"]
        cleaned = []
        for items in (old, new):
            raw = "\r\n".join(["  会前 "] + items + items).encode()
            expected = "\n".join(["会前"] + items).encode()
            text = check(binary, ["clean-spacing", "unique-lines", "join-lines"], raw, expected=expected)
            cleaned.append(text.decode())
        report = json.loads(check(binary, ["review"], json.dumps(cleaned).encode(), expected=None))
        if [edit["line"] for edit in report["edits"]] != [2, 3]:
            raise SystemExit("Check the full-width task rows after cleanup")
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
    check_unreadable_files(binary)
    check_pipe_errors(binary)
    check_delayed_reader(binary)
    check_nonblocking_input(binary)
    check_output_limits(binary)
    print("Verified CLI version, UTF-8, size limits, pipelines, review reports, saved text and private HTML, "
          "--check, diagnostics, pipes and exit statuses.")


if __name__ == "__main__":
    main()
