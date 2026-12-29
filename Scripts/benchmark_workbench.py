"""Compare libraries or the stream decoder with local Git objects, or run two local CLI builds."""
import argparse
from contextlib import nullcontext
import csv
import hashlib
import json
import os
from pathlib import Path
import random
import re
import shutil
from statistics import median
import subprocess
import sys
import tempfile
from time import perf_counter_ns

ROOT = Path(__file__).resolve().parents[1]
DEFAULT = "v1.2.0"
HEADER = "round,version,fixture,input_bytes,samples,p50_ns,p95_ns,edits,peak_KiB"
LEGACY = "Sources/OneclickAI/Service/Workflow/LocalTextAction.swift"
WORKBENCH = "Sources/OneclickAI/View/Workbench"
SELECTION = f"{WORKBENCH}/JSONSelection.swift"
SOURCES_12 = {
    "Sources/OneclickCore/JSONFormatter.swift": "e16b59b569bc4cb3a91137a2fa11c117969ce547b55889dcba30e0eab577d0f7",
    "Sources/OneclickCore/TextLines.swift": "e774c04bfd491e6424ed3dcd3b285113b3d2a2a2c9a729827a7e1c33b133f1a2",
    "Sources/OneclickCore/TextTool.swift": "f493091040ad03b51597fe8a5b46e1af4722f8513975f3e515de3219a758bfe5",
    LEGACY: "88f0e78c9efb51608d60091397bb6b1941eadb24495a25bb78be4a3710c8f008",
    f"{WORKBENCH}/DraftReview.swift": "cea596073f3eab4b02bafba4d466dd73fd60bfd0d3a6150759816250987e4fb9",
}
SOURCES_13 = {
    "Sources/OneclickCore/JSONFormatter.swift": "db5bb8ee5537b8c22c64cb1be1406a04e852e554059f74c597cbe6f2b036dc24",
    "Sources/OneclickCore/TextLines.swift": "a4354bf33c7bc2e1ae6e230a525b8729f82162afa53fa60576bfa63967add0a4",
    "Sources/OneclickCore/TextTool.swift": "0c740447935d8fdfd9962c4dffe97664cc8370fdac12436432a244d2e2ff330f",
    "Sources/OneclickReview/DraftReview.swift": "1bf27515e67c9204f82236acf849c3a526216be63237b8a875541f3c3cedb640",
    "Sources/OneclickReview/ReviewDetails.swift": "403700e5ea7bc0840577d4ddfcd43343483817707ec436b94548994a18b8ed12",
    "Sources/OneclickReview/ReviewRegion.swift": "8f1a0d08e28afc4cd5cec0a5c1edd9a4b6eddfe85d8295a5d68c2ea589656862",
    SELECTION: "d669cc8e5f6c479ca6a6c6045f6058fc51c665eb552a0ec85cb8670488dd87f3",
}
SOURCES_131 = {
    "Sources/OneclickCore/JSONFormatter.swift": "db5bb8ee5537b8c22c64cb1be1406a04e852e554059f74c597cbe6f2b036dc24",
    "Sources/OneclickCore/TextLines.swift": "cb5573ebaf2564bcd48f6165d4d8ea422e014a077727b0626457ab15e1292b3a",
    "Sources/OneclickCore/TextTool.swift": "0c740447935d8fdfd9962c4dffe97664cc8370fdac12436432a244d2e2ff330f",
    "Sources/OneclickReview/DraftReview.swift": "327b7983e2c5988b537b0fc7172e5a02522c1a26398eb697b46fcc1a4d8dea4d",
    "Sources/OneclickReview/ReviewBindings.swift": "aae59cba7c6c085c21ed16516780ba82c8de2bead02f0c4b9df8e78fcb176a35",
    "Sources/OneclickReview/ReviewDetails.swift": "44f4aedb8082f4b4670595f39a2ac56feff38935194b6d0a7304c5862cbb5ca9",
    "Sources/OneclickReview/ReviewFields.swift": "c62a4e484fd9a804563e9ca0d2feb27ef4de0c9d8921c877e7b633949a2eff49",
    "Sources/OneclickReview/ReviewModifiers.swift": "35984e67bd8d6bd7a10eebb7f14c78b7bbde9a93a48db78bc242cf59d93aaf53",
    "Sources/OneclickReview/ReviewRegion.swift": "bfaad0e1813913a598ec48f0c970f1fe8b38e63236afa4491940653dff2e9b45",
    "Sources/OneclickReview/ReviewRows.swift": "7f09fbe7495db73c256c6b37ff7f6e8cb905cd9f52cc80027bb7c4af1a33f985",
    "Sources/OneclickReview/ReviewValues.swift": "8884bff754d090399b323319899da0dfd5f522411932676516a25b75d7269793",
    "Sources/OneclickReview/ReviewWrittenClock.swift": "b5a830cf646871c92dd9ae9ce5720c88bc91d673c804a37a86cf157be062a55a",
    SELECTION: "d669cc8e5f6c479ca6a6c6045f6058fc51c665eb552a0ec85cb8670488dd87f3",
}
SOURCES_14 = {
    **SOURCES_131,
    "Sources/OneclickReview/DraftReview.swift": "3d8c3701c3c234f721662bd7d03bf941841888253ee1b579bbff83bed8d55d55",
    "Sources/OneclickReview/ReviewBindings.swift": "fc5962defe7c3a3d7417e4598779c28878e3b925cd45ec3f292205c9fa848453",
    "Sources/OneclickReview/ReviewFields.swift": "f96e64ebcacae788c8ad54e35ec1aa0c8eb06da8a8146a9907078de9da4cd7c2",
    "Sources/OneclickReview/ReviewModifiers.swift": "9410a9491552fe936f81b85237d3c94c48956bc09f9c71f8b9c5823d1033a0af",
    "Sources/OneclickReview/ReviewRows.swift": "3751ae1834f0791e82789d373238a1e6f88ceeff9afd905759e64ff1be98dbfb",
    "Sources/OneclickReview/ReviewValues.swift": "647e585559c1e708c1381bab9dc6ed3ea8a12f99789491c0cf98354c5d0ad5ec",
    "Sources/OneclickAI/View/Workbench/JSONSelection.swift": "0e820c94d26b00b291d0aa3a501a2607a5dbccc9584c5e52d13e369d011bc140",
}
SOURCES_15 = {
    **SOURCES_14,
    "Sources/OneclickCore/JSONFormatter.swift": "152badc45fc507b559b19c3cf3ae15f36342f10a9838b082f05775555295e6c5",
    "Sources/OneclickCore/TextLines.swift": "31ee91b934efbc3f95a9d49f8f035e887293a2af88b999e71a106a8505c2711f",
    "Sources/OneclickReview/DraftReview.swift": "05c880d30557e47ee0592a58768a9e64b80c16e62f97218ffaec4722ae295961",
    "Sources/OneclickReview/ReviewFields.swift": "940218f41e0eee488f08b5aa7c799ee5dc16bf9a8e190c05ec7a59a851e76e71",
    "Sources/OneclickReview/ReviewModifiers.swift": "38f272abb58a7e59a08ef19868f9bd9090d7718b99c9b584c5eb8b6e56936733",
    "Sources/OneclickReview/ReviewRegion.swift": "449a92a596942776edd6367299efb3c3d30c89e39c4cdaddc82adfc4a46dc535",
    "Sources/OneclickReview/ReviewRows.swift": "961a10c78d21845d6496ae3a506c6d5c5bdc655195a40be81c9f1ccd4c37442b",
}
SOURCES_16 = {
    **SOURCES_15,
    "Sources/OneclickCore/JSONFormatter.swift": "08f9b407f6da51b647cddef17a936e014a961460e6cf0861f70d4ad1759c3152",
    "Sources/OneclickCore/TextLines.swift": "73fb5909b943934588fb9e905ccdbc004a9de27627b6c65f8c4eb27bd9e6aed8",
    "Sources/OneclickReview/DraftReview.swift": "eddfb6b9cd05e2c07870cde85a9148a77d42d7e4826b5371b2fe51a8f6f35cd7",
    "Sources/OneclickReview/ReviewBindings.swift": "1afdf6c4c314793a332d7259442076a9c4623ccab7a532a72114914b36a1c020",
    "Sources/OneclickReview/ReviewDetails.swift": "a8c480bccb8d5b5e483de8bcdfdc82bb1f7ce0d81c187e3a2dc0088c0c34670b",
    "Sources/OneclickReview/ReviewFields.swift": "7b8c1fee19bcc3fd185a138f56baa16f8cbcf54da9ca68971b2558e8cc221c37",
    "Sources/OneclickReview/ReviewModifiers.swift": "d8e1e2daff9baf771a8e613986805c66800a4d1a97d5f37e907c9f03977c5395",
    "Sources/OneclickReview/ReviewRegion.swift": "85f8a083c6d12f6662d6e20e6dcdbd052ecd8177a6dcebfc4fe9099132642c1d",
    "Sources/OneclickReview/ReviewRows.swift": "c6c7fc1f98bdaa82dd492e35546088d8ca0eb33de2c2ee8bde16ed26116e97eb",
    "Sources/OneclickReview/ReviewValues.swift": "60848c3723f4af2a6e8f8d12e70e9e8383314353889f17cf0903acf6d0e9d452",
    "Sources/OneclickReview/ReviewWrittenClock.swift": "db8fbb4ee823f3ecc7c14363e7a7b254d049b4c35aae236a027e53fb5cd3d278",
}
STREAM_14 = {
    "Sources/OneclickAI/Service/AI/CompletionStream.swift": "f1e76ab6139631c20d9014fcfbbd51e93c1814153fb381f6c4204dbecfa0fbd6",
    "Sources/OneclickAI/Service/AI/StructuredPreview.swift": "6ee0eec818c60d82f4e66734a732f0ae14a9c3d34d7a7ceb6ac48beccef8140e",
}
STREAM_15 = {
    "Sources/OneclickAI/Service/AI/CompletionStream.swift": "3ff376ac8f6c8962749131678c2d48f2b883d8ab6953616854d42afc17bc601c",
    "Sources/OneclickAI/Service/AI/StructuredPreview.swift": "2d0b1818c735162fd96c9d9148c770ed46ae9724db23cabb3c4590cfd25483ed",
}
STREAM_16 = {
    "Sources/OneclickAI/Service/AI/CompletionStream.swift": "95c3df8dc0c79f545ea4feb0eb31bd95eb5f4db4fd82eaef2d542e1af1325de8",
    "Sources/OneclickAI/Service/AI/StructuredPreview.swift": "d602adc8ff6844a27186981947c202a5f8e304f38dfc9ce31bf82792d4a30b14",
}
STREAM_BASELINES = {"v1.4.0": STREAM_14, "v1.5.0": STREAM_15, "v1.6.0": STREAM_16}
BASELINES = {
    "v1.2.0": ("020e02555bf82844eb2ab2e84cf58f5b43796b0c", SOURCES_12),
    "v1.3.0": ("df6ebe516b6ea51e0d45f6fe62714ac5940be677", SOURCES_13),
    "v1.3.1": ("bb1af36742e40e1503c99f00751b6c7d117e2881", SOURCES_131),
    "v1.4.0": ("7253cd02f57fd3748dff475aa71ce2b8f2d22b3d", SOURCES_14),
    "v1.5.0": ("5839e6214f97e5cb113988daa4187e50039bfd89", SOURCES_15),
    "v1.6.0": ("ab761083a76cd6869edbc8c3d98796331892f069", SOURCES_16),
}


