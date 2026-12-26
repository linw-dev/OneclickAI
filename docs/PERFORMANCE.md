# Performance · 性能实测

**What happens when you change one letter in a long JSON value?** On a 256 KiB sample, a change near the end took **116 ms** to reach the first layout of the visible result in v1.4.0, down from **445 ms**. Changing a letter near the start took **435 ms**. Both include the normal 80 ms wait after editing.

**在 256 KiB 的单行 JSON 里改一个字母。** 结果停在顶部且没有选区时，改末段可复用已有排版，从更新输入到结果首屏排版的中位数降至 **116 毫秒**。若在旧结果选了文字，同样的改动仍需约 **434 毫秒**。下面分别列出界面和离线库的测量方法。

[288 preview samples](draft-preview-v1.4.0.csv) · [37 library metrics × 5 rounds](benchmarks-v1.4.0.csv) · [Older baselines](#earlier-versions--跨版本对照) · [Reproduce · 复现](#reproduce--复现)

## JSON preview · JSON 预览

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

The [test](../Tests/OneclickAITests/NativePreviewBenchmarkTests.swift) mounts the output pane in a hidden 566 × 320 pt window. The single-line JSON contains Chinese, emoji, accented Latin letters and combining marks. We alternate A and B at the same position. The last case for each size starts with seven UTF-16 units selected near the top of the old result.

The clock starts at `WorkbenchModel.edit` with the next input already constructed. It includes the 80 ms wait, formatting, SwiftUI updates, polling and TextKit layout of the visible output. It excludes input editing, drawing, network and model work. We check that the old result disappears during the wait, the new output matches byte for byte, and selection and scrolling reset. The test records whether the same text view returned.

[JSONPreviewPane](../Sources/OneclickAI/View/Workbench/JSONPreviewPane.swift) can keep one detached, read-only result of at most 512 KiB. It rechecks selection, scroll position, focus and layout before applying a small change near the end. If the checks fail or the new text and attributes differ from a fresh document, it uses the fresh view. These timings depend on the shape of the text and on how much AppKit already laid out.

每份输入包含中英文、表情和组合重音。程序交替替换同一位置的 A 和 B。计时从传入预先构造的整份新输入开始，包含等待、格式化、视图更新、轮询和可见区域排版，不含敲键、绘制、模型或网络。每次核对等待中旧稿已移除、新结果字节相同，且选区和滚动位置已复位。旧结果有选区、已向下滚动或排版不适合复用时，程序会重建视图。

## Comparing drafts · 对比草稿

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

## Earlier versions · 跨版本对照

<details>
<summary><strong>Changing drafts from v1.3.0 · 从 v1.3.0 升级后的换稿耗时</strong></summary>

| Replace 66,012 UTF-16 units | New units | v1.3.0 p50 (ms) | v1.4.0 p50 (ms) | Old / new |
| --- | ---: | ---: | ---: | ---: |
| Change font, short JSON | 14 | 112.442 | 0.530 | 212.16× |
| Same font, short JSON | 14 | 0.548 | 0.506 | 1.08× |
| Change font, equal length | 66,012 | 224.256 | 106.574 | 2.10× |

This [separate test](../Tests/OneclickAITests/NativeDraftBenchmarkTests.swift) measures from `openOffline` through the layout of the first character in a hidden input pane. It excludes Service delivery, tool completion and drawing. The font change goes from Agent to JSON without sending a request. Skipping a font update to the outgoing draft **already shipped in v1.3.1**. [108 samples](draft-import-v1.4.0.csv)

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

## Reproduce · 复现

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

Continue on macOS for the native tests. 原生测试请在 Mac 上继续。

```sh
make benchmark-preview > .build/preview.csv
python3 Scripts/benchmark_draft.py --summary .build/preview.csv
make benchmark-draft > .build/import.csv
python3 Scripts/benchmark_draft.py --summary .build/import.csv
```

- **[Native panes](../Scripts/benchmark_draft.py).** The runner builds both revisions in Release, gives each the same test source, runs once for warmup, then measures in old, new, new, old order. Each batch discards one warmup per case and records nine samples. Each ratio divides two medians of 18 samples.
- **[Libraries](../Scripts/benchmark_workbench.py).** Use `--extended` to include the repeated names. Each of five rounds discards three warmups per metric and sorts 21 times. The 11th is p50 and the 20th is p95. The versions run in reverse order in rounds 2 and 4. Each column shows its own median. For example, the median of five paired ratios for the two names is 167.16×, while dividing the two median times gives 166.30×. A value below 1 means the newer version took longer. Use `--baseline v1.3.0` or `--baseline v1.2.0` for earlier releases.

本次使用一台 16 GiB 内存的 Apple M6 Mac，后台另有合成稿件回放。请用完整 Git 历史复测。原生编辑器按旧、新、新、旧分四批，每批每项预热一次，再测九次。两批合并后，用旧版 18 次的中位数除以新版 18 次的中位数。库测试每轮预热三次再测 21 次，取排序后第 11 个和第 20 个值为 p50 和 p95。耗时比先按同轮 p50 相除，再取五轮中位数。小于 1 表示新版更慢。

## Stability checks · 持续回放

```sh
make check-replays
make exercise-text EXERCISE_SECONDS=43260
make exercise-review EXERCISE_SECONDS=43260
```

The quick check runs 210 cases per library. Each optional long command runs for 12 hours and a minute. Use separate terminals to run them together. [Text](../Scripts/ExerciseText.swift) checks transformations, malformed JSON and cancellation inside the tools. [Review](../Scripts/ExerciseReview.swift) verifies mixed decisions, offsets, cancelled comparisons and the maximum supported draft size. A final `PASS` reports elapsed seconds and counts. Both use synthetic text in a single process per library.

快速回放每个库各 210 组。两条可选长测各运行 12 小时 1 分钟，可在两个终端同时执行。脚本只使用合成文字，不接触用户文档、模型或系统剪贴板。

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

The old draft is a single JSON line with Latin text, Chinese and emoji. We select a word past its midpoint and scroll it into view. A large font-changing replacement used to restyle the outgoing text. [NativeTextPane](../Sources/OneclickAI/View/Workbench/NativeTextPane.swift) now applies the font to incoming text when replacing an editable draft of at least 32 KiB outside input method composition.

The [test](../Tests/OneclickAITests/NativeDraftBenchmarkTests.swift) mounts the real SwiftUI input pane in a hidden 491 × 326 pt window. It times `WorkbenchModel.openOffline`, SwiftUI delivery and layout of the first character. It then checks the exact text, font, selection, scroll position, editor identity and availability of Undo. Timing excludes Service delivery, tool completion and drawing.

The [runner](../Scripts/benchmark_draft.py) builds both revisions in Release with the same test file, warms each up, then alternates in **old, new, new, old** order. Each batch discards one warmup per case and records nine samples. Ratios divide the pooled medians of 18 samples per revision. These tests use the selected JSON tool. A font switch starts in Agent mode without submitting a request.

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

Continue on macOS for the native tests. 原生测试请在 Mac 上继续。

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

The `_total` rows cover the [formatter](../Sources/OneclickCore/JSONFormatter.swift) rejecting invalid JSON and the [workbench](../Sources/OneclickAI/View/Workbench/JSONSelection.swift) resolving the TextKit range. For the ASCII case, locating an **already known** error alone took 54.281 ms → 0.00375 ms. The parser now records byte and UTF-16 offsets, saving a second walk through the draft. The test verifies the reason and exact range. It does not time debounce, scrolling or drawing.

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

The [app benchmarks](../Tests/OneclickAITests/BenchmarkTests.swift) compare update strategies in the **same v1.3.0 Release build**. These detached editor measurements exclude window drawing and scrolling.

| Mixed text | Reference | Time (ms) | Alternative | Time (ms) |
| --- | --- | ---: | --- | ---: |
| Capture and refresh 768,000 bytes | Direct TextKit string | 27.430 | Bulk snapshot | 0.598 |
| Update 118,528 bytes with 64 edits | Redraw all | 17.461 | Update one choice | 0.354 |

**Long single lines still take time to lay out.** In a separate hidden-window check, editing a 262,142-byte, single-line JSON string containing Chinese, Latin text and emoji took **336.2 ms near the start**, 117.1 ms in the middle and **3.35 ms near the end**. For each position, four processes each warmed up once and replaced a selection eight times in a 540 × 320 pt editor. The medians include native editing, refreshing and two offscreen renders per edit.

[NativeTextPane](../Sources/OneclickAI/View/Workbench/NativeTextPane.swift) now checks the edges of each glyph batch for split UTF-16 surrogate pairs. [Regression tests](../Tests/OneclickAITests/NativeTextPaneLayoutTests.swift) cover loading, editing, undo, redo and appending to a read-only result. This is a display fix. The same hidden-window check before the fix took 330.2 ms near the start and 3.32 ms near the end. Both measurements use development snapshots of v1.3.0. Font and system versions can change the results.

上表对比同一 v1.3.0 构建中的两种更新方式，未计入滚动和窗口绘制。另用隐藏窗口实测约 256 KiB 的单行混排 JSON，每个位置编辑 32 次，计入刷新和离屏绘制。开头、中间和末尾分别约为 336、117 和 3.35 毫秒。分批排版时补全被拆开的 UTF-16 代理对，改善了多段文字、修改和撤销后的表情显示。这项修复在本组测试中略增耗时。

The stream replay and small text fixtures compare against **v1.1.0**. Decoding 2,048 structured previews of a 50 KiB reply took 1,019.764 ms → 7.092 ms. The same plain text took 5.155 ms → 5.180 ms. The replay checks each preview. Most of the structured improvement was already in v1.2.0.

流式解码与小文本基准的对照版本是 v1.1.0。普通文本流略慢，结构化回复的主要提升在 v1.2.0 就已经实现。这里仅计算本机解码，模型与网络等待另计。

</details>

<details>
<summary><strong>v1.2.0 measurements · 历史数据</strong></summary>

For a **50 KiB structured reply split over 2,048 events**, OneclickAI spent **985.63 ms → 6.88 ms** decoding all 2,048 previews, **143.2×** faster than v1.1.0 in this replay. The same reply in plain text took **5.06 ms → 5.02 ms**. The long structured case saved about 979 ms of local work across a simulated 82-second stream. A provider will still take its own time to generate each token.

在同一台 Mac 上回放 50 KiB 的结构化回复，2,048 帧逐字核对通过，本机解码耗时约为上一版的 1/143。普通文本流几乎持平。测量只包括本机解析和结果处理，未计入模型推理、网络等待、界面绘制及跨应用读写。

[Three runs · 三轮原始数据](benchmarks.txt) · [Stream harness](../Scripts/BenchmarkStream.swift) · [Text harness](../Scripts/BenchmarkText.swift) · [App benchmarks](../Tests/OneclickAITests/BenchmarkTests.swift)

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
- A separate [burst test](../Tests/OneclickAITests/CompletionTests.swift) submits 10,000 fragments 100 µs apart and checks 31 intermediate updates plus the complete final text.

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

A **fresh search** takes about the same time, slightly more here. It runs away from the main actor and can be cancelled. Unchanged queries reuse matching IDs for the current history revision. HTML extraction shares a single parse per response. Workbench prefix and line-count rows compare the original Swift operations with [WorkbenchText](../Sources/OneclickAI/View/Workbench/WorkbenchText.swift).

全新搜索的耗时略有增加。体验改善来自后台执行、支持取消，以及界面重绘时复用命中的记录 ID。重复查询的 2.07 微秒不能代表首次搜索。HTML 只在同一份响应内复用解析结果。

#### Earlier optimizations · 早期优化

The same suite preserves earlier references for the pre-v1.1 history chart and selection preprocessing. With 100 records in the Europe/Amsterdam time zone, a new seven-day snapshot took 5.50 µs against 1,042.32 µs for the original repeated filters. Thirty days took 16.34 µs against 2,630.78 µs. Cache hits were 0.83 and 1.00 µs. [Chart tests](../Tests/OneclickAITests/HistoryTests.swift) include unsorted timestamps and daylight-saving changes.

For 11,200 Chinese characters the earlier path took 1,073.03 µs. Preparing the Agent input without a language label took 42.02 µs. Including language recognition on a 768-character prefix took 285.83 µs. Mixed-language labels can change. The oversized selection rows in the raw data time rejection at the 12,000-character limit. These earlier improvements were already present in v1.1.0.

历史趋势和选区预处理的旧算法对照用于回归检查，这部分优化在 v1.1.0 中已经存在。超长选区测的是发送前拦截。保留历史或模板需要语言字段时使用前 768 个字符识别，混合语言的判断可能不同。
</details>
