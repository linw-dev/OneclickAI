# oneclick, OneclickCore & OneclickReview · 命令行与 Swift 库

The `oneclick` filter uses the same four tools as the Mac app. They live in `OneclickCore`. To compare drafts in your own code, add `OneclickReview`. Both libraries and the CLI run offline on macOS 13+ and Linux with Swift 6.

命令行与 Mac 应用共用 `OneclickCore` 的四种本地工具。要在自己的 Swift 项目中对比两份草稿，可单独引入 `OneclickReview`。两个库和命令行均使用 Swift 6，支持 macOS 13+ 和 Linux，处理时无需界面、凭据、网络或模型。

## Try a pipe · 管道示例

From the source directory, run the following commands. The first pipe produces two lines, `green tea` and `茶`. The second exits with 0 and prints nothing.

```sh
make cli
Build/bin/oneclick --version
printf ' green   tea\ngreen tea\n茶\n' | Build/bin/oneclick clean-spacing unique-lines
printf 'green tea\n' | Build/bin/oneclick --check clean-spacing
printf '{"n":1e9000,"n":-0}' | Build/bin/oneclick format-json
```

```json
{
  "n": 1e9000,
  "n": -0
}
```

For a command on your PATH, run `make install-cli`. The default location is `$HOME/.local/bin/oneclick`. Change the parent with `make install-cli PREFIX="$HOME/tools"`. The installer stops if a file or link already exists. The workbench's **Combine → Copy shell command** copies just `oneclick` and the tool names. You can use the built path in its place.

在源码目录执行 `make cli`。可直接调用 `Build/bin/oneclick`，或用 `make install-cli` 安装到 `$HOME/.local/bin` 并确保该目录在 PATH 中。遇到现有文件或符号链接时安装会停止。工作台的**组合 → 复制命令行指令**只包含程序和工具名称，不复制正文。

**Already installed the CLI?** Compare `oneclick --version` with `Build/bin/oneclick --version`. To try v1.3.1 alongside an existing installation, use a separate prefix.

**已安装过命令行工具？** 先对照 `oneclick --version` 和 `Build/bin/oneclick --version`。用下面的命令将新版装到单独的目录，保留原有安装。

```sh
make install-cli PREFIX="$HOME/oneclick-1.3.1"
"$HOME/oneclick-1.3.1/bin/oneclick" --version
```

| Tool | Behavior |
| --- | --- |
| `join-lines` | Rejoin wrapped prose and preserve paragraph boundaries and common list starts. 修复中英文断行，保留段落和常见列表结构。 |
| `clean-spacing` | Trim each line, collapse horizontal whitespace and normalize line breaks to LF. 整理每行空白，换行符归一为 LF。 |
| `unique-lines` | Keep the first spelling of each line in order. Swift treats canonically equivalent Unicode strings as equal. 按首次出现顺序去重，保留首个原始写法。 |
| `format-json` | Validate one JSON value and indent with two spaces. Retain key order, duplicate keys, escapes and number tokens. 校验一份 JSON，保留键序、重复键、转义与数字写法。 |

Tools run left to right. The workbench and CLI keep `format-json` separate because a spacing pass can alter the **contents** of JSON strings. The formatter accepts one leading UTF-8 BOM and omits it from formatted output. It rejects malformed escapes, invalid surrogate pairs and nesting over 512 levels, and limits generated whitespace to 64 MiB. Formatting preserves duplicate keys but does not resolve how downstream parsers interpret them.

The CLI reads up to **64 MiB** of UTF-8 from standard input into memory. It writes only the result to stdout with no extra trailing newline. Use a different output path. The shell truncates an output file before the filter can read it. Use files or pipes for private text instead of putting it into shell history.

命令行从标准输入读取最多 64 MiB 的 UTF-8 文本，按从左到右的顺序处理，不额外追加末尾换行。请写到另一个文件，避免 Shell 在读取前清空原文件。工作台与命令行要求单独使用 `format-json`，避免后续工具改动字符串值。允许一个开头的 UTF-8 BOM，格式化输出会移除它。嵌套最多 512 层，新增缩进等空白上限 64 MiB。

