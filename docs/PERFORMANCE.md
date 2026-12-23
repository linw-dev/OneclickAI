# What got faster · 本机性能实测

For a **50 KiB structured reply split over 2,048 events**, OneclickAI spent **985.63 ms → 6.88 ms** decoding all 2,048 previews, **143.2×** faster than v1.1.0 in this replay. The same reply in plain text took **5.06 ms → 5.02 ms**. The long structured case saved about 979 ms of local work across a simulated 82-second stream. A provider will still take its own time to generate each token.

在同一台 Mac 上回放 50 KiB 的结构化回复，2,048 帧逐字核对通过，本机解码耗时约为上一版的 1/143。普通文本流几乎持平。测量只包括本机解析和结果处理，未计入模型推理、网络等待、界面绘制及跨应用读写。

[Three runs · 三轮原始数据](benchmarks.txt) · [Stream harness](../Scripts/BenchmarkStream.swift) · [Text harness](../Scripts/BenchmarkText.swift) · [App benchmarks](../Tests/OneclickAITests/BenchmarkTests.swift)

## Reproduce · 复现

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

## Stream decoder · 流式解码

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

## Offline tools · 离线工具

| Tool | Input → output bytes | v1.1.0 (ms) | v1.2.0 (ms) | Ratio |
| --- | ---: | ---: | ---: | ---: |
| Clean spaces | 448,892 → 268,893 | 13.667 | 2.246 | 6.08× |
| Join lines | 150,000 → 141,998 | 4.635 | 2.280 | 2.03× |
| Deduplicate | 263,349 → 26,334 | 2.915 | 1.210 | 2.39× |
| Format JSON | 305,001 → 555,002 | 5.992 | 0.864 | 6.95× |

The fixtures contain 10,000 mixed-script rows with repeated spaces, CRLF and emoji, 2,000 bilingual paragraphs, 10,000 lines with 1,000 distinct entries, or 5,000 JSON objects with long decimals. Each path warms up once. Every one of the next 21 outputs is checked after timing. `cmp` verifies the two releases' fixture outputs byte for byte. The raw data includes the 20th sorted sample as p95.

四组样本都用新版与旧版逐字节对照。每轮预热后测量 21 次，检查输出一致性。JSON 格式化按词法单元保留重复键、键序、转义写法和数字原文。这里测量内存中的函数，实际命令行还包括进程启动、读取与输出。

## Workbench and history · 工作台与历史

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

### Earlier optimizations · 早期优化

The same suite preserves earlier references for the pre-v1.1 history chart and selection preprocessing. With 100 records in the Europe/Amsterdam time zone, a new seven-day snapshot took 5.50 µs against 1,042.32 µs for the original repeated filters. Thirty days took 16.34 µs against 2,630.78 µs. Cache hits were 0.83 and 1.00 µs. [Chart tests](../Tests/OneclickAITests/HistoryTests.swift) include unsorted timestamps and daylight-saving changes.

For 11,200 Chinese characters the earlier path took 1,073.03 µs. Preparing the Agent input without a language label took 42.02 µs. Including language recognition on a 768-character prefix took 285.83 µs. Mixed-language labels can change. The oversized selection rows in the raw data time rejection at the 12,000-character limit. These earlier improvements were already present in v1.1.0.

历史趋势和选区预处理的旧算法对照用于回归检查，这部分优化在 v1.1.0 中已经存在。超长选区测的是发送前拦截。保留历史或模板需要语言字段时使用前 768 个字符识别，混合语言的判断可能不同。

## Extended replay · 持续回放

```sh
make exercise-text EXERCISE_SECONDS=21660
```

[ExerciseText.swift](../Scripts/ExerciseText.swift) checks the shared engine over six hours and one minute. It cycles through mixed scripts, five line separators, 4,000-line pastes, a two-step pipeline, valid and malformed JSON, and pre-cancelled tasks. It reports elapsed seconds, edit and cancellation counts, input bytes, peak process RSS and longest observed edit. The app UI, Keychain, network and models are outside this exercise.

持续回放仅运行离线核心。每次编辑后约等 250 毫秒，每五分钟输出累计数据。终端最后的 `PASS` 表示本轮执行完成且所有断言通过。
