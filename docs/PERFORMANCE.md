# Local benchmarks · 本地性能实测

For 100 records, building a fresh history chart snapshot took **5.41 µs for 7 days** and **16.46 µs for 30 days** on the test Mac. The median speedups were **189.7×** and **160.3×**. That saves about **1.02 ms** and **2.62 ms** respectively at the median timings.

在测试机上，100 条记录的七天和 30 天趋势首次汇总分别提速 **189.7 倍**和 **160.3 倍**。按耗时中位数计算，单次节省约 **1.02 毫秒**和 **2.62 毫秒**。本页测量本机数据处理，未计入窗口绘制、跨应用读写、网络往返或模型生成时间。

## Reproduce · 复现

```sh
make test
make benchmark
```

- [Raw timings from three consecutive runs · 三轮原始输出](benchmarks.txt)
- [Benchmark code](../Tests/OneclickAITests/BenchmarkTests.swift) · [Reference chart code](../Tests/OneclickAITests/HistoryTests.swift) · [New chart implementation](../Sources/OneclickAI/Model/HistoryStatistics.swift) · [Selection processing](../Sources/OneclickAI/Service/Accessibility/SelectionPreprocessor.swift)

Recorded on 2026-12-23 with macOS 27.3.1, Apple Silicon arm64 and Apple Swift 6.4.4. The command builds in Release mode and disables Swift Testing parallelism. Test data is synthetic. It needs no real account, history or network connection.

Each path warms up once. A monotonic clock measures 11 groups of calls, including output checks. Each run reports the median of the 11 per-call times. The tables show the median of each column across three runs. Ratios use unrounded per-run times, so they can differ from dividing rounded table entries. There is no timing threshold in CI.

测试环境为 macOS 27.3.1、Apple Silicon arm64、Swift 6.4.4，使用 Release 构建、串行运行和合成数据。每条路径先预热，计时 11 组，取单次平均耗时的中位数。表中每列再取三轮中位数。倍数按各轮未舍入耗时计算。设备、文本、系统语言模型和后台负载都会影响结果。

## History chart · 历史趋势

| Range | Original (µs) | Fresh snapshot (µs) | Cache hit (µs) | Fresh snapshot speedup |
| --- | ---: | ---: | ---: | ---: |
| 7 days | 1,027.08 | 5.41 | 0.83 | 189.7× |
| 30 days | 2,637.78 | 16.46 | 0.99 | 160.3× |

- Both paths use the same 100 records six hours apart, four Agent names, Europe/Amsterdam calendar, fixed time of 2026-12-23 12:00 UTC and daily invocation counts.
- In `5e6ad92`, `StatusBarMenu.trendPoints` repeatedly filtered all records and recalculated the start date for each day. The new calculation builds calendar-day boundaries once and uses binary search to place each record into a bucket. It accumulates totals and Agent rankings in the same pass.
- Each group averages 3 reference calls, 100 fresh calculations or 1,000 cache hits. Every iteration checks the count array. The headline speedups compare fresh calculations with the reference. A fresh calculation starts with warm code and no saved snapshot.
- Recording, deleting or clearing history invalidates the snapshot. Changes of day, calendar or range also force a refresh. Tests check all three metrics, unsorted data, the new year and both daylight-saving transitions.

固定时间、时区和输入，旧算法为每天重新过滤全部记录。新算法先计算日期边界，逐条归入对应日期，同时汇总调用次数、自动写回和各 Agent 的使用次数。每次计时核对计数数组。表中倍数只比较首次汇总，缓存命中单独列出。

## Selection processing · 选区预处理

| Input | Characters | Original (µs) | Agent input (µs) | With language (µs) |
| --- | ---: | ---: | ---: | ---: |
| English | 212 | 873.10 | 0.32 | 851.64 |
| English | 11,359 | 1,173.22 | 0.43 | 851.72 |
| English, over limit | 255,599 | 8,050.25 | 24.03 | 872.24 |
| 中文 | 224 | 230.30 | 0.41 | 218.68 |
| 中文 | 11,200 | 1,083.16 | 42.05 | 289.62 |
| 中文，超长 | 252,000 | 19,690.50 | 451.75 | 694.24 |

The original prose path collapsed whitespace and ran Apple's language recognizer on every selection. The Agent sends the processed text and does not use the language label. The workbench and history-off path now skip recognition. A history entry or a workflow requesting language metadata uses the first 768 characters. Mixed-language documents can produce a different label from whole-document detection.

These repeated English and Chinese sentences contain single spaces so the original and new text match. Each iteration decodes fresh UTF-8 input and checks text, segmentation, normalization and the decision to send or reject. The metadata path also checks the detected language. Each group averages 8 reference calls (1 for oversized input), 500 Agent calls (30 for inputs over 12,000 bytes) or 8 metadata calls. The two oversized rows measure **rejection** at the 12,000-character Agent limit. No network requests are issued.

旧版每次都合并空白并识别语言。工作台与关闭历史的普通 Agent 现在保留段落、代码缩进，省去用不到的识别步骤。保存历史或模板引用语言字段时才取前 768 个字符识别。混合语言文本的识别结果可能变化。以 11,200 字的中文样本为例，普通预处理提速约 **25.6 倍**，包含语言识别时约 **3.7 倍**。短文本需要语言信息时，耗时变化很小。

测试每次从 UTF-8 重新生成输入。中英文例句的空白保持一致，用于核对两版原文、分段、归一化状态和是否发送。超长两行测量超过 12,000 字符时的拦截耗时。工作台本地工具不受该 Agent 上限限制。

## Streaming · 流式更新

In a [deterministic burst test](../Tests/OneclickAITests/CompletionTests.swift), 10,000 nonempty text fragments arrive at simulated intervals of 100 microseconds. Previously every fragment scheduled a main-actor preview. Coalescing previews at 33 ms produces **31 intermediate updates** plus the complete final result. The test checks exact output equality.

模拟一秒内收到 10,000 个非空片段，旧逻辑逐片段更新界面，新逻辑合并为 31 次中间预览，结束时交付完整文本。测试逐字核对结果。这里衡量的是界面更新次数，实际请求速度由供应商和网络决定。