def baseline(folder, label, stream=False):
    if not (ROOT / ".git").exists() or not shutil.which("git"):
        return None
    commit, sources = BASELINES[label]
    if stream:
        sources = STREAM_BASELINES[label]
    # Also deny transports on older Git versions without GIT_NO_LAZY_FETCH.
    env = dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")
    files = []
    for name, expected in sources.items():
        blob = subprocess.run(["git", "--no-replace-objects", "cat-file", "blob", f"{commit}:{name}"],
                              cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        if blob.returncode:
            return None  # A shallow or partial checkout may lack individual objects.
        data = blob.stdout
        if hashlib.sha256(data).hexdigest() != expected:
            raise SystemExit(f"Unexpected baseline source for {name}")
        if name == LEGACY:
            # Extract the exact selection method, excluding localized app UI.
            start = data.index(b"extension JSONIssue {")
            end = data.index(b"    var userMessage:", start)
            data = b"import Foundation\n" + data[start:end] + b"}\n"
        elif name == SELECTION:
            data = data.replace(b"import OneclickCore\n", b"")
        target = folder / Path(name).name
        target.write_bytes(data)
        files.append(target)
    return files


def current():
    return [*sorted((ROOT / "Sources/OneclickCore").glob("*.swift")),
            *sorted((ROOT / "Sources/OneclickReview").glob("*.swift"))]


def paragraph_cases(include_editor):
    if include_editor:
        # The library already times these exact inputs in the editor suite.
        for name, source, joined, count in (
            ("join_cjk", "今天交付\n设计文稿。", "今天交付设计文稿。", 50_000),
            ("join_mixed", "Please send\nthe draft.\n今天交付\n设计文稿。",
             "Please send the draft.今天交付设计文稿。", 40_000),
        ):
            yield name, "join-lines", (source + "\n\n") * count, "\n\n".join([joined] * count)

    # Use different paragraphs, indentation and all eight line separators as a control.
    subjects = ("春季展览", "楼下会议室", "三脚架", "北侧仓库", "舞台灯光")
    instructions = ("核对编号。", "安排座位。", "移至北侧入口。")
    breaks = ("\n", "\r\n", "\r", "\v", "\f", "\x85", "\u2028", "\u2029")
    raw, expected = [], []
    for i in range(12_000):
        gap = breaks[i % len(breaks)]
        heading = f"{subjects[i % len(subjects)]}第{i + 1}组，"
        action = instructions[i % len(instructions)]
        raw.append("\u3000" + heading + gap + "\t" + action + gap * 2)
        expected.append(heading + action)
    yield "join_varied_zh", "join-lines", "".join(raw), "\n\n".join(expected)


def review_cases(label):
    """Use the same pair and keep-flagged answer for the CLI and library."""
    if label not in ("v1.5.0", "v1.6.0"):
        return
    # False scheme starts and non-ASCII runs near either end exercise
    # different scanning paths. Only the escaped control includes digits.
    # All drafts stay within the 128 KiB limit.
    path = "hthx-" * 24_000
    root = "HTTPS://files.invalid/"
    for name, url in (
        ("short", root + "guide/"),
        ("long", root + path),
        ("long_mixed", root + path + "讲义/"),
        ("unicode_host", "https://数据.invalid/" + "view/plans/" * 3),
        ("unicode_start", root + "讲义/" + path),
        ("escaped", root + "abc%20" * 20_000),
    ):
        yield ("review_link_" + name, "Read " + url + "draft today", "Open " + url + "final tomorrow",
               "Open " + url + "draft tomorrow")

    # Keep both changed values and accept both words. The older release
    # can group the price and the field after it into a single decision.
    for name, old, new in (("order", "US$10 PO-123-A", "CA$20 SO-456-B"),
                           ("percent", "$10 5%", "$20 6 %")):
        yield ("review_price_" + name, "Draft\r\n" + old + "\r\nnow", "Final\r\n" + new + "\r\nlater",
               "Final\r\n" + old + "\r\nlater")


def filter_cases(controls=False, label=None):
    """Match the library and CLI inputs. Construct the answers independently of both tools."""
    rows = [f"{i}\n" for i in range(1_000_000, 1_001_000)]
    batch = "".join(rows)
    if controls:
        # The library already measures these in fresh processes for the peak RSS column.
        distinct = "".join(f"{i}\n" for i in range(1_000_000, 1_500_000))
        yield "unique_500k", "unique-lines", distinct, distinct
        yield "unique_repeated_500k", "unique-lines", batch * 500, batch
    blocks = [batch]
    rng = random.Random(20261226)
    for _ in range(499):
        rng.shuffle(rows)
        blocks.append("".join(rows))
    yield "unique_shuffled_500k", "unique-lines", "".join(blocks), batch

    # A repeated heading does not imply the long row after it is a duplicate.
    for width in (128, 2048, 65536):
        count = 4_000_000 // (width + 13)
        common = "x" * width
        values = [f"{common}{i}\n" for i in range(1_000_000, 1_000_000 + count)]
        yield (f"unique_prefix_{width}", "unique-lines", "".join("Seed\n" + row for row in values),
               "Seed\n" + "".join(values))

    mixed = "提交 PDF 文稿 3 份，周五 14:00 前完成。\n" * 40_000
    yield "clean_mixed_ready", "clean-spacing", mixed, mixed
    wide = "\u3000" * 3
    yield "clean_wide", "clean-spacing", f"{wide}更新{wide}计划{wide}\n" * 40_000, "更新 计划\n" * 40_000
    yield "clean_paste", "clean-spacing", "\t  Draft  8   提案   🚀   \r\n" * 40_000, "Draft 8 提案 🚀\n" * 40_000
    yield "clean_short", "clean-spacing", "  Draft   8 / 上海   \n", "Draft 8 / 上海\n"

    if label in ("v1.5.0", "v1.6.0"):
        yield from paragraph_cases(include_editor=controls)
    numbered = [f"{i}. Design review" for i in range(1, 40_001)]
    yield ("join_numbered", "join-lines", "".join(f" {s}\r\n notes\n" for s in numbered),
           "\n".join(s + " notes" for s in numbered))
    for name, block in (("join_chinese_list", "1、需求\n24、设计\n123、编写样例\n1234、收尾\n"),
                        ("join_mixed_digits", "1２. first\n2三、draft\n3️⃣) next\n")):
        source = block * 15_000
        yield name, "join-lines", source, source[:-1]

    # Keep a small request, dense numbers and escapes as controls for the
    # two long strings. The same field appears before and after formatting.
    short = '{"city":"上海","items":[4,4],"ok":true}'
    pretty = '{\n  "city": "上海",\n  "items": [\n    4,\n    4\n  ],\n  "ok": true\n}'
    yield "json_object_short", "format-json", short, pretty
    numbers = "4,13,0.55,120.30e+6," * 32_768 + "0"
    yield "json_numbers", "format-json", "[" + numbers + "]", "[\n  " + numbers.replace(",", ",\n  ") + "\n]"
    for name, text in (("escaped", r'line\nkey\t\"hr\"\\/' * 60_000),
                       ("long_ascii", "Plan for Friday " * 131_072),
                       ("long_mixed", "工作台 👩🏽‍💻 Cafe\u0301 " * 65_536)):
        quoted = '"' + text + '"'
        yield "json_" + name, "format-json", quoted, quoted
    text = "物料表 👩🏼‍💼 着手准备。 " * 49_152
    field = '{\n  "message": "' + text + '"\n}'
    yield "json_field", "format-json", '{"message":"' + text + '"}', field
    yield "json_field_ready", "format-json", field, field
    keys = r'"raw":"\t\uD83D\uDE80","fee":1e9000,' * 4_096 + '"v":true'
    yield "json_duplicate_keys", "format-json", "{" + keys + "}", (
        "{\n  " + keys.replace(":", ": ").replace(",", ",\n  ") + "\n}"
    )


def cli_cases(label, regular_file):
    """Yield arguments, stdin, expected stdout and the independent --check status."""
    for name, tool, source, expected in filter_cases(controls=True, label=label):
        yield name, [tool], source.encode(), expected.encode(), int(source != expected)
    if label in ("v1.4.0", "v1.5.0", "v1.6.0"):
        gap = " parcel. " + "Please confirm delivery by Friday. 如需改期，请联系门店。\r\n" * 1_500 + " Report: "
        for name, body, before, after in (
            ("meeting", " the draft at ", "15:00", "16:00"),
            ("temperature", gap, "25°C", "25 °F"),
            ("dimensions", gap, "4 x 6 cm", "4 x 6mm"),
            ("price", gap, "USD 12", "USD 17"),
        ):
            verb = "Share" if name == "meeting" else "Ship"
            pair = ["Send" + body + before + ".", verb + body + after + "."]
            data = json.dumps(pair, ensure_ascii=False, separators=(",", ":")).encode()
            wanted = (verb + body + before + ".").encode()
            yield "review_" + name, ["review", "--keep-flagged"], data, wanted, 1
        for ending, gap in (("lf", "\n"), ("crlf", "\r\n"), ("nel", "\x85"), ("ls", "\u2028"), ("ps", "\u2029")):
            rows = [("break", ("draft" + gap) * 7000, (gap + "note") * 3000)]
            if ending in ("lf", "ls"):
                items = "".join(f"SKU-{i}{gap}" for i in range(1001, 8001))
                bins = "".join(f"{gap}仓位{i}" for i in range(1001, 4001))
                rows.append(("inventory", items, bins))
            for kind, head, tail in rows:
                pair = [head + stamp + tail for stamp in ("07:35", "06:00")]
                data = json.dumps(pair, ensure_ascii=False, separators=(",", ":")).encode()
                yield f"review_{kind}_{ending}", ["review", "--keep-flagged"], data, pair[0].encode(), 1
    for name, original, revision, kept in review_cases(label):
        data = json.dumps([original, revision], ensure_ascii=False, separators=(",", ":")).encode()
        yield name, ["review", "--keep-flagged"], data, kept.encode(), 1
    if regular_file:
        # A single unique line at the input limit. No 64 MiB stdout pipe.
        yield "check_64mib", ["--check", "unique-lines"], b"x" * (64 * 1024 * 1024), b"", 0


def measure_cli(paths, rounds, label, regular_file):
    """Include a fresh process and captured stdout. Stage and rewind input files before timing."""
    binaries = [path.resolve(strict=True) for path in paths]
    current_version = (ROOT / "VERSION").read_text().strip()
    if binaries[0].samefile(binaries[1]) or label == "v" + current_version:
        raise SystemExit("Provide two different CLI builds")
    for binary, version in zip(binaries, (label[1:], current_version)):
        answer = subprocess.run([binary, "--version"], capture_output=True, timeout=15)
        if answer.returncode or answer.stderr or answer.stdout != f"oneclick {version}\n".encode():
            raise SystemExit(f"Expected oneclick {version} at {binary}")
    print(HEADER, flush=True)
    prefix = "cli_file_" if regular_file else "cli_"
    for index, (name, args, data, wanted, code) in enumerate(cli_cases(label, regular_file)):
        with tempfile.TemporaryFile() if regular_file else nullcontext() as source:
            if source is not None:
                source.write(data)
                source.flush()
            inputs = {"stdin": source} if source is not None else {"input": data}

            def invoke(binary, options, expected, status):
                if source is not None:
                    source.seek(0)
                start = perf_counter_ns()
                result = subprocess.run([binary, *options], capture_output=True, timeout=30, **inputs)
                elapsed = perf_counter_ns() - start
                if result.returncode != status or result.stdout != expected or result.stderr:
                    raise SystemExit(f"Incorrect result for {prefix}{name} with {' '.join(options)}")
                return elapsed

            check = args if args[0] == "--check" else ["--check", args[0]]
            for binary in binaries:
                invoke(binary, check, b"", code)
            for run in range(rounds):
                times = [[], []]
                for trial in range(24):
                    first = (index + run + trial) % 2
                    for side in (first, 1 - first):
                        elapsed = invoke(binaries[side], args, wanted, 0)
                        if trial >= 3:
                            times[side].append(elapsed)
                for version, values in zip((label, "current"), times):
                    values.sort()
                    print(f"{run + 1},{version},{prefix}{name},{len(data)},21,{values[10]},{values[19]},,", flush=True)


def measure(folder, rounds, version, extended, stream=False):
    # Keep each pinned source in a separate directory from its current counterpart.
    pinned = folder / "baseline"
    pinned.mkdir()
    files = baseline(pinned, version, stream)
    if not files:
        print(f"Local {version} history unavailable. Measuring current sources only.", file=sys.stderr)
    binaries = []
    latest = [ROOT / name for name in STREAM_BASELINES[version]] if stream else current()
    harness = ROOT / ("Scripts/BenchmarkStream.swift" if stream else "Scripts/BenchmarkWorkbench.swift")
    for label, sources in [(version, files), ("current", latest)]:
        if not sources:
            continue
        binary = folder / label
        flags = ["-D", "LEGACY_GROUPED_REVIEW"] if label == "v1.2.0" else []
        if not stream and label != "current":
            flags += ["-D", "HISTORICAL_JSON_SELECTION"]
        if label in ("v1.2.0", "v1.3.0", "v1.3.1"):
            flags += ["-D", "LEGACY_VALUE_GROUPS"]
        subprocess.run(["swiftc", "-swift-version", "6", "-O", "-whole-module-optimization", *flags,
                        harness, *sources, "-o", binary], check=True)
        binaries.append(binary)

    suites = ("editor", "unique", "extended", "duplicates") if extended else ("editor", "unique")
    if stream:
        # Start a fresh process per fixture, including the retained-snapshot controls.
        suites = subprocess.check_output([binaries[-1], "--list"], text=True).splitlines()
        if not suites or len(set(suites)) != len(suites) or any(not re.fullmatch(r"[a-z0-9_]+", s) for s in suites):
            raise SystemExit("Expected one unique stream fixture per line")
    print(HEADER, flush=True)
    for index in range(rounds):
        for binary in binaries if index % 2 == 0 else reversed(binaries):
            for suite in suites:
                args = ["--csv", suite] if stream else [suite]
                output = subprocess.check_output([binary, *args], text=True)
                if stream and (len(output.splitlines()) != 1 or not output.startswith(f"stream_{suite},")):
                    raise SystemExit(f"Incorrect stream report for {suite}")
                for line in output.splitlines():
                    print(f"{index + 1},{binary.name},{line}", flush=True)
            if extended:
                for mode, cases in (("filter", filter_cases(label=version)), ("review", review_cases(version))):
                    for case in cases:
                        payload = json.dumps(case, ensure_ascii=False).encode()
                        output = subprocess.check_output([binary, mode], input=payload)
                        lines = output.decode("ascii").splitlines()
                        expected = [case[0]] if mode == "filter" else [case[0], case[0] + "_preview"]
                        if [line.partition(",")[0] for line in lines] != expected:
                            raise SystemExit(f"Incorrect {mode} report for {case[0]}")
                        for line in lines:
                            print(f"{index + 1},{binary.name},{line}", flush=True)


def summarize(path):
    """Recreate the table without compiling Swift. Pair the same round before rounding."""
    measurements, runs, versions, sizes, edits = {}, set(), set(), {}, {}
    with path.open(encoding="utf-8", newline="") as stream:
        reader = csv.DictReader(stream)
        if reader.fieldnames != HEADER.split(","):
            raise SystemExit("Expected the CSV from make benchmark-workbench")
        for row in reader:
            name, version = row["fixture"], row["version"]
            if None in row or None in row.values() or not re.fullmatch(r"[a-z0-9_]+", name):
                raise SystemExit(f"Invalid result on CSV line {reader.line_num}")
            try:
                run, size, samples, p50, p95 = (int(row[k]) for k in
                                                ("round", "input_bytes", "samples", "p50_ns", "p95_ns"))
                count = int(row["edits"]) if row["edits"] else None
                peak = int(row["peak_KiB"]) if row["peak_KiB"] else None
            except (TypeError, ValueError):
                raise SystemExit(f"Invalid number on CSV line {reader.line_num}") from None
            key = (name, version, run)
            if (key in measurements or version not in (*BASELINES, "current") or
                    run < 1 or size < 1 or samples != 21 or not 0 < p50 <= p95 < 2**64 or
                    size != sizes.setdefault(name, size) or count != edits.setdefault((name, version), count) or
                    (count is not None and count < 0) or (peak is not None and not 0 < peak < 2**63)):
                raise SystemExit(f"Inconsistent results on CSV line {reader.line_num}")
            measurements[key] = p50, p95, peak
            runs.add(run)
            versions.add(version)
    if ("current" not in versions or min(runs) != 1 or max(runs) != len(runs) or
            len(measurements) != len(runs) * len(versions) * len(sizes)):
        raise SystemExit("Missing a round, version or fixture")

    if len(versions) > 2:
        raise SystemExit("Expected at most one baseline per CSV")
    # A source-only checkout may have no baseline at all.
    label = next(iter(versions - {"current"}), "baseline")
    pair = (label, "current")
    print(f"fixture,input_bytes,{label}_p50_ms,current_p50_ms,{label}_p95_ms,current_p95_ms,median_ratio,"
          f"{label}_edits,current_edits,{label}_peak_MiB,current_peak_MiB")
    for name, size in sizes.items():
        def times(version, index):
            return [measurements[name, version, run][index] for run in sorted(runs)] if version in versions else []

        cells = [times(version, index) for index in (0, 1) for version in pair]
        ratios = [old / new for old, new in zip(cells[0], cells[1])]
        values = [f"{median(data) / 1e6:.6f}" if data else "" for data in cells]
        values.append(f"{median(ratios):.2f}" if ratios else "")
        for version in pair:
            count = edits.get((name, version))
            values.append(str(count) if count is not None else "")
        for version in pair:
            peaks = times(version, 2)
            values.append(f"{median(peaks) / 1024:.1f}" if peaks and None not in peaks else "")
        print(",".join([name, str(size), *values]))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", choices=BASELINES, help=f"local release to compare (default: {DEFAULT})")
    suite = parser.add_mutually_exclusive_group()
    suite.add_argument("--extended", action="store_true", help="also measure distant edits and more offline filters")
    suite.add_argument("--stream", action="store_true", help="compare the macOS stream decoder (default baseline v1.4.0)")
    suite.add_argument("--cli", type=Path, nargs=2, metavar=("OLD", "NEW"),
                       help="run two local oneclick binaries with fresh pipes (default baseline v1.4.0)")
    suite.add_argument("--cli-file", type=Path, nargs=2, metavar=("OLD", "NEW"),
                       help="read each input from a regular file on stdin (default baseline v1.4.0)")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--rounds", type=int, choices=range(1, 10), help="measurement rounds (default: 3)")
    mode.add_argument("--summary", type=Path, metavar="CSV", help="summarize p50, p95 and paired ratios in an existing CSV")
    options = parser.parse_args()
    if options.summary:
        if options.baseline or options.extended or options.cli or options.cli_file or options.stream:
            parser.error("--summary reads the versions and fixtures from the CSV")
        try:
            summarize(options.summary)
        except (OSError, UnicodeError, csv.Error) as error:
            parser.error(str(error))
        sys.exit(0)
    if options.cli or options.cli_file:
        try:
            measure_cli(options.cli or options.cli_file, options.rounds or 3, options.baseline or "v1.4.0",
                        regular_file=bool(options.cli_file))
        except (OSError, subprocess.SubprocessError) as error:
            parser.error(str(error))
        sys.exit(0)
    if options.stream:
        options.baseline = options.baseline or "v1.4.0"
        if sys.platform != "darwin" or options.baseline not in STREAM_BASELINES:
            parser.error("--stream requires macOS and supports --baseline " + ", ".join(STREAM_BASELINES))
    build = ROOT / ".build"
    build.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="workbench-", dir=build) as scratch:
        measure(Path(scratch), options.rounds or 3, options.baseline or DEFAULT, options.extended, options.stream)
