# oneclick and OneclickCore · 离线命令行与 Swift 库

The app, the `oneclick` filter and the `OneclickCore` library share four deterministic Swift tools. The CLI and library build on macOS and Linux with Swift 6. They have no UI, credential, network or model dependency.

应用、命令行和 Swift 库共用同一套本地文本工具。命令行与库使用 Swift 6，支持 macOS 和 Linux，运行时无需界面、凭据、联网或模型。

## Try a pipe · 管道示例

From the source directory, run the following commands. The first pipe produces two lines, `green tea` and `茶`.

```sh
make cli
Build/bin/oneclick --version
printf ' green   tea\ngreen tea\n茶\n' | Build/bin/oneclick clean-spacing unique-lines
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
| 74 | I/O error, including a closed pipe · 读写失败或下游管道已关闭 |

## Use Swift Package Manager · 接入 Swift 项目

Add the package to `dependencies` and the product to the target that uses it.

```swift
.package(url: "https://github.com/linw-dev/OneclickAI.git", from: "1.2.0")
```

```swift
.product(name: "OneclickCore", package: "OneclickAI")
```

```swift
import OneclickCore

let pipeline = TextPipeline([.cleanSpacing, .uniqueLines])
let result = try pipeline.apply(to: " green   tea\ngreen tea\n茶")
print(result)

do {
    print(try TextTool.formatJSON.apply(to: "[1,]"))
} catch let issue as JSONIssue {
    print(issue.reason, issue.line, issue.column)
}
```

The public API is synchronous and checks cooperative cancellation during long scans. Run large transformations away from the main actor. An empty `TextPipeline` returns its input. Swift callers choose the order themselves, so keep JSON formatting separate when data integrity matters. `JSONIssue` carries a reason and one-based line and grapheme column, with no input excerpt.

把包加入 `dependencies`，将 `OneclickCore` 加入目标依赖。库为同步接口，长任务可响应取消。建议把大文本处理放在主线程之外。Swift 调用者可以自行排列步骤，请单独格式化 JSON。错误位置按行与字素列计算，从 1 开始，不包含原文。

[Runnable example · 示例源码](../Examples/OfflineDemo.swift) · [CLI checks](../Scripts/check_cli.py) · [Swift tests](../Tests/OneclickCoreTests) · [Benchmarks · 性能](PERFORMANCE.md)
