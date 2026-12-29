# Performance · 性能实测

**Historical measurements.** The latest tables compare v1.5.0 with a v1.6.0 candidate. v1.7.0 removed the Mac text workbench. The editor timings describe earlier releases. You can still check every CSV with the commands under [Reproduce](#reproduce--复现). To rerun a retired editor test, first switch to the revision shown in its section.

**历史数据。** 最新一组实测对比的是 v1.5.0 和 v1.6.0 候选版。v1.7.0 已移除 Mac 文本工作台。当前代码可复算所有历史 CSV。若要重新测量原生编辑器，请先按对应章节切换到当时的版本。

**How much time does the command save?** On a 120,045-byte test draft with Chinese text at the start of a long URL path, Swift comparison took **16.12 → 2.20 ms**. Including a fresh process, both drafts piped in and the result written to stdout, the same job took **20.60 → 6.48 ms**. On a 44-byte draft with a short link, both commands took about **2.8 ms**.

**v1.6.0 在什么情况下更快？** 这组长链接把「讲义」放在路径开头。单测对比函数，五轮耗时比的中位数为 **7.37 倍**。算上启动命令行、读入两稿和输出成稿则为 **3.17 倍**。短链接的整条命令几乎没有变化。下文还列出更慢的样例和内存开销。

[Review · 审阅](#draft-comparison--草稿对比) · [CLI · 命令行](#command-line--命令行) · [Filters · 本地工具](#text-and-json--文字与-json) · [Streaming · 流式回复](#stream-decoding--流式解码) · [Mac · 原生编辑器](#native-editor--原生编辑器) · [Reproduce · 复现](#reproduce--复现) · [History · 历史数据](#earlier-versions--跨版本对照)

[Explore all 208 measurements](https://linw-dev.github.io/OneclickAI/benchmarks/#en) · [浏览 208 项](https://linw-dev.github.io/OneclickAI/benchmarks/#zh) · [Long link · 长链接](https://linw-dev.github.io/OneclickAI/benchmarks/#en/core-review_link_unicode_start-120045) · [Price and percentage · 金额与百分比](https://linw-dev.github.io/OneclickAI/benchmarks/#zh/core-review_price_percent-18) · [Stream memory · 流式内存](https://linw-dev.github.io/OneclickAI/benchmarks/#zh/stream-stream_held_2-1261607)

Open a case to compare both versions, then choose **Show readings** for the five round medians or the two Mac batches per version. Use **See also** to compare a Swift operation with the CLI or to change one test condition. The same draft can have different byte counts. A CLI review receives both drafts as JSON. The library lists the original draft alone.

选一项后点**展开本项读数**，可核对每轮中位数或每版两批 Mac 计时。用**相关测量**切换同组样例，注意计时范围和字节数。命令行审阅计入两份草稿和 JSON 语法，Swift 库只列原稿大小。页面从六份已发布的 CSV 构建，详见[构建与核对](../Demo/README.md#explore-the-timings--查看性能实测)。

### How to read the tables · 如何读表

Times are **milliseconds** on one Apple M6 Mac. We compared v1.5.0 with [the v1.6.0 candidate](https://github.com/linw-dev/OneclickAI/commit/5795e857f08f7c2330fb32e28aaea32463de269a) on synthetic inputs. The six reports cover **208 measurements**, including several views of the same inputs. None measures model speed, network time or a complete browser session.

- **Old / new** above 1 means v1.6.0 took less time. Each timing and ratio is a separate median. For the libraries, CLI and decoder, each of five rounds has 21 timed trials per version. We divide each pair of p50s and take the median of the five ratios. That can differ from dividing the two displayed p50s, even in direction when the difference is small.
- For Mac editor tasks we divide the medians of 18 samples per version. The timers stop before drawing. Small differences and occasional pauses can vary between runs.

表中单位为毫秒。耗时比大于 1 代表新版用时更短。五轮测试分别统计每列的中位数，耗时比也先逐轮相除再取中位数。Mac 编辑器直接比较两组各 18 次的中位数。测试使用合成输入，部分指标来自同一批稿件，无法合并成全应用提速倍数。

## Draft comparison · 草稿对比

[95 library measurements × 5 rounds](benchmarks-v1.6.0.csv) · [Timed code](../Scripts/BenchmarkWorkbench.swift) · [Paired inputs and expected text](../Scripts/benchmark_workbench.py)

| Compare only | Original bytes | v1.5.0 p50 | v1.6.0 p50 | New p95 | Old / new | Choices |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Short link | 44 | 0.00629 | 0.00354 | 0.00471 | 1.78× | 3 → 3 |
| Chinese hostname | 72 | 0.01288 | 0.00579 | 0.00713 | 2.21× | 3 → 3 |
| Long ASCII path | 120,038 | 2.510 | 2.429 | 2.536 | 1.01× | 3 → 3 |
| Chinese at end of long path | 120,045 | 5.984 | 2.397 | 2.451 | 2.49× | 3 → 3 |
| Chinese at start of long path | 120,045 | 16.118 | 2.202 | 2.234 | 7.37× | 3 → 3 |
| 20,000 `%20` escapes | 120,038 | 2.530 | 2.289 | 2.339 | 1.10× | 3 → 3 |
| Price + order ID | 26 | 0.00717 | 0.00683 | 0.00858 | 1.04× | 3 → 4 |
| Price + percentage | 18 | 0.00796 | 0.01313 | 0.01475 | 0.62× | 3 → 4 |
| Verb and temperature 1,500 paragraphs apart | 105,028 | 0.03800 | 0.03867 | 0.04196 | 0.98× | 2 → 2 |
| Two changes around 1,200 notes | 57,223 | 0.02529 | 0.02571 | 0.02633 | 0.98× | 2 → 2 |

In the six link examples, the first word changes from `Read` to `Open`, the last part of the address from `draft` to `final` and the last word from `today` to `tomorrow`. Choosing the flagged original keeps the old link and accepts the two new words in both versions. The long path deliberately repeats `hthx-` 24,000 times. Swift can now resume scanning plain bytes after Chinese characters. Moving those characters to the far end reduces the gain to **2.49×**. Rows with a `_preview` suffix in the CSV also include the proposed text and UTF-16 ranges.

The two price examples offer a fourth choice. For `$10 5%` → `$20 6 %`, you can accept the new price and keep the old percentage. Comparison took about **5 µs more** in all five rounds. We check the bytes of both complete drafts and the corresponding edit spans after the timer. We also check the mixed output that keeps all flagged originals against an independently written answer for each link and price case.

六组网址都可以只保留原链接，采用前后的新措辞。超长路径用来检验扫描过程，日常短链接可参考首行。金额和百分比从一处拆为两处，可以单独选择。CSV 中的 `_preview` 包括生成预览文字和改动范围，不含界面排版。

## Command line · 命令行

[43 pipe measurements](benchmarks-v1.6.0-cli.csv) · [44 file measurements](benchmarks-v1.6.0-cli-file.csv) · [CLI runner](../Scripts/benchmark_workbench.py)

| Input and operation | Bytes on stdin | v1.5.0 p50 | v1.6.0 p50 | New p95 | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Pipe, short link | 98 | 2.824 | 2.797 | 2.988 | 1.01× |
| Pipe, Chinese at start of long path | 240,100 | 20.595 | 6.483 | 6.753 | 3.17× |
| File, Chinese at start of long path | 240,100 | 19.660 | 5.570 | 5.956 | 3.52× |
| Pipe, Chinese at end of long path | 240,100 | 10.324 | 6.704 | 6.951 | 1.53× |
| File, Chinese at end of long path | 240,100 | 9.270 | 5.763 | 5.968 | 1.60× |
| Pipe, price + percentage | 54 | 2.750 | 2.804 | 3.029 | 0.99× |
| Pipe, bilingual paragraphs | 2,120,000 | 19.711 | 18.034 | 18.287 | 1.09× |
| Pipe, mixed digits | 585,000 | 13.194 | 10.892 | 11.142 | 1.21× |
| File, mixed digits | 585,000 | 10.869 | 8.474 | 10.074 | 1.28× |
| File, `--check` only | 67,108,864 | 23.786 | 24.151 | 24.993 | 1.00× |

Each trial starts one CLI process, feeds it stdin and collects stdout and stderr. The review command uses `review --keep-flagged` with a JSON pair. The byte count includes both drafts and JSON syntax. Tests alternate which binary runs first. Both must give the expected exit status and exact output, with empty stderr. The runner checks `--check` separately, except in the final row which times the check itself.

“文件”指把普通文件重定向到标准输入。这里没有测量 `review --files` 分别打开两个文件或生成 HTML 的耗时。长链接的两个版本都逐字节核对过成稿，首行的短网址和金额样例在不同轮次互有快慢。最后一行的 64 MiB 输入只返回退出状态。

## Text and JSON · 文字与 JSON

| Library operation | Bytes | v1.5.0 p50 | v1.6.0 p50 | New p95 | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Join 50,000 Chinese paragraphs | 1,500,000 | 3.901 | 3.428 | 3.529 | 1.14× |
| Join 40,000 bilingual paragraphs | 2,120,000 | 6.758 | 5.305 | 5.448 | 1.28× |
| Join 12,000 varied Chinese paragraphs | 615,894 | 1.175 | 1.059 | 1.106 | 1.11× |
| Join notes to 40,000 numbered items | 1,188,894 | 3.949 | 2.871 | 2.950 | 1.36× |
| Keep 60,000 Chinese list items | 840,000 | 2.920 | 2.254 | 2.330 | 1.30× |
| Keep 45,000 items with mixed digits | 585,000 | 7.781 | 5.481 | 5.571 | 1.41× |
| Find the JSON error and select it, ASCII | 1,600,005 | 2.825 | 2.317 | 2.483 | 1.22× |
| Find the JSON error and select it, Chinese | 1,600,008 | 1.803 | 1.618 | 1.653 | 1.13× |
| Deduplicate 500,000 distinct lines | 4,000,000 | 21.872 | 21.876 | 22.102 | 1.00× |
| Repeat 1,000 lines in shuffled batches | 4,000,000 | 12.914 | 12.785 | 13.045 | 1.01× |

All six `joinLines` cases improved in each of the five rounds. The varied Chinese sample has indentation, different instructions and eight types of line break. The mixed list alternates `1２.`, `2三、` and `3️⃣)`. Each item must keep its own line. Deduplicating 500,000 distinct lines took **21.872 → 21.876 ms**. The median peak for each process was **24.2 MiB**.

JSON rows use `_total`, from diagnosis through finding the selection. `_locate` in the CSV starts with an existing diagnostic. Both exclude scrolling and drawing. The target range and error reason are checked every time.

六组断行修复都保留预期的段落和列表边界。50 万条不同的行去重，两版耗时相差约 4 微秒。按不同顺序反复输入相同的 1,000 行也接近持平。JSON 表格计入诊断和定位，单独的定位指标从已知错误开始。输入框刷新与结果排版见下方原生测试。

## Stream decoding · 流式解码

[11 replay measurements × 5 rounds](benchmarks-v1.6.0-stream.csv) · [Test harness](../Scripts/BenchmarkStream.swift) · [Decoder](../Sources/OneclickAI/Service/AI/CompletionStream.swift)

| Local replay | v1.5.0 p50 | v1.6.0 p50 | New p95 | Old / new | Process peak MiB |
| --- | ---: | ---: | ---: | ---: | ---: |
| 128 structured events | 0.204 | 0.190 | 0.198 | 1.08× | 4.5 → 4.4 |
| 2,048 structured events | 4.803 | 4.633 | 4.791 | 1.04× | 6.5 → 6.6 |
| 16,384 structured, keep none | 37.893 | 36.225 | 36.712 | 1.05× | 16.0 → 16.7 |
| 16,384 structured, keep one | 38.150 | 36.239 | 36.522 | 1.04× | 16.3 → 17.1 |
| 16,384 structured, keep two | 102.703 | 36.351 | 36.719 | 2.83× | 16.4 → 17.1 |
| 16,384 plain, keep one | 31.266 | 29.682 | 30.179 | 1.05× | 13.5 → 13.9 |
| 16,384 structured at 5 ms, keep one | 37.514 | 35.700 | 36.314 | 1.05× | 16.1 → 17.2 |
| 256 plain, 8 KiB each | 6.214 | 6.063 | 6.733 | 1.01× | 21.9 → 22.0 |

Each structured run with 16,384 events feeds the same 1,261,607 bytes to the decoder. At a simulated 40 ms per event, it publishes 16,384 previews. Holding two previous previews used to make a full string copy more likely with each small update. While the buffers fit in 1 MiB each, the decoder can now wait one more frame before reusing one. That costs some memory. With zero or one previous preview the speedup was much smaller.

The clock advances without waiting. Bursts at 5 ms are coalesced at a minimum interval of 33 ms. An untimed pass checks every preview. Timed runs check frame counts, total preview bytes, final text and the raw response after timing. The last column is the median of five **process** peaks, including setup, validation, warmups and all replays.

同一份 16,384 段的结构化输入，保留两份旧预览时，每轮 p50 从 **98.71–103.98 毫秒**降至 **36.03–36.54 毫秒**。进程峰值中位数从 **16.4 增至 17.1 MiB**。只保留一份或不保留时变化较小。除标明 5 毫秒的一行外，事件间隔均模拟为 40 毫秒。这里只测本地解码和生成预览。

## Native editor · 原生编辑器

[432 JSON timings](draft-preview-v1.6.0.csv) · [Preview test](https://github.com/linw-dev/OneclickAI/blob/v1.6.0/Tests/OneclickAITests/NativePreviewBenchmarkTests.swift) · [Result pane](https://github.com/linw-dev/OneclickAI/blob/v1.6.0/Sources/OneclickAI/View/Workbench/JSONPreviewPane.swift)

| One letter changed | Bytes | v1.5.0 p50 | v1.6.0 p50 | Old / new | Layout reused / 18 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Near the start | 65,536 | 134.53 | 126.57 | 1.06× | 0 → 0 |
| A quarter in | 65,536 | 124.41 | 118.94 | 1.05× | 18 → 18 |
| Middle | 65,536 | 119.04 | 117.60 | 1.01× | 18 → 18 |
| Near the end | 65,536 | 107.24 | 106.97 | 1.00× | 18 → 18 |
| Middle, selection in old result | 65,536 | 119.47 | 117.35 | 1.02× | 18 → 18 |
| Near the end, selection in old result | 65,536 | 113.89 | 113.98 | 1.00× | 18 → 18 |
| Near the start | 262,144 | 429.53 | 363.59 | 1.18× | 0 → 0 |
| A quarter in | 262,144 | 316.54 | 279.03 | 1.13× | 18 → 18 |
| Middle | 262,144 | 226.17 | 204.15 | 1.11× | 18 → 18 |
| Near the end | 262,144 | 118.36 | 115.49 | 1.02× | 18 → 18 |
| Middle, selection in old result | 262,144 | 247.04 | 226.23 | 1.09× | 18 → 18 |
| Near the end, selection in old result | 262,144 | 136.89 | 136.14 | 1.01× | 18 → 18 |

A single letter changes inside a long JSON string mixing Chinese, Latin, emoji and combining marks. Each sample includes the normal **80 ms** wait, formatting, SwiftUI delivery and TextKit layout of the visible result in a hidden 566 × 320 point pane. We check the formatted bytes against an independent answer. The previous text must be hidden while waiting. If the old result had a selection, we check that it stays on its own copy.

At 32 KiB and up the read-only JSON pane uses fixed spacing. Turning off pair kerning avoids work in long runs of fallback fonts. Some punctuation takes more space, which can change line breaks. The input editor and file contents are unaffected. The last column counts samples reusing the previous layout manager, even if the view itself changed.

修改 256 KiB JSON 开头附近的字母，结果首屏排版从 **429.53 降至 363.59 毫秒**。修改末尾时从 **118.36 降至 115.49 毫秒**。最后一列是每版 18 次中复用排版管理器的次数。这里的固定字距只用于较大的只读预览。中文、日文标点可能恢复全宽，换行位置也可能跟着变化。

### Replacing the input · 更换输入稿

[108 import timings](draft-import-v1.6.0.csv) · [Import test](https://github.com/linw-dev/OneclickAI/blob/v1.6.0/Tests/OneclickAITests/NativeDraftBenchmarkTests.swift)

| Replace 66,012 UTF-16 units | New units | v1.5.0 p50 | v1.6.0 p50 | Old / new |
| --- | ---: | ---: | ---: | ---: |
| Switch font, short JSON | 14 | 0.5360 | 0.5152 | 1.04× |
| Keep font, short JSON | 14 | 0.5100 | 0.5240 | 0.97× |
| Switch font, equal length | 66,012 | 105.0244 | 104.9271 | 1.00× |

With a word selected halfway down the input, the test times `openOffline` through layout of the first character of the replacement. The font switch goes from the default system face to monospaced JSON. It checks the new text, caret, view position and font. Tool completion and drawing happen outside the timer.

原文中段已选中一个词。更换输入稿计到新稿首字符排版完成。两版换成短稿都约需 0.5 毫秒，换成等长的混排稿件仍需约 105 毫秒。

## Reproduce · 复现

The test machine on 27 December 2026 was a 12-core Apple M6 Mac with 16 GiB of memory, macOS 27.3.1, Apple Swift 6.4.4 (arm64) and Python 3.9.6. We measured [v1.5.0](https://github.com/linw-dev/OneclickAI/tree/v1.5.0) and [5795e85](https://github.com/linw-dev/OneclickAI/commit/5795e857f08f7c2330fb32e28aaea32463de269a) one suite at a time. Paced synthetic stability tests continued in the background. The other processes and the OS can affect timing.

**Read the results.** Run these in the project root, including an unpacked source ZIP. Python 3 is enough. 六份 CSV 共 2,470 行记录，不含表头。其中 1,930 行为每轮的统计量，另有 540 次原生界面计时。复算已有数据无需 Mac、Swift 或 Git。

```sh
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.6.0.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.6.0-cli.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.6.0-cli-file.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.6.0-stream.csv
python3 Scripts/benchmark_draft.py --summary docs/draft-import-v1.6.0.csv
python3 Scripts/benchmark_draft.py --summary docs/draft-preview-v1.6.0.csv
```

**Measure the current libraries against v1.6.0.** In a full clone with Swift 6 and Python 3, run the following from the project root. The JSON `_diagnose` rows measure the parser. For continuity, `_locate` and `_total` use the same range lookup as v1.6.0, now confined to the [benchmark harness](../Scripts/BenchmarkWorkbench.swift). A source ZIP can measure the current libraries alone.

**测量当前版本。** 完整克隆可对照 v1.6.0，源码 ZIP 可单独测量当前库。JSON 解析耗时见 `_diagnose`。为便于和旧数据对照，`_locate` 和 `_total` 沿用 v1.6.0 的定位函数，仅供基准测试。

```sh
mkdir -p .build
python3 Scripts/benchmark_workbench.py --baseline v1.6.0 --extended --rounds 5 > .build/current.csv
python3 Scripts/benchmark_workbench.py --summary .build/current.csv
```

**Reproduce the historical v1.6.0 run.** Use a full clone with Git, Swift 6, Python 3 and Make. A source ZIP lacks the history for a paired run. The same [harness](../Scripts/benchmark_workbench.py) verifies the pinned baseline sources and compiles both versions with `swiftc -swift-version 6 -O -whole-module-optimization`. The CLI needs the two Release binaries as well.

```sh
git clone https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
git switch --detach 5795e857f08f7c2330fb32e28aaea32463de269a
mkdir -p .build
python3 Scripts/benchmark_workbench.py --baseline v1.5.0 --extended --rounds 5 > .build/libraries.csv
python3 Scripts/benchmark_workbench.py --summary .build/libraries.csv

old="$(mktemp -d)"
git archive v1.5.0 | tar -x -C "$old"
make -C "$old" cli
make cli
python3 Scripts/benchmark_workbench.py --baseline v1.5.0 --cli "$old/Build/bin/oneclick" Build/bin/oneclick --rounds 5 > .build/pipes.csv
python3 Scripts/benchmark_workbench.py --summary .build/pipes.csv
python3 Scripts/benchmark_workbench.py --baseline v1.5.0 --cli-file "$old/Build/bin/oneclick" Build/bin/oneclick --rounds 5 > .build/files.csv
python3 Scripts/benchmark_workbench.py --summary .build/files.csv
```

**Stay on the v1.6.0 candidate** for local streaming and native editors on macOS. The editor tests need Swift Testing and a desktop session. The [native runner](https://github.com/linw-dev/OneclickAI/blob/v1.6.0/Scripts/benchmark_draft.py) reads committed revisions and builds each with the same test code. Use the explicit baseline in every command.

```sh
python3 Scripts/benchmark_workbench.py --baseline v1.5.0 --stream --rounds 5 > .build/stream.csv
python3 Scripts/benchmark_workbench.py --summary .build/stream.csv
python3 Scripts/benchmark_draft.py --baseline v1.5.0 > .build/import.csv
python3 Scripts/benchmark_draft.py --summary .build/import.csv
python3 Scripts/benchmark_draft.py --baseline v1.5.0 --preview > .build/preview.csv
python3 Scripts/benchmark_draft.py --summary .build/preview.csv
```

- Library and decoder runs start with v1.5.0 in rounds 1, 3 and 5, then reverse order in rounds 2 and 4. CLI trials alternate within each round. After three warmups we sort 21 timings. p50 and p95 are the 11th and 20th values. Each `clean_short` and `json_object_short` library sample averages 1,024 calls.
- The native tests use Release builds in old, new, new, old order after warming up both builds. Each batch discards a warmup per case, then keeps nine samples per case.

测试使用一台 12 核 Apple M6 Mac，内存 16 GiB，系统与工具链版本见本节开头。六组对照串行运行，后台有定速合成回放。复测请用完整克隆和两个版本的 Release 命令行，显式指定 `--baseline v1.5.0`。原生编辑器按旧、新、新、旧四批计时，每批每项先预热一次，再记录九次。

## Stability checks · 持续回放

```sh
make check-replays
make exercise-text EXERCISE_SECONDS=3600
make exercise-review EXERCISE_SECONDS=3600
```

Start with the quick check, 210 cases per library. The optional hour-long [text](../Scripts/ExerciseText.swift) and [review](../Scripts/ExerciseReview.swift) commands run in one process per library. They cover output bytes, mixed decisions, cancellation and size boundaries. A final `PASS` reports elapsed seconds and counts.

快速回放每个库各 210 组。可选的两条长测命令各运行一小时。使用合成输入，无需打开文档、访问模型或读取系统剪贴板。

## Earlier versions · 跨版本对照

<details>
<summary><strong>v1.5.0 measurements · 2026-12-26 历史数据</strong></summary>

**How much time does the command save?** In a 105,028-byte test draft, the opening changes from “Send” to “Ship” and the last line changes from **25°C** to **25 °F**. Both releases let you keep the temperature and accept the new verb. On one Apple M6 Mac the comparison took **6.944 → 0.038 ms**. Starting a new process, reading the JSON pair through a pipe and writing the chosen draft took **11.419 → 4.452 ms**.

**改写首句，保留末尾的温度。** 两处改动之间有 1,500 段重复的中英双语送货说明。v1.5.0 可以跳过大段相同内容。与 v1.4.0 相比，单独计时的对比函数快 **183.15 倍**，加入命令行启动、管道读写和生成定稿后快 **2.56 倍**。短稿和打乱顺序的清单可能更慢。下表中的倍率都只适用于相应输入和操作。

### How to read the tables · 如何读表

All times are in milliseconds. **Old / new** above 1 means v1.5.0 took less time. For the libraries, CLI and stream decoder we report the median of five rounds for each column, including the ratio of paired p50 values. Dividing the displayed medians may give a different answer. A few microseconds of noise can even reverse the direction of a small change. The native panes use the ratio of two 18-sample medians. The tests use synthetic drafts and exclude network and model time.

耗时单位为毫秒。库、命令行和解码器每轮预热三次，再测 21 次。p50 和 p95 分别取排序后的第 11 和第 20 个值。表中每列单独取五轮中位数，包括每轮用旧版 p50 除以新版 p50 的比值。小于 1 表示新版更慢。原生界面按每版 18 次的中位数相除。样例之间会共用输入或计时区间，请勿将各行相加或用单一倍率概括整款应用。

### v1.5.0 Native editor · 原生编辑器

[432 individual timings](draft-preview-v1.5.0.csv) · [Test and expected output](https://github.com/linw-dev/OneclickAI/blob/v1.5.0/Tests/OneclickAITests/NativePreviewBenchmarkTests.swift) · [Preview pane](https://github.com/linw-dev/OneclickAI/blob/v1.5.0/Sources/OneclickAI/View/Workbench/JSONPreviewPane.swift)

| One letter changed | Input | v1.4.0 p50 | v1.5.0 p50 | Old / new | Same view in v1.5.0 | Layout reused out of 18, old → new |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Near the start | 64 KiB | 136.892 | 136.768 | 1.00× | 0/18 | 0 → 0 |
| One quarter in | 64 KiB | 133.377 | 124.729 | 1.07× | 18/18 | 0 → 18 |
| Middle | 64 KiB | 135.179 | 123.280 | 1.10× | 18/18 | 0 → 18 |
| Near the end | 64 KiB | 109.621 | 110.850 | 0.99× | 18/18 | 18 → 18 |
| Near the end, old preview has a selection | 64 KiB | 135.155 | 115.968 | 1.17× | 0/18 | 0 → 18 |
| Middle, old preview has a selection | 64 KiB | 135.791 | 122.807 | 1.11× | 0/18 | 0 → 18 |
| Near the start | 256 KiB | 429.570 | 428.240 | 1.00× | 0/18 | 0 → 0 |
| One quarter in | 256 KiB | 428.175 | 318.481 | 1.34× | 18/18 | 0 → 18 |
| Middle | 256 KiB | 432.230 | 224.968 | 1.92× | 18/18 | 0 → 18 |
| Near the end | 256 KiB | 118.177 | 117.627 | 1.00× | 18/18 | 18 → 18 |
| Near the end, old preview has a selection | 256 KiB | 428.817 | 137.548 | 3.12× | 0/18 | 0 → 18 |
| Middle, old preview has a selection | 256 KiB | 429.290 | 244.439 | 1.76× | 0/18 | 0 → 18 |

We alternate A and B in a single-line JSON document with Chinese text, emoji and combining accents. The previous result is at the top of a hidden 566 × 320 pt window. For the two selection cases, the old output has seven UTF-16 units selected near the top. The clock starts when `WorkbenchModel.edit` receives an already constructed input. It includes the normal 80 ms wait, formatting, SwiftUI updates, polling and layout of the visible output. It excludes typing, input construction and drawing.

A selected result gets a different text view so a delayed command cannot act on the new output. The pane can reuse the layout manager after checking the text and attributes. It keeps at most one detached result up to 512 KiB. Unsupported edits fall back to a new layout. The test checks the expected UTF-8 independently of the formatter, verifies the previous result is hidden while waiting, and checks the new view starts at the top with an empty selection. The previous selection stays on its original copy.

在 256 KiB 单行 JSON 的中段改一个字母，结果首屏排版从 **432 降至 225 毫秒**。如果已在旧预览顶部选中文字，再改原文末段，则从 **429 降至 138 毫秒**。新版为已选文字保留独立视图，经过核对后可复用排版。表中最后两列分别记录视图和排版管理器是否复用。每项每版 18 次，计时含 80 毫秒等待、格式化、视图更新、轮询和首屏排版。开头附近的改动仍需约 428 毫秒。这组测试没有模拟键盘输入或计算屏幕绘制耗时。

### Replacing the input · 更换输入稿

[108 individual timings](draft-import-v1.5.0.csv) · [Import test](https://github.com/linw-dev/OneclickAI/blob/v1.5.0/Tests/OneclickAITests/NativeDraftBenchmarkTests.swift)

| Replace 66,012 UTF-16 units | New units | v1.4.0 p50 | v1.5.0 p50 | Old / new |
| --- | ---: | ---: | ---: | ---: |
| Switch to a monospaced font, short JSON | 14 | 0.511146 | 0.508000 | 1.01× |
| Keep the monospaced font, short JSON | 14 | 0.484270 | 0.491604 | 0.99× |
| Switch to a monospaced font, equal length | 66,012 | 104.927688 | 105.013896 | 1.00× |

We start with a word selected halfway down the input. We time `openOffline` through SwiftUI delivery and layout of the first character of the new input. The test does not wait for tool completion or drawing. Both versions reach the first character’s layout in about half a millisecond for the short input. The equal-length replacement still takes about 105 ms.

旧稿有 66,012 个 UTF-16 码元，中段已选中一个单词。换稿从调用 `openOffline` 开始，计时到新稿首字符排版完成，不需要等待结果区的 80 毫秒。换成短稿约需 0.5 毫秒，换成等长稿件约需 105 毫秒。两版差别很小。

### v1.5.0 Draft comparison · 草稿对比

[78 library metrics × 5 rounds](benchmarks-v1.5.0.csv) · [Fixtures and output checks](../Scripts/BenchmarkWorkbench.swift)

| Only compare the drafts | Original bytes | v1.4.0 p50 | v1.5.0 p50 | New p95 | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Verb and temperature at opposite ends | 105,028 | 6.944375 | 0.037916 | 0.040250 | 183.15× |
| Same verb change with `25 kg` → `25lb` | 105,028 | 6.940417 | 0.036958 | 0.040750 | 188.43× |
| Same verb change with `4 x 6 cm` → `4 x 6mm` | 105,031 | 6.949583 | 0.040916 | 0.041875 | 170.02× |
| Same verb change with `now` → `later` | 105,026 | 0.034292 | 0.031458 | 0.032292 | 1.09× |
| Three short edits to a sentence | 25 | 0.003208 | 0.003667 | 0.005625 | 0.89× |
| 256 scattered replacements | 129,280 | 2.307625 | 2.288875 | 2.306458 | 1.01× |

For each of the first four rows, both versions offer two choices. Outside the timer, the harness checks all four combinations, including the UTF-8 of each result. When the common text can be skipped safely, [DraftReview](../Sources/OneclickReview/ReviewRegion.swift) narrows the parts that need a full comparison. Nearby repeats and dense changes can still require more work. The short sentence took about half a microsecond longer in this run.

前四行都能独立选择两处改动。每份输入的四种组合都在计时外逐一核对。单词替换、短稿和分散的改动用作对照。数字附近出现单位或空格变化时，缩小需要对齐的范围能节约时间。边界不清时仍会走完整比较。

### Line separators · 换行符

| Compare and build the proposed text and ranges | Original bytes | v1.4.0 p50 | v1.5.0 p50 | New p95 | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Short repeated lines, LF | 57,005 | 0.012542 | 0.012500 | 0.012917 | 1.00× |
| Same, CRLF | 67,005 | 0.014625 | 0.014541 | 0.014708 | 1.01× |
| Same, NEL (U+0085) | 67,005 | 5.381584 | 0.017625 | 0.018084 | 305.99× |
| Same, line separator (U+2028) | 77,005 | 5.275958 | 0.019792 | 0.020042 | 266.28× |
| Same, paragraph separator (U+2029) | 77,005 | 5.253625 | 0.019792 | 0.020041 | 264.89× |
| Numbered items and bins, LF | 96,005 | 0.018334 | 0.018208 | 0.018708 | 1.01× |
| Same inventory, U+2028 | 116,005 | 4.325875 | 0.026500 | 0.026916 | 163.24× |

These 10,001-line inputs have a single time change from 07:35 to 06:00 between 7,000 lines above and 3,000 below. One series repeats “draft” and “note”. The other uses individual product and bin numbers, including Chinese labels. The CSV includes each comparison both with and without generating the proposed text and its UTF-16 ranges. These measurements share a start time and exclude layout and drawing.

每份清单只改第 7,001 行的时刻。前五行数据只改变换行符，后两行对比含编号和中文仓位的清单。常用的 LF 和 CRLF 原本已经很快。数百倍的差异出现在特定 Unicode 换行符上。表中含预览文本和高亮范围的生成，不含显示与绘制。

### v1.5.0 Command line · 命令行

[32 metrics with a pipe](benchmarks-v1.5.0-cli.csv) · [33 with stdin redirected from a file](benchmarks-v1.5.0-cli-file.csv) · [Runner](../Scripts/benchmark_workbench.py)

| Command and input | Bytes on stdin | v1.4.0 p50 | v1.5.0 p50 | New p95 | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Short meeting, pipe | 56 | 2.7997 | 2.7835 | 2.9882 | 1.01× |
| Verb and temperature, pipe | 216,064 | 11.4195 | 4.4521 | 4.6771 | 2.56× |
| Verb and temperature, file | 216,064 | 10.6025 | 3.5965 | 3.8976 | 2.96× |
| Inventory with U+2028, pipe | 232,017 | 8.4676 | 4.0626 | 4.2109 | 2.07× |
| Inventory with U+2028, file | 232,017 | 7.5349 | 3.1121 | 3.3053 | 2.42× |
| `unique-lines` on repeated 1,000-line blocks, pipe | 4,000,000 | 30.1655 | 18.3073 | 18.5353 | 1.65× |
| `unique-lines` on repeated 1,000-line blocks, file | 4,000,000 | 15.2112 | 3.2443 | 3.5496 | 4.69× |
| `unique-lines` on shuffled blocks, file | 4,000,000 | 15.6464 | 15.8255 | 16.4262 | 0.99× |
| Check one unchanged 64 MiB line, file | 67,108,864 | 24.5302 | 22.4440 | 22.9859 | 1.10× |

Each sample includes launching a fresh process and capturing standard output and error. For a review, one JSON array on stdin holds both drafts. `oneclick review --keep-flagged` writes the chosen draft. The two input methods differ only in how stdin is supplied. The regular file is staged once and rewound before timing. The 64 MiB case uses `--check unique-lines` with no output. The runner validates status, exact bytes and empty stderr outside the timer.

Running `join-lines` on the list with mixed digits took longer in all five rounds with each input method. It preserves each item on its own line and removes the final newline. The median rose from 12.63 to 12.93 ms through a pipe and from 10.31 to 10.57 ms with file input.

表中“文件”指从普通文件重定向标准输入。两种输入方式都包含启动进程和收集输出，未测 `review --files` 打开两份文本文件或生成 HTML 的耗时。两版交替先后运行。每组还会单独检查 `--check` 的退出状态。64 MiB 用例读一行后检查是否会改变，只返回状态码。用 `join-lines` 处理混合数字编号列表时，保留条目间的换行，只去掉末尾的换行。两种输入方式都连续五轮稍慢。管道中位数从 12.63 增至 12.93 毫秒，文件重定向从 10.31 增至 10.57 毫秒。

### v1.5.0 Text and JSON · 文字与 JSON

| Library operation | Input bytes | v1.4.0 p50 | v1.5.0 p50 | New p95 | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Deduplicate 500,000 different lines | 4,000,000 | 28.3552 | 21.7117 | 21.8768 | 1.31× |
| Same size, identical 1,000-line block repeated 500 times | 4,000,000 | 11.9431 | 0.0936 | 0.0954 | 127.05× |
| Same lines shuffled within the later blocks | 4,000,000 | 12.3118 | 12.5750 | 12.6388 | 0.98× |
| Repeated heading, different rows sharing 128 bytes | 3,999,888 | 5.1624 | 5.4375 | 5.4567 | 0.95× |
| Join lines with numbered list markers | 1,188,894 | 8.1731 | 3.8681 | 3.9407 | 2.11× |
| Preserve list breaks after markers with an ideographic comma | 840,000 | 10.9037 | 2.8373 | 2.8865 | 3.83× |
| Preserve list breaks with full-width, Chinese and keycap digits together | 585,000 | 7.2753 | 7.6195 | 7.6965 | 0.95× |
| Clean repeated ideographic spaces | 1,600,000 | 11.2864 | 1.7420 | 1.7797 | 6.47× |
| Format one already valid multilingual JSON string | 2,162,690 | 1.8633 | 0.1307 | 0.1350 | 14.12× |
| Format one long field with indentation changes | 2,064,398 | 1.8487 | 1.0740 | 1.1150 | 1.72× |
| Same field already formatted | 2,064,403 | 1.8629 | 0.1755 | 0.1813 | 10.61× |
| Escapes repeated across a JSON string | 1,200,002 | 0.5113 | 0.5147 | 0.5353 | 0.99× |
| Diagnose and select a trailing comma after 1,024 long strings | 1,054,725 | 1.0523 | 0.1910 | 0.1973 | 5.51× |
| Diagnose and select a bad token in multilingual text | 990,006 | 1.2012 | 0.7309 | 0.7497 | 1.64× |
| Only locate that already diagnosed token | 990,006 | 0.003667 | 0.003750 | 0.006208 | 0.98× |

[TextLines](../Sources/OneclickCore/TextLines.swift) can skip runs of identical complete lines after checking the bytes. The **127.05×** case has exactly the same 1,000 numeric lines in exactly the same order in each block. Shuffling the later blocks removes that advantage. With 500,000 distinct lines, the median of the process peaks fell from **28.2 to 24.3 MiB**. These peaks include the process and fixtures. Each run checks the complete output against an expected string.

[JSONFormatter](../Sources/OneclickCore/JSONFormatter.swift) can scan ordinary bytes in groups. A long string benefits more than many escapes. The diagnostic rows distinguish parser time (`_diagnose`), asking for a selection on a known issue (`_locate`) and the full interval (`_total`). They use the same trial. The selection call involves actor scheduling. It is checked against a known UTF-16 range.

50 万行去重的差异来自排列顺序。大幅提速的样本将同样的 1,000 个不同编号按原顺序整块重复了 500 次。后续批次逐批打乱后耗时略增。标题相同、每行只共享一段前缀时也可能变慢。混合数字列表包含 `1２.`、`2三、` 和 `3️⃣)`，需要完整的 Unicode 判断。JSON 的定位单项从已有的错误信息开始，含任务调度。`_total` 从开始诊断一直计到确定选区，未计入编辑后的等待、滚动或绘制。

### v1.5.0 Stream decoding · 流式解码

[11 replay metrics × 5 rounds](benchmarks-v1.5.0-stream.csv) · [Harness](../Scripts/BenchmarkStream.swift) · [Decoder](../Sources/OneclickAI/Service/AI/CompletionStream.swift)

| Local replay | v1.4.0 p50 | v1.5.0 p50 | Old / new | Old peak MiB | New peak MiB |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2,048 structured events | 6.574 | 4.814 | 1.36× | 6.7 | 6.5 |
| 16,384 structured events, no prior preview kept | 45.388 | 37.701 | 1.20× | 15.5 | 16.0 |
| Same events, last preview kept | 85.930 | 37.577 | 2.28× | 16.5 | 16.4 |
| Same events, last two kept | 91.472 | 95.594 | 0.97× | 17.1 | 16.4 |
| 16,384 plain text events, last preview kept | 76.593 | 30.790 | 2.48× | 14.2 | 13.5 |
| 256 plain updates of 8 KiB each | 6.473 | 5.840 | 1.11× | 120.8 | 22.0 |

The production decoder receives prebuilt `data:` lines, followed by `data: [DONE]`. The table uses a simulated interval of 40 ms. The two burst cases in the CSV use 5 ms. The decoder waits at least 33 ms of simulated time between previews. Replays run without sleeping. Each fixture gets a fresh process in each round. The CSV counts the UTF-8 bytes of the input lines including the final marker and excluding line breaks. Before timing we check every published preview. After each replay we check the number of frames, total preview bytes and exact final text and raw response.

Small updates can reuse a buffer after the previous preview is released. Holding two older previews can still force a full copy. In that case p50 rose from 91.47 to 95.59 ms, while p95 fell from 105.17 to 100.81 ms. Memory is the median of the process peaks across five rounds, including fixture creation, the validation pass, warmups and replays.

表中各项模拟的事件间隔为 40 毫秒。CSV 还收录了两组间隔 5 毫秒的突发输入。解码器按至少 33 毫秒的间隔合并预览，回放时无需实际等待。计时包含本地解码与生成预览。长回复保留一份旧预览时可复用另一块空间，同时保留两份时仍可能触发复制。大块回复用例的进程峰值内存从 120.8 降至 22.0 MiB，包括准备样例、逐帧校验和整轮回放。应用整体内存、服务端生成、传输和界面绘制需另测。

### v1.5.0 Reproduce · 复现

We compared [v1.4.0](https://github.com/linw-dev/OneclickAI/tree/v1.4.0) with [93541dc](https://github.com/linw-dev/OneclickAI/commit/93541dcc8e2ef685c31e16ff81b767cbb8658871) on 26 December 2026. The test machine was one 12-core Apple M6 Mac with 16 GiB of memory running macOS 27.3.1 and Apple Swift 6.4.4 (arm64). The six suites ran one at a time, with paced synthetic stability replays in the background. The 154 non-UI metrics include multiple measurements of the same inputs. The native tests record individual samples. Other CSVs contain each round’s p50, p95 and selected process peaks.

**Summarize the recorded data.** Run from the project root, including a freshly unpacked release. Only Python 3 is needed. 在项目根目录用 Python 3 即可核对六组记录，不需要 Git 历史、Swift 或 Mac。

```sh
python3 Scripts/benchmark_draft.py --summary docs/draft-preview-v1.5.0.csv
python3 Scripts/benchmark_draft.py --summary docs/draft-import-v1.5.0.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.5.0.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.5.0-cli.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.5.0-cli-file.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.5.0-stream.csv
```

**Measure both revisions.** Use a full clone, Git, Swift 6, Python 3 and Make. The [runner](../Scripts/benchmark_workbench.py) checks the bytes of the baseline files and compiles the same harness against both versions with `swiftc -swift-version 6 -O -whole-module-optimization`. A source copy without the older objects can time only the new code. The CLI comparisons need both release binaries. The shell below keeps old build products in a separate temporary folder.

```sh
git clone https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
git switch --detach v1.5.0
mkdir -p .build
python3 Scripts/benchmark_workbench.py --baseline v1.4.0 --extended --rounds 5 > .build/libraries.csv
python3 Scripts/benchmark_workbench.py --summary .build/libraries.csv
old="$(mktemp -d)"
git archive v1.4.0 | tar -x -C "$old"
make -C "$old" cli
make cli
python3 Scripts/benchmark_workbench.py --cli "$old/Build/bin/oneclick" Build/bin/oneclick --rounds 5 > .build/pipes.csv
python3 Scripts/benchmark_workbench.py --summary .build/pipes.csv
python3 Scripts/benchmark_workbench.py --cli-file "$old/Build/bin/oneclick" Build/bin/oneclick --rounds 5 > .build/files.csv
python3 Scripts/benchmark_workbench.py --summary .build/files.csv
```

**Stay on v1.5.0** for the decoder and editor on macOS. The native tests require a desktop session and Swift Testing. Use the explicit baseline for imports. The short `make benchmark-stream` demonstration uses a separate historical comparison.

```sh
python3 Scripts/benchmark_workbench.py --stream --rounds 5 > .build/stream.csv
python3 Scripts/benchmark_workbench.py --summary .build/stream.csv
python3 Scripts/benchmark_draft.py --preview --baseline v1.4.0 > .build/preview.csv
python3 Scripts/benchmark_draft.py --summary .build/preview.csv
python3 Scripts/benchmark_draft.py --baseline v1.4.0 > .build/import.csv
python3 Scripts/benchmark_draft.py --summary .build/import.csv
```

- The library and decoder suites run the old revision first in rounds 1, 3 and 5 and the new one first in rounds 2 and 4. Two very short operations, `clean_short` and `json_object_short`, time batches of 1,024 calls and use the mean per call as one sample. CLI trials alternate which process starts first.
- The [native runner](https://github.com/linw-dev/OneclickAI/blob/v1.5.0/Scripts/benchmark_draft.py) takes committed Git trees, builds them in Release with the same benchmark source and warms each once. The measured batches run in old, new, new, old order. Each batch discards one warmup per case and records nine samples. Every case has 18 samples per revision.

对照环境为一台 12 核 Apple M6、16 GiB 内存的 Mac。六组测试串行执行，后台有合成草稿持续回放。请使用完整 Git 历史和两个版本的命令行程序复测。前四份非界面测试数据合计 154 项指标，部分来自同一批输入。两项极短操作每次取连续调用 1,024 次的平均值。解码与原生界面需在 Mac 上测量，原生测试按旧、新、新、旧四批执行。每批每项先预热一次，再记九次。

### v1.5.0 Stability checks · 持续回放

```sh
make check-replays
make exercise-text EXERCISE_SECONDS=43260
make exercise-review EXERCISE_SECONDS=43260
```

The quick check runs 210 cases per library. Each optional long command runs for 12 hours and a minute. Use separate terminals to run them together. [Text](../Scripts/ExerciseText.swift) checks transformations, malformed JSON and cancellation inside the tools. [Review](../Scripts/ExerciseReview.swift) verifies mixed decisions, offsets, cancelled comparisons and the maximum supported draft size. A final `PASS` reports elapsed seconds and counts. Both use synthetic text in a single process per library.

快速回放每个库各 210 组。两条可选长测各运行 12 小时 1 分钟，可在两个终端同时执行。脚本只使用合成文字，不接触用户文档、模型或系统剪贴板。

</details>

<details>
<summary><strong>v1.4.0 measurements · 2026-12-25 历史数据</strong></summary>

**What happens when you change one letter in a long JSON value?** On a 256 KiB sample, a change near the end took **116 ms** to reach the first layout of the visible result in v1.4.0, down from **445 ms**. Changing a letter near the start took **435 ms**. Both include the normal 80 ms wait after editing.

**在 256 KiB 的单行 JSON 里改一个字母。** 结果停在顶部且没有选区时，改末段可复用已有排版，从更新输入到结果首屏排版的中位数降至 **116 毫秒**。若在旧结果选了文字，同样的改动仍需约 **434 毫秒**。下面分别列出界面和离线库的测量方法。

[288 preview samples](draft-preview-v1.4.0.csv) · [37 library metrics × 5 rounds](benchmarks-v1.4.0.csv) · [Older baselines](#additional-baselines-for-v140--其他基线) · [Reproduce v1.4.0](#reproduce-v140--复现)

### JSON preview · JSON 预览

| One letter changed | Input | v1.3.1 p50 (ms) | v1.4.0 p50 (ms) | Old / new | Reused in v1.4.0 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Near the start | 64 KiB | 136.418 | 138.074 | 0.99× | 0/18 |
| Middle | 64 KiB | 137.722 | 138.174 | 1.00× | 0/18 |
| Near the end | 64 KiB | 140.179 | 110.399 | 1.27× | 18/18 |
| Near the end, text selected in old result | 64 KiB | 139.017 | 135.341 | 1.03× | 0/18 |
| Near the start | 256 KiB | 442.325 | 434.770 | 1.02× | 0/18 |
| Middle | 256 KiB | 443.217 | 434.336 | 1.02× | 0/18 |
| Near the end | 256 KiB | 445.222 | 115.993 | 3.84× | 18/18 |
| Near the end, text selected in old result | 256 KiB | 444.957 | 433.510 | 1.03× | 0/18 |

The [test](https://github.com/linw-dev/OneclickAI/blob/v1.4.0/Tests/OneclickAITests/NativePreviewBenchmarkTests.swift) mounts the output pane in a hidden 566 × 320 pt window. The single-line JSON contains Chinese, emoji, accented Latin letters and combining marks. We alternate A and B at the same position. The last case for each size starts with seven UTF-16 units selected near the top of the old result.

The clock starts at `WorkbenchModel.edit` with the next input already constructed. It includes the 80 ms wait, formatting, SwiftUI updates, polling and TextKit layout of the visible output. It excludes input editing, drawing, network and model work. We check that the old result disappears during the wait, the new output matches byte for byte, and selection and scrolling reset. The test records whether the same text view returned.

[JSONPreviewPane](https://github.com/linw-dev/OneclickAI/blob/v1.4.0/Sources/OneclickAI/View/Workbench/JSONPreviewPane.swift) can keep one detached, read-only result of at most 512 KiB. It rechecks selection, scroll position, focus and layout before applying a small change near the end. If the checks fail or the new text and attributes differ from a fresh document, it uses the fresh view. These timings depend on the shape of the text and on how much AppKit already laid out.

每份输入包含中英文、表情和组合重音。程序交替替换同一位置的 A 和 B。计时从传入预先构造的整份新输入开始，包含等待、格式化、视图更新、轮询和可见区域排版，不含敲键、绘制、模型或网络。每次核对等待中旧稿已移除、新结果字节相同，且选区和滚动位置已复位。旧结果有选区、已向下滚动或排版不适合复用时，程序会重建视图。

### Comparing drafts · 对比草稿

| Operation | Original bytes | v1.3.1 p50 (ms) | v1.4.0 p50 (ms) | New p95 (ms) | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Two names repeated in parentheses | 61,978 | 4.247542 | 0.025542 | 0.029584 | 167.16× |
| Time, budget and link far apart | 62,035 | 0.029459 | 0.030209 | 0.035042 | 0.98× |
| Time, budget and link together | 142 | 0.012917 | 0.012959 | 0.015083 | 1.01× |
| 256 scattered substitutions | 129,280 | 2.418625 | 2.451541 | 2.463041 | 0.99× |
| Short sentence | 25 | 0.003416 | 0.003750 | 0.005542 | 0.94× |
| Compare **and preview** two times at opposite ends | 57,223 | 0.026291 | 0.026542 | 0.027125 | 0.99× |

In the first row, 1,000 bilingual records separate **Owner** and **Reviewer**. Alex becomes Dana and Sam becomes Jo. Each old name still occurs in parentheses a few characters later. Both versions offer two choices. The [fixture](../Scripts/BenchmarkWorkbench.swift) checks all four possible results outside the timer. The **167.16×** ratio covers `DraftReview.compare` alone on this particular input. Only the last row includes creating the proposed text and UTF-16 ranges. All six run without a window.

[DraftReview](../Sources/OneclickReview/DraftReview.swift) can skip unchanged text between distant substitutions when nearby words constrain where each name can match. An immediately adjacent repeat or a less certain alignment can require a full comparison. Dense edits may still be grouped. Review the full text after mixing decisions on a reordered list.

第一行在 1,000 条中英记录首尾分别把 Alex 改为 Dana、Sam 改为 Jo，原名还在各自旁边的括号里。两版都能独立选择两处改动，计时外逐字节核对四种组合。**167.16 倍限于这一组比较**，相邻重词等情况仍可能需要完整对齐。最后一行还包含预览文本和高亮选区的生成。这些数据均不含界面操作。

The [full CSV](benchmarks-v1.4.0.csv) includes slower cases in other tools too. Detecting and locating the JSON error in 1,600,008 bytes of Chinese text took **2.292 → 2.442 ms**. Deduplicating 500,000 distinct lines took **29.970 → 29.936 ms** with peak resident memory of **28.1 → 28.2 MiB**. 系统负载会影响短操作。请结合各轮原始值，避免把微小差异当作稳定收益。

### Additional baselines for v1.4.0 · 其他基线

<details>
<summary><strong>Changing drafts from v1.3.0 · 从 v1.3.0 升级后的换稿耗时</strong></summary>

| Replace 66,012 UTF-16 units | New units | v1.3.0 p50 (ms) | v1.4.0 p50 (ms) | Old / new |
| --- | ---: | ---: | ---: | ---: |
| Change font, short JSON | 14 | 112.442 | 0.530 | 212.16× |
| Same font, short JSON | 14 | 0.548 | 0.506 | 1.08× |
| Change font, equal length | 66,012 | 224.256 | 106.574 | 2.10× |

This [separate test](https://github.com/linw-dev/OneclickAI/blob/v1.4.0/Tests/OneclickAITests/NativeDraftBenchmarkTests.swift) measures from `openOffline` through the layout of the first character in a hidden input pane. It excludes Service delivery, tool completion and drawing. The font change goes from Agent to JSON without sending a request. Skipping a font update to the outgoing draft **already shipped in v1.3.1**. [108 samples](draft-import-v1.4.0.csv)

这组换稿数据以 **v1.3.0** 为基线。切换字体时省去旧稿重排的优化已在 v1.3.1 发布。计时到新稿首字符排版完成，与本次末段编辑的结果区测试分开计算。

</details>

<details>
<summary><strong>Library comparisons with v1.3.0 and v1.2.0 · 离线库历史对照</strong></summary>

| Operation | Baseline | Old p50 (ms) | v1.4.0 p50 (ms) | Old / new | Choices |
| --- | --- | ---: | ---: | ---: | ---: |
| Two names repeated in parentheses | v1.3.0 | 4.237500 | 0.025458 | 166.56× | 2 → 2 |
| Compare and preview two times | v1.3.0 | 3.510541 | 0.026666 | 131.21× | 2 → 2 |
| Time, budget and link far apart | v1.3.0 | 4.258083 | 0.030208 | 141.09× | 3 → 3 |
| 256 scattered substitutions | v1.3.0 | 2.358375 | 2.444333 | 0.96× | 256 → 256 |
| Two names repeated in parentheses | v1.2.0 | 5.960875 | 0.025542 | 233.35× | 1 → 2 |
| Compare and preview two times | v1.2.0 | 5.941416 | 0.026750 | 221.72× | 1 → 2 |
| Time, budget and link far apart | v1.2.0 | 5.947958 | 0.030458 | 195.36× | 1 → 3 |
| 256 scattered substitutions | v1.2.0 | 13.373292 | 2.450583 | 5.42× | 1 → 256 |

Each baseline was timed separately. [v1.3.0](benchmarks-v1.4.0-vs-1.3.0.csv) and [v1.2.0](benchmarks-v1.4.0-vs-1.2.0.csv) each have 37 metrics across five rounds. v1.2.0 treated each of these examples as one choice. 每组重新计时，所以同一新版的耗时略有不同。v1.2.0 将各组示例作为整体取舍，提供的选择数也不同。

</details>

### Reproduce v1.4.0 · 复现

We measured the [library code at 6b2a1aa](https://github.com/linw-dev/OneclickAI/commit/6b2a1aa5e1eb76b483b437c8326942fcd26d3442) and the [native tests at 3b1cce4](https://github.com/linw-dev/OneclickAI/commit/3b1cce4802acd59378aba8bc24eed3953b16c067) on 25 December 2026. One Apple M6 Mac with 16 GiB RAM ran macOS 27.3.1 and Apple Swift 6.4.4. Synthetic stability tests were running in the background.

**Read the published CSV files.** Run Python 3 from a checkout or the unpacked source ZIP. These summaries need no Swift build or Git history. 源码 ZIP 解压后即可用 Python 3 重新汇总。

```sh
python3 Scripts/benchmark_draft.py --summary docs/draft-preview-v1.4.0.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.4.0.csv
python3 Scripts/benchmark_draft.py --summary docs/draft-import-v1.4.0.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.4.0-vs-1.3.0.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.4.0-vs-1.2.0.csv
```

**Measure again.** Use Swift 6 and a full clone. The library runner verifies local baseline files, then compiles both versions with `swiftc -swift-version 6 -O -whole-module-optimization`. Without the earlier commit it can only time the current code. Both native comparisons require macOS, Swift Testing and the pinned Git history. They read **committed HEAD**.

```sh
git clone https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
git switch --detach v1.4.0
mkdir -p .build
python3 Scripts/benchmark_workbench.py --baseline v1.3.1 --rounds 5 --extended > .build/libraries.csv
python3 Scripts/benchmark_workbench.py --summary .build/libraries.csv
```

Run the native tests on macOS from that historical checkout. 原生测试请在 Mac 上使用上一步检出的旧版代码。

```sh
make benchmark-preview > .build/preview.csv
python3 Scripts/benchmark_draft.py --summary .build/preview.csv
make benchmark-draft > .build/import.csv
python3 Scripts/benchmark_draft.py --summary .build/import.csv
```

- **[Native panes](https://github.com/linw-dev/OneclickAI/blob/v1.4.0/Scripts/benchmark_draft.py).** The runner builds both revisions in Release, gives each the same test source, runs once for warmup, then measures in old, new, new, old order. Each batch discards one warmup per case and records nine samples. Each ratio divides two medians of 18 samples.
- **[Libraries](../Scripts/benchmark_workbench.py).** Use `--extended` to include the repeated names. Each of five rounds discards three warmups per metric and sorts 21 times. The 11th is p50 and the 20th is p95. The versions run in reverse order in rounds 2 and 4. Each column shows its own median. For example, the median of five paired ratios for the two names is 167.16×, while dividing the two median times gives 166.30×. A value below 1 means the newer version took longer. Use `--baseline v1.3.0` or `--baseline v1.2.0` for earlier releases.

本次使用一台 16 GiB 内存的 Apple M6 Mac，后台另有合成稿件回放。请用完整 Git 历史复测。原生编辑器按旧、新、新、旧分四批，每批每项预热一次，再测九次。两批合并后，用旧版 18 次的中位数除以新版 18 次的中位数。库测试每轮预热三次再测 21 次，取排序后第 11 个和第 20 个值为 p50 和 p95。耗时比先按同轮 p50 相除，再取五轮中位数。小于 1 表示新版更慢。

</details>

<details>
<summary><strong>v1.3.1 measurements · 2026-12-25 历史数据</strong></summary>

**What changed in v1.3.1?** When importing a short JSON draft required a font switch, the editor reached first-character layout in **0.560 ms**, down from **112.716 ms**. With the font unchanged, the times were **0.536 and 0.513 ms**. Replacing the long draft with another just as long still took **113 ms**.

**v1.3.1 的收益取决于稿件。** 在 1,200 条中英记录首尾各改一次时间，对比并生成预览的五轮配对耗时比为 **134.94 倍**。只改开头时多用约 **1 微秒**。下表分别计量原生编辑器和离线算法，整窗绘制、跨应用操作、网络与模型耗时另计。

[108 editor samples](draft-import-v1.3.1.csv) · [37 metrics × 5 rounds vs v1.3.0](benchmarks-v1.3.1.csv) · [同轮数对照 v1.2.0](benchmarks-v1.3.1-vs-1.2.0.csv)

### Native draft import · 原生编辑器换稿

| Import into JSON mode | New UTF-16 units | v1.3.0 p50 (ms) | v1.3.1 p50 (ms) | Old / new |
| --- | ---: | ---: | ---: | ---: |
| Change font, short replacement | 14 | 112.716 | 0.560 | 201.38× |
| Same font, short replacement | 14 | 0.536 | 0.513 | 1.05× |
| Change font, equal length | 66,012 | 225.673 | 112.917 | 2.00× |

The old draft is a single JSON line with Latin text, Chinese and emoji. We select a word past its midpoint and scroll it into view. A large font-changing replacement used to restyle the outgoing text. [NativeTextPane](https://github.com/linw-dev/OneclickAI/blob/v1.3.1/Sources/OneclickAI/View/Workbench/NativeTextPane.swift) now applies the font to incoming text when replacing an editable draft of at least 32 KiB outside input method composition.

The [test](https://github.com/linw-dev/OneclickAI/blob/v1.3.1/Tests/OneclickAITests/NativeDraftBenchmarkTests.swift) mounts the real SwiftUI input pane in a hidden 491 × 326 pt window. It times `WorkbenchModel.openOffline`, SwiftUI delivery and layout of the first character. It then checks the exact text, font, selection, scroll position, editor identity and availability of Undo. Timing excludes Service delivery, tool completion and drawing.

The [runner](https://github.com/linw-dev/OneclickAI/blob/v1.3.1/Scripts/benchmark_draft.py) builds both revisions in Release with the same test file, warms each up, then alternates in **old, new, new, old** order. Each batch discards one warmup per case and records nine samples. Ratios divide the pooled medians of 18 samples per revision. These tests use the selected JSON tool. A font switch starts in Agent mode without submitting a request.

原稿是含中英文和表情的单行 JSON，长 66,012 个 UTF-16 代码单元。短稿为 `{"copy":"new"}`。隐藏窗口先滚动到原稿中部的选区，再计时到新稿首字符完成排版。需要换字体时，编辑器省去了重排旧稿的开销。四批按旧、新、新、旧运行，每批每项预热一次、测九次。此处倍数为每版 18 次测量的中位数之比。等长替换仍要排版新稿，长单行开头的编辑也可能明显较慢。

### Draft review · 草稿审阅

**Comparison with preview.** The same sentence changes from 15:00 to 16:00 in four positions around 1,200 bilingual notes. These rows include the proposed text and all UTF-16 highlight ranges. Each time change stays individually selectable in both versions.

| Operation | Bytes | v1.3.0 p50 (ms) | v1.3.1 p50 (ms) | New p95 (ms) | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Time before the notes | 57,196 | 0.0030 | 0.0042 | 0.0047 | 0.72× |
| Time in the middle | 57,196 | 0.0169 | 0.0101 | 0.0104 | 1.67× |
| Time after the notes | 57,196 | 0.0310 | 0.0166 | 0.0177 | 1.87× |
| Time before and after the notes | 57,223 | 3.3453 | 0.0250 | 0.0301 | 134.94× |

**Comparison alone.** Changing the time, budget and link gives three choices in both versions. Putting 500 unchanged rows between each pair of changes makes it possible to skip most of the document. Repeating the names near their edits makes the alignment ambiguous and takes the slower path.

| Operation | Bytes | v1.3.0 p50 (ms) | v1.3.1 p50 (ms) | New p95 (ms) | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Time, budget and link together | 142 | 0.0081 | 0.0130 | 0.0157 | 0.62× |
| Same changes with 1,000 rows in between | 62,035 | 4.0859 | 0.0283 | 0.0319 | 144.00× |
| Names with nearby repetitions | 61,978 | 4.0805 | 4.1041 | 4.2464 | 1.00× |
| 256 scattered substitutions | 129,280 | 2.3163 | 2.3979 | 2.4619 | 0.97× |
| Two substitutions around 40,000 identical Han characters | 120,006 | 4.1720 | 0.0483 | 0.0540 | 85.64× |
| Short sentence | 25 | 0.0024 | 0.0034 | 0.0050 | 0.73× |

[ReviewRegion](../Sources/OneclickReview/ReviewRegion.swift) looks for two to eight distant changes when at least 4 KiB remain on both sides after matching edges. [DraftReview](../Sources/OneclickReview/DraftReview.swift) checks token boundaries, nearby matches and shared whitespace. When those checks fail it runs the usual alignment. Dense edits can still be grouped. The limits are 128 KiB per side and 256 choices.

第一张表含比较、提议稿和 UTF-16 高亮选区，第二张表只计比较。长稿中的少量独立替换可以跳过连续的相同内容。名字在附近重复、改动很密或边界难以确认时，要做更完整的比较。数值和链接的分组更细致，但 142 字节的短稿多用了约 5 微秒。仍要核对整组文字和调序后的成稿。

### Offline tools · 本地工具

| Operation | Bytes | v1.3.0 p50 (ms) | v1.3.1 p50 (ms) | New p95 (ms) | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Clean spacing, already clean Chinese | 1,480,000 | 3.4643 | 0.8344 | 0.8792 | 4.11× |
| Clean spacing and deduplicate | 1,360,000 | 6.7024 | 4.9676 | 5.0692 | 1.36× |
| Join wrapped Chinese lines | 1,500,000 | 5.8625 | 3.8835 | 3.9636 | 1.48× |
| Join wrapped bilingual text | 2,120,000 | 8.9041 | 6.7417 | 6.9372 | 1.30× |
| Deduplicate 500,000 distinct lines | 4,000,000 | 29.4679 | 28.9880 | 29.8491 | 1.02× |
| Deduplicate 500,000 lines with 1,000 distinct values | 4,000,000 | 12.9160 | 12.3592 | 12.5942 | 1.04× |
| Diagnose a trailing JSON comma and locate it | 1,600,005 | 3.5185 | 3.5289 | 3.6424 | 0.97× |
| Diagnose and locate a JSON error in mixed scripts | 990,006 | 1.2069 | 1.2523 | 1.2743 | 0.98× |

The [spacing pass](../Sources/OneclickCore/TextLines.swift) reuses an already clean input. For each deduplication case the harness starts a fresh process. Median peak resident memory was **28.1 → 28.2 MiB** for distinct lines and **7.9 → 7.9 MiB** with repeated lines. The JSON totals include detection and selection. The CSV splits those stages so you can also check the cost of locating a known issue.

“整理空格”会复用已经规范的输入。去重按独立进程统计峰值常驻内存，这次与 v1.3.0 相近。JSON 表中耗时包含诊断问题和定位选区。CSV 还分别记录了两步耗时。

<details>
<summary><strong>Upgrading from v1.2.0 · 从 v1.2.0 升级</strong></summary>

| Operation | Bytes | v1.2.0 p50 (ms) | v1.3.1 p50 (ms) | New p95 (ms) | Old / new |
| --- | ---: | ---: | ---: | ---: | ---: |
| Compare and preview one time at the end | 57,196 | 6.0558 | 0.0184 | 0.0331 | 340.99× |
| Compare and preview times at both ends | 57,223 | 5.8893 | 0.0268 | 0.0426 | 219.61× |
| Compare a time, a budget and a link far apart | 62,035 | 6.3816 | 0.0299 | 0.0328 | 201.82× |
| Compare 256 scattered substitutions | 129,280 | 13.2321 | 2.4326 | 2.4843 | 5.44× |
| Join bilingual lines | 2,120,000 | 47.3819 | 6.8589 | 6.9028 | 6.91× |
| Diagnose and locate a trailing JSON comma | 1,600,005 | 70.5287 | 3.5411 | 3.8192 | 19.92× |
| Deduplicate 500,000 distinct lines | 4,000,000 | 72.1193 | 30.1720 | 32.5793 | 2.39× |

This is a separate five-round run. In these fixtures v1.2.0 grouped the two distant times, three distant fields and 256 scattered edits into one choice per draft. v1.3.1 offers 2, 3 and 256 choices respectively. The 500,000 distinct lines used **79.9 → 28.2 MiB** of peak resident memory. Most of the memory and JSON gains were already present in v1.3.0.

以上是与 v1.2.0 单独进行的五轮对照。新版测量值会与前几张表略有差异。首尾时刻、分散的三个字段和 256 处分散替换从各一处整体选择变成 2、3 和 256 处独立选择。去重内存与 JSON 定位的主要改进在 v1.3.0 已经实现。

</details>

### Reproduce · 复现

On 25 December 2026 we measured [7e98cf3](https://github.com/linw-dev/OneclickAI/commit/7e98cf3e355f33ba814e9c71cb2794b6f8874e6e) against [v1.3.0](https://github.com/linw-dev/OneclickAI/tree/v1.3.0) and [v1.2.0](https://github.com/linw-dev/OneclickAI/tree/v1.2.0). One Apple M6 Mac with 16 GiB RAM ran macOS 27.3.1 and Apple Swift 6.4.4. Synthetic stability replays ran in the background. Short timings are especially sensitive to other work on the machine.

With Python 3, run these in the source ZIP or in a checkout to summarize the published data without compiling anything.

```sh
python3 Scripts/benchmark_draft.py --summary docs/draft-import-v1.3.1.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.3.1.csv
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.3.1-vs-1.2.0.csv
```

Use a full Git clone and Swift 6 to time the comparisons again. The [command-line runner](../Scripts/benchmark_workbench.py) checks the SHA-256 of local baseline files and compiles both versions with `swiftc -swift-version 6 -O -whole-module-optimization`. If history is missing, it measures only the current sources. The native comparison needs macOS and both Git snapshots. It reads **committed HEAD**.

```sh
git clone https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
git switch --detach v1.3.1
mkdir -p .build
for version in v1.3.0 v1.2.0; do
  python3 Scripts/benchmark_workbench.py --baseline "$version" --rounds 5 --extended > ".build/$version.csv"
  python3 Scripts/benchmark_workbench.py --summary ".build/$version.csv"
done
```

Run the native tests on macOS from that historical checkout. 原生测试请在 Mac 上使用上一步检出的旧版代码。

```sh
make benchmark-draft > .build/draft.csv
python3 Scripts/benchmark_draft.py --summary .build/draft.csv
```

For the [library and JSON fixtures](../Scripts/BenchmarkWorkbench.swift), each round discards three warmups and sorts 21 timings. The 11th is p50 and the 20th is p95. Version order reverses on alternate rounds. We take the median of each statistic over five rounds. The ratio is the median of five per-round p50 ratios, so the displayed times can give a different quotient. A ratio below 1 means the new version took longer. Input construction, compilation, startup and correctness checks are outside these samples. Comparison trials check the bytes of both complete drafts and the ranges of their edits.

下载源码 ZIP 可直接用 Python 3 汇总。完整克隆仓库后可复测两版。库和 JSON 的每项测试各跑五轮，第二、四轮反转版本顺序。每轮预热 3 次，再测 21 次，取第 11 和第 20 个有序样本作为 p50 和 p95。耗时和逐轮耗时比分别取中位数。旧版耗时除以新版耗时小于 1 表示新版更慢。原生编辑器的独立计时方法见第一节。

</details>

<details>
<summary><strong>v1.3.0 measurements · 2026-12-24 历史数据</strong></summary>

Change **15:00** to **16:00** at the end of 1,200 bilingual notes. Comparing the drafts and preparing the proposed text and selection ranges took **5.835 ms in v1.2.0 and 0.031 ms in v1.3.0** on one Mac. Change the time at **both ends** and the same operation took **5.688 ms and 3.364 ms**. The second case benefits much less because the comparison still spans the entire document.

在 1,200 条中英混排记录末尾改动一次时间，比较并生成预览的三轮加速比中位数为 **187.97 倍**。首尾都改时为 **1.70 倍**。两者都计入提议稿和 UTF-16 选区的生成。窗口布局、界面绘制、模型推理和网络等待另计。

[32 measurements × 3 rounds · 原始 CSV](benchmarks-v1.3.0.csv) · [Fixtures and assertions](../Scripts/BenchmarkWorkbench.swift) · [Runner and summary](../Scripts/benchmark_workbench.py) · [TextKit, streams and other results](benchmarks-v1.3.0.txt)

### Reproduce · 复现

Use a full checkout with Swift 6, Python 3 and Make. The summary works directly from the published CSV. It also reports selectable edit counts and median peak memory when available. The comparison needs the local [v1.2.0 commit](https://github.com/linw-dev/OneclickAI/tree/020e02555bf82844eb2ab2e84cf58f5b43796b0c). A ZIP or shallow clone without that history measures the checked-out code only.

```sh
git clone https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
git switch --detach v1.3.0
python3 Scripts/benchmark_workbench.py --summary docs/benchmarks-v1.3.0.csv
mkdir -p .build
make benchmark-workbench > .build/workbench.csv
python3 Scripts/benchmark_workbench.py --summary .build/workbench.csv
```

Measured on 24 December 2026 with Apple Silicon (arm64), macOS 27.3.1 and Apple Swift 6.4.4. Synthetic stability replays were running in the background. The script checks the SHA-256 of the original source files, then compiles both versions with `swiftc -swift-version 6 -O -whole-module-optimization`. Compilation, process startup, preparing input and checking results are outside the timed sections.

Each round warms up three times per case and sorts 21 timings. The 11th is p50 and the 20th is p95. The middle round reverses version order. Tables show the median of each statistic over three rounds. Ratios are the median of the three **paired** p50 ratios, so dividing rounded columns can give a different answer. Very short operations are sensitive to scheduling. Hardware, versions and text shape all affect the results.

完整克隆可以复测新旧两版。源码 ZIP 仍可直接汇总已发布的原始数据。两版使用相同编译参数，三轮里第二轮交换运行顺序。每轮预热 3 次，再取 21 次的中位数及第 20 个有序样本作为 p95。表中各列独立取三轮中位数，倍数先在每一轮相除再取中位数。

### Draft review · 草稿审阅

| Change | Original bytes | v1.2.0 p50 (ms) | v1.3.0 p50 (ms) | v1.3.0 p95 (ms) | Ratio |
| --- | ---: | ---: | ---: | ---: | ---: |
| Time at the beginning | 57,196 | 5.248 | 0.0031 | 0.0032 | 1,702.16× |
| Time in the middle | 57,196 | 5.587 | 0.0169 | 0.0179 | 330.32× |
| Time at the end | 57,196 | 5.835 | 0.0310 | 0.0323 | 187.97× |
| Times at both ends | 57,223 | 5.688 | 3.3644 | 3.3751 | 1.70× |
| One time at the end of a repeated bilingual draft | 117,515 | 10.269 | 0.0555 | 0.0566 | 187.45× |

These are the `_preview` rows. Both versions start every trial with separately decoded strings and measure through the first `preview(rejecting: [])`. The four sets of notes include varying record numbers, subjects, statuses and times, plus emoji and CRLF. The last fixture repeats the same two lines. Every run reassembles both drafts by accepting and rejecting all edits and checks the bytes and each UTF-16 range.

[ReviewRegion](../Sources/OneclickReview/ReviewRegion.swift) checks matching bytes before tokenization. It leaves whole whitespace runs and checks grapheme boundaries. [DraftReview](../Sources/OneclickReview/DraftReview.swift) can reuse an intact draft, count the UTF-16 units once and assemble new text for mixed choices. The UI skips identical drafts. The separate `review_equal_copy` library case in the CSV compares two independent buffers with identical bytes.

| Comparison without preview | Bytes | v1.2.0 → v1.3.0 (ms) | Selectable changes |
| --- | ---: | ---: | ---: |
| Short sentence | 25 | 0.0043 → 0.0024 | 3 → 3 |
| 256 separated word replacements | 129,280 | 12.516 → 2.377 | 1 → 256 |
| Two edits around 40,000 Chinese characters | 120,006 | 6.508 → 4.075 | 1 → 2 |

For the two time changes at opposite ends, v1.2.0 offered one combined choice. In v1.3.0, each time can be kept independently. v1.3.0 uses a bounded search to keep sparse edits independent. Dense or expensive comparisons can still combine several edits into one decision. Both versions limit drafts to 128 KiB per side and at most 256 choices.

首尾有长段相同内容时，可以跳过大部分分词。相同内容不足、边界不明确或修改分布很广时，需要处理更多文字。首尾改时间的样本在旧版只有一次整体选择，新版可分别决定两处。另一个分散替换的样本里，可独立选择的改动从 1 处增加到 256 处。每次测量后都检查两份原稿的字节和每处选区。下方 JSON 与离线工具表也以 v1.2.0 为基线。

### JSON diagnostics · JSON 报错定位

| Detect an issue and compute the selection | Bytes | v1.2.0 p50 (ms) | v1.3.0 p50 (ms) | Ratio |
| --- | ---: | ---: | ---: | ---: |
| Short array | 6 | 0.0092 | 0.0116 | 1.00× |
| ASCII array with a trailing comma | 1,600,005 | 65.710 | 3.497 | 18.82× |
| Chinese array with a trailing comma | 1,600,008 | 42.155 | 2.271 | 18.57× |
| Mixed scripts and emoji with an invalid token | 990,006 | 25.079 | 1.242 | 20.25× |

The `_total` rows cover the [formatter](../Sources/OneclickCore/JSONFormatter.swift) rejecting invalid JSON and the [workbench](https://github.com/linw-dev/OneclickAI/blob/v1.3.0/Sources/OneclickAI/View/Workbench/JSONSelection.swift) resolving the TextKit range. For the ASCII case, locating an **already known** error alone took 54.281 ms → 0.00375 ms. The parser now records byte and UTF-16 offsets, saving a second walk through the draft. The test verifies the reason and exact range. It does not time debounce, scrolling or drawing.

大数组的完整数字包含解析报错和计算选区。单独的定位数据只反映已有诊断时的查找，短输入基本持平。超长单行混排文本仍可能让 macOS 原生编辑器花较长时间排版。

### Offline tools · 离线工具

| Operation | Input bytes | v1.2.0 p50 (ms) | v1.3.0 p50 (ms) | Ratio |
| --- | ---: | ---: | ---: | ---: |
| Join Chinese lines | 1,500,000 | 28.555 | 5.749 | 4.99× |
| Join mixed English and Chinese | 2,120,000 | 46.216 | 8.659 | 5.32× |
| Clean spacing, then deduplicate | 1,360,000 | 11.121 | 6.918 | 1.61× |
| Keep 500,000 distinct numeric lines | 4,000,000 | 55.550 | 29.125 | 1.91× |

The last case runs in a fresh process. Median peak resident memory dropped from **79.9 MiB to 28.2 MiB** including the process, input, output and trials. The [line index](../Sources/OneclickCore/TextLines.swift) keeps compact offsets, checks bytes and falls back to character comparison when necessary. Each transform checks the exact expected output after timing.

Only the `stress_marks` rows use lines consisting of a single combining accent. Joining 3,200 such lines after one Chinese character took 551.568 ms → 0.229 ms. They extend the same grapheme, exposing repeated scans of an unusually long character. The ordinary line-joining fixtures above are the better guide for prose.

去重样本含 50 万个不同的数字行。峰值常驻内存包含整个独立进程。另有两组压力输入连续拼接组合重音，专门检查一个字符不断变长的情况。日常文本请参考表内中英文段落。

### Native editing and streaming · 原生编辑与流式响应

Run these on macOS from the same checkout. The [raw output](benchmarks-v1.3.0.txt) contains three rounds.

```sh
make benchmark-text benchmark-stream benchmark
```

The [app benchmarks](https://github.com/linw-dev/OneclickAI/blob/v1.3.0/Tests/OneclickAITests/BenchmarkTests.swift) compare update strategies in the **same v1.3.0 Release build**. These detached editor measurements exclude window drawing and scrolling.

| Mixed text | Reference | Time (ms) | Alternative | Time (ms) |
| --- | --- | ---: | --- | ---: |
| Capture and refresh 768,000 bytes | Direct TextKit string | 27.430 | Bulk snapshot | 0.598 |
| Update 118,528 bytes with 64 edits | Redraw all | 17.461 | Update one choice | 0.354 |

**Long single lines still take time to lay out.** In a separate hidden-window check, editing a 262,142-byte, single-line JSON string containing Chinese, Latin text and emoji took **336.2 ms near the start**, 117.1 ms in the middle and **3.35 ms near the end**. For each position, four processes each warmed up once and replaced a selection eight times in a 540 × 320 pt editor. The medians include native editing, refreshing and two offscreen renders per edit.

[NativeTextPane](https://github.com/linw-dev/OneclickAI/blob/v1.3.0/Sources/OneclickAI/View/Workbench/NativeTextPane.swift) now checks the edges of each glyph batch for split UTF-16 surrogate pairs. [Regression tests](https://github.com/linw-dev/OneclickAI/blob/v1.3.0/Tests/OneclickAITests/NativeTextPaneLayoutTests.swift) cover loading, editing, undo, redo and appending to a read-only result. This is a display fix. The same hidden-window check before the fix took 330.2 ms near the start and 3.32 ms near the end. Both measurements use development snapshots of v1.3.0. Font and system versions can change the results.

上表对比同一 v1.3.0 构建中的两种更新方式，未计入滚动和窗口绘制。另用隐藏窗口实测约 256 KiB 的单行混排 JSON，每个位置编辑 32 次，计入刷新和离屏绘制。开头、中间和末尾分别约为 336、117 和 3.35 毫秒。分批排版时补全被拆开的 UTF-16 代理对，改善了多段文字、修改和撤销后的表情显示。这项修复在本组测试中略增耗时。

The stream replay and small text fixtures compare against **v1.1.0**. Decoding 2,048 structured previews of a 50 KiB reply took 1,019.764 ms → 7.092 ms. The same plain text took 5.155 ms → 5.180 ms. The replay checks each preview. Most of the structured improvement was already in v1.2.0.

流式解码与小文本基准的对照版本是 v1.1.0。普通文本流略慢，结构化回复的主要提升在 v1.2.0 就已经实现。这里仅计算本机解码，模型与网络等待另计。

</details>

<details>
<summary><strong>v1.2.0 measurements · 历史数据</strong></summary>

For a **50 KiB structured reply split over 2,048 events**, OneclickAI spent **985.63 ms → 6.88 ms** decoding all 2,048 previews, **143.2×** faster than v1.1.0 in this replay. The same reply in plain text took **5.06 ms → 5.02 ms**. The long structured case saved about 979 ms of local work across a simulated 82-second stream. A provider will still take its own time to generate each token.

在同一台 Mac 上回放 50 KiB 的结构化回复，2,048 帧逐字核对通过，本机解码耗时约为上一版的 1/143。普通文本流几乎持平。测量只包括本机解析和结果处理，未计入模型推理、网络等待、界面绘制及跨应用读写。

[Three runs · 三轮原始数据](benchmarks.txt) · [Stream harness](../Scripts/BenchmarkStream.swift) · [Text harness](../Scripts/BenchmarkText.swift) · [App benchmarks](https://github.com/linw-dev/OneclickAI/blob/v1.2.0/Tests/OneclickAITests/BenchmarkTests.swift)

### Reproduce · 复现

Use a full Git clone to compare both releases. A shallow clone or a ZIP without v1.1.0 history runs the current implementation only. No model or real input is needed.

```sh
git clone https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
git switch --detach v1.2.0
make test
for run in 1 2 3
do
  make benchmark-text benchmark-stream
  make benchmark
done
```

Measured on 2026-12-23 with Apple Silicon (arm64), macOS 27.3.1 and Apple Swift 6.4.4. The two shell scripts read [v1.1.0](https://github.com/linw-dev/OneclickAI/tree/9eae36c42994cb1b8c095e22780cf9f88f04535f) directly from Git, check the old source SHA-256 and compile both implementations with `swiftc -O -whole-module-optimization`. Build time and fixture creation are excluded. The Mac was also running a lightweight synthetic editor replay. Raw results retain all three runs, with ephemeral paths and build messages removed.

Each table gives the median of the three medians. The speedup column takes the median of the ratios for each run, before rounding. Hardware, system load, text and language can shift these results. CI checks behavior, with no timing threshold.

请用完整的 Git 历史做新旧版本对比。两份脚本会校验旧版源码哈希，以相同优化参数编译。每轮先计算耗时中位数，表里再取三轮中位数。倍数按每轮原始耗时相除后取中位数。短样本对背景负载更敏感，可在自己的机器上重跑。

### Stream decoder · 流式解码

| Synthetic reply | UTF-8 bytes | Events / previews | v1.1.0 (ms) | v1.2.0 (ms) | Ratio |
| --- | ---: | ---: | ---: | ---: | ---: |
| Short structured | 1,024 | 128 / 128 | 1.235 | 0.263 | 4.5× |
| Multilingual structured | 6,144 | 512 / 512 | 30.895 | 1.244 | 24.8× |
| Long structured | 51,200 | 2,048 / 2,048 | 985.629 | 6.883 | **143.2×** |
| Structured burst | 16,384 | 2,048 / 293 | 33.803 | 3.381 | 10.0× |
| Long plain text | 51,200 | 2,048 / 2,048 | 5.056 | 5.022 | 1.01× |

The old decoder repeatedly scanned the growing JSON string. [StructuredPreview](../Sources/OneclickAI/Service/AI/StructuredPreview.swift) tracks the top-level `transformed_text` field as fragments arrive. It carries partial escapes and Unicode surrogate pairs across fragments. [CompletionStream](../Sources/OneclickAI/Service/AI/CompletionStream.swift) still checks completion and parses the full document before accepting a final result.

- Each event is a prebuilt Chat Completions `data:` line. The event clock advances 40 ms per step, or 5 ms for the burst. No sleeps are timed. Both implementations coalesce presentation updates at 33 ms.
- A validation pass checks the exact UTF-8 of **every** preview and the expected timing of every skip. Each of seven timed replays keeps the previous snapshot alive, decodes events, verifies the final text and checks the preview counts and accumulated byte counts.
- A separate [burst test](https://github.com/linw-dev/OneclickAI/blob/v1.2.0/Tests/OneclickAITests/CompletionTests.swift) submits 10,000 fragments 100 µs apart and checks 31 intermediate updates plus the complete final text.

旧版每次预览都会重新扫描已有 JSON。新版按片段解析顶层字段，保留跨片段转义状态，最终仍会完整校验。基准使用预先生成的事件行，模拟间隔为 40 毫秒，突发样本为 5 毫秒。每轮先验证预览和跳帧，再计时 7 次。

### Offline tools · 离线工具

| Tool | Input → output bytes | v1.1.0 (ms) | v1.2.0 (ms) | Ratio |
| --- | ---: | ---: | ---: | ---: |
| Clean spaces | 448,892 → 268,893 | 13.667 | 2.246 | 6.08× |
| Join lines | 150,000 → 141,998 | 4.635 | 2.280 | 2.03× |
| Deduplicate | 263,349 → 26,334 | 2.915 | 1.210 | 2.39× |
| Format JSON | 305,001 → 555,002 | 5.992 | 0.864 | 6.95× |

The fixtures contain 10,000 mixed-script rows with repeated spaces, CRLF and emoji, 2,000 bilingual paragraphs, 10,000 lines with 1,000 distinct entries, or 5,000 JSON objects with long decimals. Each path warms up once. Every one of the next 21 outputs is checked after timing. `cmp` verifies the two releases' fixture outputs byte for byte. The raw data includes the 20th sorted sample as p95.

四组样本都用新版与旧版逐字节对照。每轮预热后测量 21 次，检查输出一致性。JSON 格式化按词法单元保留重复键、键序、转义写法和数字原文。这里测量内存中的函数，实际命令行还包括进程启动、读取与输出。

### Workbench and history · 工作台与历史

`make benchmark` uses the macOS Release build and serial Swift Testing. Most paths run a warmup, then 11 groups of calls with output checks. Results below are time per call. These compare specific operations implemented in the test suite. They do not time an entire app launch or UI action.

| Operation | Reference | Current |
| --- | ---: | ---: |
| Check a 1,230,000-byte draft prefix in separate buffers | 1,599.22 µs | 19.39 µs |
| Count 30,001 lines including the trailing empty line | 5,650.42 µs | 599.71 µs |
| Read three XPath fields from 66,064 bytes of HTML | 7,218.92 µs | 3,367.25 µs |
| Search 100 long entries for “pending” | 5,755.71 µs | 5,820.21 µs |
| Reuse those IDs on the next redraw | 5,755.71 µs | 2.07 µs |

A **fresh search** takes about the same time, slightly more here. It runs away from the main actor and can be cancelled. Unchanged queries reuse matching IDs for the current history revision. HTML extraction shares a single parse per response. Workbench prefix and line-count rows compare the original Swift operations with [WorkbenchText](https://github.com/linw-dev/OneclickAI/blob/v1.2.0/Sources/OneclickAI/View/Workbench/WorkbenchText.swift).

全新搜索的耗时略有增加。体验改善来自后台执行、支持取消，以及界面重绘时复用命中的记录 ID。重复查询的 2.07 微秒不能代表首次搜索。HTML 只在同一份响应内复用解析结果。

#### Earlier optimizations · 早期优化

The same suite preserves earlier references for the pre-v1.1 history chart and selection preprocessing. With 100 records in the Europe/Amsterdam time zone, a new seven-day snapshot took 5.50 µs against 1,042.32 µs for the original repeated filters. Thirty days took 16.34 µs against 2,630.78 µs. Cache hits were 0.83 and 1.00 µs. [Chart tests](https://github.com/linw-dev/OneclickAI/blob/v1.2.0/Tests/OneclickAITests/HistoryTests.swift) include unsorted timestamps and daylight-saving changes.

For 11,200 Chinese characters the earlier path took 1,073.03 µs. Preparing the Agent input without a language label took 42.02 µs. Including language recognition on a 768-character prefix took 285.83 µs. Mixed-language labels can change. The oversized selection rows in the raw data time rejection at the 12,000-character limit. These earlier improvements were already present in v1.1.0.

历史趋势和选区预处理的旧算法对照用于回归检查，这部分优化在 v1.1.0 中已经存在。超长选区测的是发送前拦截。保留历史或模板需要语言字段时使用前 768 个字符识别，混合语言的判断可能不同。
</details>