## Check a file without writing · 检查文件但不改写

```sh
Build/bin/oneclick format-json < response.json > formatted.json
Build/bin/oneclick --check format-json < formatted.json
```

`--check` compares UTF-8 bytes including line endings and any final newline. It writes no result. A file may contain valid JSON and still need formatting. Check the exit status before treating it as an error.

| Exit | Meaning · 含义 |
| ---: | --- |
| 0 | Success or already formatted · 处理成功或无需调整 |
| 1 | `--check` found changes · 有格式差异 |
| 64 | Usage error or interactive stdin · 用法错误或缺少管道输入 |
| 65 | Invalid UTF-8, invalid JSON or size limit · 输入编码、JSON 或大小限制错误 |
| 74 | I/O error, including a closed pipe or a file size limit · 读写失败、下游管道关闭或超过文件大小限制 |

A write error can leave partial output. Check the exit code before replacing your input with the result.

写入中断时，输出文件可能只有一部分内容。用结果替换原文件前，请先检查退出码。

## Use Swift Package Manager · 接入 Swift 项目

Run the [complete example](../Examples/OfflineDemo.swift) from the repository or extracted source ZIP. Its [local manifest](../Examples/Package.swift) uses the adjacent sources. The last line should read `Share the draft at 15:00.`

```sh
swift run --package-path Examples OfflineDemo
```

To use a release, put [OfflineDemo.swift](../Examples/OfflineDemo.swift) beside the following `Package.swift` in a new directory and run `swift run OfflineDemo`. SwiftPM will fetch the package from GitHub. Keep the macOS deployment target at 13 or later. In an existing app, include only the products you use. The demo uses both.

在项目根目录或源码包解压目录运行上面的命令即可离线体验，最后一行会保留原来的 15:00。要验证发布版本，在空目录放入 [OfflineDemo.swift](../Examples/OfflineDemo.swift) 和下面的 `Package.swift`，运行 `swift run OfflineDemo`。SwiftPM 会从 GitHub 拉取依赖。请显式声明 macOS 13 或更高版本。示例依赖两个产品，自己的项目可按需选择。

**Upgrading from 1.2 or 1.3.0?** A normal build can reuse an older `Package.resolved`. For the review fixes, set the minimum to `from: "1.3.1"` and run `swift package resolve` in your app. Update any exact pin or upper bound that excludes 1.3.1. If your constraints already allow the release, `swift package update oneclickai` can also select a newer compatible version. Check the resolved version and commit the refreshed lockfile if your app tracks it, especially before running CI with `--force-resolved-versions`.

**从 1.2 或 1.3.0 升级时**，普通构建可能继续使用 `Package.resolved` 中的旧版。要获得审阅修复，请把最低版本改为 `from: "1.3.1"`，在应用项目中运行 `swift package resolve`。若精确版本或上限排除了 1.3.1，也要同步调整。原有约束已允许新版时，也可以用 `swift package update oneclickai` 更新到兼容版本。核对实际解析到的版本。应用若跟踪锁文件，请提交更新后的文件，尤其是 CI 使用 `--force-resolved-versions` 时。

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OfflineDemo",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/linw-dev/OneclickAI.git", from: "1.3.1")
    ],
    targets: [
        .executableTarget(
            name: "OfflineDemo",
            dependencies: [
                .product(name: "OneclickCore", package: "OneclickAI"),
                .product(name: "OneclickReview", package: "OneclickAI")
            ],
            path: ".",
            sources: ["OfflineDemo.swift"]
        )
    ]
)
```

### Review two drafts · 对比两份草稿

```swift
import OneclickReview

if let review = try await DraftReview.compare("Send the draft at 15:00.", "Share the draft at 16:00.") {
    let keep = Set(review.edits.filter { $0.details.contains(.number) }.map(\.id))
    print(review.preview(rejecting: keep).text)  // Share the draft at 15:00.
}
```

**Using the review result**

- `compare` returns `nil` above 128 KiB of UTF-8 per draft. Identical bytes give a review with no edits. Cancellation throws `CancellationError`.
- Pass IDs from this comparison to `preview(rejecting:)` to keep the original for those **whole edits**. It accepts the rest. Up to 256 changes are selectable. A `grouped` review combines some changes to bound the work.
- `.number` can flag a change to a value even if the digits match, such as `9 AM` → `9 PM` or `20°C` → `20°F`. `.link` looks for HTTP(S) addresses. Links are never opened. Both flags are hints. The rules can also recognize some written times such as `上午八点二十分`. Check unmarked text and look for missing or repeated items after a reorder.
- Each edit has a one-based original line. Use `preview.ranges[edit.id]` for its UTF-16 range in that **preview**. Empty ranges mark an insertion point. Recompute ranges after changing a decision. For Swift slicing, `import Foundation` and convert with `Range(preview.ranges[edit.id], in: preview.text)`.

**读取审阅结果**

- `OneclickReview` 从 1.3.0 开始提供。每份稿件最多 128 KiB UTF-8，超限返回 `nil`，逐字节相同则没有改动。取消会抛出 `CancellationError`。
- 传给 `preview(rejecting:)` 的 ID 仅对本轮有效。该方法保留对应**整处改动**的原文，其余采用修订。最多 256 处，`grouped` 表示有合并。
- `9 AM` 改成 `9 PM` 或 `20°C` 改成 `20°F`，即使数字没变也可能标上 `.number`。带时段的汉字时刻如“上午八点二十分”也可能得到提示。HTTP(S) 标记 `.link` 不会打开链接。两类提示都可能漏标，调序后还要核对成稿中是否有遗漏或重复。
- 行号从 1 开始，按原文计算。每次改变选择后，请使用新预览的 UTF-16 范围。长度为零表示插入点。用 Swift 截取对应文字时，先 `import Foundation`，再用 `Range(preview.ranges[edit.id], in: preview.text)` 转换。

**Review the whole sentence.** A flagged edit can include part of a neighboring word when there is no space before a number. A shared character can also split one word into two choices. For `服务台` → `会务组`, accepting just the first change gives `会务台`. In a table, a choice may cover an adjacent cell. Show the final text and offer a way to correct it before applying changes.

**请核对整句。** 例如从“目标均速16 km/h”改为“建议速度5 m/s”时，批量保留带标记的原文会得到“建议速16 km/h”，少了一个“度”。反过来，“服务台”改成“会务组”时，两个词共有的“务”字会把改动分成两处，只采用第一处便是“会务台”。表格中一处改动还可能带上相邻列。批量应用前，请展示成稿并允许用户手动修正。

### Format and locate JSON errors · 格式化并定位 JSON 错误

```swift
import OneclickCore

let pipeline = TextPipeline([.cleanSpacing, .uniqueLines])
let result = try pipeline.apply(to: " green   tea\ngreen tea\n茶")
print(result)

do {
    print(try TextTool.formatJSON.apply(to: "[1,]"))
} catch let issue as JSONIssue {
    print(issue.reason, issue.line, issue.column, issue.utf8Offset, issue.utf16Offset)
}
```

Core transformations are synchronous and check for cancellation during long scans. Run large transformations away from the main actor. An empty `TextPipeline` returns its input. Keep JSON formatting separate from text cleanup. If you run another step first, error offsets refer to the text that step produced.

`JSONIssue` reports a one-based line and grapheme column, plus zero-based UTF-8 and UTF-16 offsets in the input. These point to where parsing failed. For `[1,]`, that is the closing bracket. The workbench can locate and remove the preceding comma. The CLI reports the error without printing an input excerpt.

`OneclickCore` 为同步接口，长任务可响应取消，建议在主线程之外处理大文本。请单独格式化 JSON。若先执行其他步骤，错误偏移以传给格式化器的中间文本为准。错误行号和字素列号从 1 开始，输入中的 UTF-8 字节与 UTF-16 码元偏移从 0 开始。以 `[1,]` 为例，解析器读到右方括号才发现错误，工作台会向前定位到多余的逗号。命令行的报错不包含原文片段。

[CLI checks](../Scripts/check_cli.py) · [Core tests](../Tests/OneclickCoreTests) · [Review tests](../Tests/OneclickReviewTests) · [Benchmarks · 性能](PERFORMANCE.md)
