# oneclick, OneclickCore & OneclickReview · 命令行与 Swift 库

The `oneclick` command uses the same four tools and draft review engine as the Mac app. Use `OneclickCore` for text tools and `OneclickReview` to compare drafts in your own code. Both libraries and the CLI run offline on macOS 13+ and Linux with Swift 6.

命令行与 Mac 应用共用 `OneclickCore` 的四种本地工具和 `OneclickReview` 的双稿对比功能。Swift 项目可以分别引入这两个库。两个库和命令行均使用 Swift 6，支持 macOS 13+ 和 Linux，处理时无需界面、凭据、网络或模型。

[Standalone HTML · 单文件离线版](../Portable/README.md) · [Private HTML export · 导出私用审阅页](#offline-review--离线审阅) · [Compare files · 对比文件](#read-two-text-files--读取两份文本文件) · [Swift API](#use-swift-package-manager--接入-swift-项目) · [Task order · 调序](#check-moved-tasks--核对调序任务)

## Get the source · 获取源码

Download the [v1.6.3 source ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip) and its [SHA-256 checksum](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip.sha256) into the same folder. Before unpacking, run `shasum -a 256 -c OneclickAI-1.6.3-source.zip.sha256` on macOS or `sha256sum -c OneclickAI-1.6.3-source.zip.sha256` on Linux. Check for `OK`. Unzip the archive and open a terminal in the folder with `Makefile`. You need Swift 6 and Make.

将 [v1.6.3 源码 ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip) 和 [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip.sha256) 放到同一目录。在该目录运行上方对应系统的校验命令，确认结果为 `OK` 后解压。在终端进入含 `Makefile` 的目录，准备好 Swift 6 和 Make。

## Try a pipe · 管道示例

From the source directory, run the following commands. The first pipe produces two lines, `green tea` and `茶`. The second exits with 0 and prints nothing.

```sh
make cli &&
Build/bin/oneclick --version &&
printf ' green   tea\ngreen tea\n茶\n' | Build/bin/oneclick clean-spacing unique-lines &&
printf 'green tea\n' | Build/bin/oneclick --check clean-spacing &&
printf '{"n":1e9000,"n":-0}' | Build/bin/oneclick format-json
```

```json
{
  "n": 1e9000,
  "n": -0
}
```

You can keep using `Build/bin/oneclick` from the source directory. To run `oneclick` from anywhere, install it and add its directory to this shell’s `PATH`. The installer stops if a file or link already exists. It leaves your shell settings alone. Pass `PREFIX` as a path expanded by the shell. Make takes it literally, including any dollar signs or quotes in the directory name.

在源码目录执行 `make cli` 后，可以直接用 `Build/bin/oneclick`。想在任意目录使用 `oneclick`，可按下面的步骤安装，并为当前终端添加搜索路径。安装命令不会改动 Shell 配置，遇到已有文件或符号链接时会停止。请在 Shell 中展开 `PREFIX` 路径，Make 会保留目录名里的美元符号和引号。

```sh
make install-cli PREFIX="$HOME/.local" &&
"$HOME/.local/bin/oneclick" --version &&
export PATH="$HOME/.local/bin:$PATH" &&
oneclick --version
```

The workbench’s **Combine → Copy shell command** copies just `oneclick` and the tool names. You can substitute the built path. 工作台的**组合 → 复制命令行指令**只复制命令和工具名，不复制正文。

**Already installed the CLI?** Compare `oneclick --version` with `Build/bin/oneclick --version`. To try v1.6.3 alongside an existing installation, use a separate prefix.

**已安装过命令行工具？** 先对照 `oneclick --version` 和 `Build/bin/oneclick --version`。用下面的命令将新版装到单独的目录，保留原有安装。

```sh
make install-cli PREFIX="$HOME/oneclick-1.6.3" &&
"$HOME/oneclick-1.6.3/bin/oneclick" --version
```

| Tool | Behavior |
| --- | --- |
| `join-lines` | Rejoin wrapped prose and preserve paragraph boundaries and common list starts. 修复中英文断行，保留段落和常见列表结构。 |
| `clean-spacing` | Trim each line, collapse horizontal whitespace and normalize line breaks to LF. 整理每行空白，换行符归一为 LF。 |
| `unique-lines` | Keep the first spelling of each line in order. Swift treats canonically equivalent Unicode strings as equal. 按首次出现顺序去重，保留首个原始写法。 |
| `format-json` | Validate one JSON value and indent with two spaces. Retain key order, duplicate keys, escapes and number tokens. 校验一份 JSON，保留键序、重复键、转义与数字写法。 |

Tools run left to right. The workbench and CLI keep `format-json` separate because a spacing pass can alter the **contents** of JSON strings. The formatter accepts one leading UTF-8 BOM and omits it from formatted output. It rejects malformed escapes, invalid surrogate pairs and nesting over 512 levels, and limits generated whitespace to 64 MiB. Formatting preserves duplicate keys but does not resolve how downstream parsers interpret them.

The four text tools read up to **64 MiB** of UTF-8 from standard input into memory. They write only the result to stdout with no extra trailing newline. Use a different output path. The shell truncates an output file before the filter can read it. Use files or pipes for private text instead of putting it into shell history.

四个工具从标准输入读取最多 64 MiB 的 UTF-8 文本，按从左到右的顺序处理，不额外追加末尾换行。请写到另一个文件，避免 Shell 在读取前清空原文件。工作台与命令行要求单独使用 `format-json`，避免后续工具改动字符串值。允许一个开头的 UTF-8 BOM，格式化输出会移除它。嵌套最多 512 层，新增缩进等空白上限 64 MiB。

**Full-width list markers · 全角列表符号**

For a list such as `１）灯光` followed by `２）座位`, `join-lines` can now preserve the break so you can check the order later. Look for adjacent, consecutively numbered items with the same full-width `）` or `．` and simple titles. It recognizes titles such as `１）三脚架`. A full-width stop can indicate a decimal, so `１．三脚架` may still join the previous line. Check for skipped numbers, titles split over several lines and references within sentences. For schedules or documents where every row matters, leave `join-lines` out.

`join-lines` 会尝试保留「１）灯光」「２）座位」这类清单的换行，方便后续核对调序。相邻条目应使用同一种全角「）」或「．」，序号连续，标题以文字开头。可以识别「１）三脚架」。全角点也可能是小数点，因此「１．三脚架」仍可能合到上一行。请核对跳号、标题跨行和正文中的编号引用。处理日程或必须逐行保留的文稿时，请跳过这一步。

## Review from a pipe · 在命令行对比两稿

The `review` command requires **oneclick 1.4.0** or later. 命令行审阅需要 1.4.0 或更高版本。

`oneclick review` reads one UTF-8 JSON array of exactly two strings, **original first**, up to 2 MiB in total. After decoding, **each draft must fit in 128 KiB** of UTF-8. Both strings may include escaped line endings and either may be empty. Run this command on its own.

`oneclick review` 单独运行，输入是一个包含两个字符串的 UTF-8 JSON 数组，顺序为**原稿、修订稿**。整个输入最多 2 MiB，解码后每份草稿最多 128 KiB。允许空稿，原有换行可在字符串里用 `\r\n` 或 `\n` 表示。

```sh
printf '%s' '["Send the draft at 15:00.","Share the draft at 16:00."]' | Build/bin/oneclick review
printf '%s' '["Send the draft at 15:00.","Share the draft at 16:00."]' | Build/bin/oneclick review --keep-flagged
```

The first command returns a single line of JSON. It describes two edits and flags the time. The second prints `Share the draft at 15:00.` with no added newline.

第一条命令返回一行 JSON，描述两处改动，标出时间。第二条输出 `Share the draft at 15:00.`，末尾不会额外换行。

```json
{
  "edits": [
    {"flags": [], "line": 1, "original": {"length": 4, "offset": 0}, "revision": {"length": 5, "offset": 0}},
    {"flags": ["number"], "line": 1, "original": {"length": 5, "offset": 18}, "revision": {"length": 5, "offset": 19}}
  ],
  "flagged": 1,
  "grouped": false,
  "unit": "utf16"
}
```

- **`review`** reports one-based original line numbers. Each `offset` is zero-based and each `length` counts UTF-16 code units in the corresponding decoded draft. A zero length marks a gap. The offsets can differ between drafts and do not index the JSON envelope. Up to 256 edits are reported. `grouped` is true if the work or edit limit required coarser decisions. A single edit can span several words even when it is false. `flagged` counts edits marked with `number`, `link` or both. The report omits excerpts, but ranges and flags still reveal information.
- **`--check review`** writes nothing. It exits with 1 for *any* byte difference between the decoded drafts, even an unflagged change. Different JSON escapes that decode to the same bytes compare equal.
- **`--check review --flagged`** (1.6.0) also writes nothing. It exits with 1 exactly when the normal JSON report would have `flagged > 0`. [See what can be missed](#check-for-flags--只检查标记).
- **`review --keep-flagged`** writes a full draft. It keeps the original at every **whole flagged edit** and accepts all other edits. A flag may cover neighboring words. Some important changes will have no flag. Read the result before using it. This option cannot be combined with `--check`.

默认报告中的 `line` 是原稿行号，从 1 开始。`offset` 从 0 开始，和 `length` 一样，单位是对应稿件解码后的 UTF-16 码元。长度为 0 表示插入位置。最多显示 256 处改动。`grouped` 为真表示对比触及计算量或改动数上限。即便为假，一处改动也可能包含多个词。`flagged` 统计数字、链接或两类都标记的改动处数。报告省略正文，但仍会暴露位置、长度和标记类型。

`--check review` 只比较解码后的 UTF-8 字节，任何差异都会返回 1，包括未标记的改动。仅 JSON 转义写法不同时可返回 0。1.6.0 增加 [`--check review --flagged`](#check-for-flags--只检查标记)，同样不输出报告，仅在有标记时返回 1。

`review --keep-flagged` 会输出完整成稿，所有带标记的**整处改动**保留原文，其余采用修订。标记可能包含相邻词，也可能遗漏重要变化，请通读后再使用。`--keep-flagged` 不能与 `--check` 同用。

**Check a price with its billing unit.** A change from 25.5 yuan per kilogram to 40.7 yuan per jin also changes the unit. Here the filter keeps the original rate and accepts delivery in place of pickup.

**连同计价单位一起核对。** 下面的例子把每公斤的报价改成了按斤计价。保留原报价，接受送货方式的修改。

```sh
printf '%s' '["价格为２５．５元/公斤，自提。","价格为４０．７元/斤，送货。"]' | Build/bin/oneclick review --keep-flagged
```

Output · 输出 `价格为２５．５元/公斤，送货。`

**Catch a missing unit.** The new wording asks you to bring ice, but the quantity has lost its unit. The next command keeps both the new wording and the original `12 kg`.

**找回漏掉的单位。** 修订稿修改了备冰说明，第二行却只剩下数字。下面的命令接受第一行的新措辞，保留原来的 `12 kg`。

```sh
printf '%s' '["Pack ice\n12 kg\n","Bring ice\n12\n"]' | Build/bin/oneclick review --keep-flagged
```

```text
Bring ice
12 kg
```

Since 1.5.0, a change such as `12 litres` to `12 gallons` can trigger a number flag. For an added or removed unit, one rule looks for a standalone integer on the same line in both drafts. It skips ambiguous abbreviations like `gal` or `l`. Check shifted rows, decimals and tables yourself. The tool never converts units.

从 1.5.0 起，`12 升` 改成 `12 加仑` 也可能触发数字标记。新增或删去单位时，其中一条规则检查两稿中行号相同、数量独占一行的整数，不处理 `gal` 和 `l` 等有歧义的简写。前面增删过行、有小数或分栏时请自行核对。工具不会换算单位。

**Units in a sentence · 句中的单位**

Since 1.6.0, you can also keep a missing or added unit with the number in some sentences. The rule looks for the same signed number on the same line, with a matching weight, length or temperature label. It also recognizes short readings on a line by themselves with final punctuation, such as `4℃。`.

从 1.6.0 起，也能提醒部分句中单位的增删。两稿的数字、正负号和行号须相同，数字前还须有相同的重量、长度或温度提示词。独占一行并带有句末标点的 `4℃。` 也能识别。下面的命令保留新措辞和原单位。

```sh
printf '%s' '["前件净重 2 kg。","新件净重 2。"]' | Build/bin/oneclick review --keep-flagged
```

Output · 输出 `新件净重 2 kg。`

Look over the mixed draft. A word such as `weight` can also refer to a field name. Unlabeled readings and rewritten labels may go unflagged.

请核对混合后的完整草稿。「重量」也可能是字段名，工具无法判断文字的真实含义。缺少提示词、改写了标签或单位紧连其他词时，可能没有标记。

**Keep the time, change the action · 保留时间，采用新动作**

```sh
printf '%s' '["At 9:00 send the draft.","At 10:00 share the draft."]' | Build/bin/oneclick review --keep-flagged
printf '%s' '["明天 15:00 发稿。","明天 16:00 交稿。"]' | Build/bin/oneclick review --keep-flagged
```

The results are `At 9:00 share the draft.` and `明天 15:00 交稿。`. This works for a small set of verbs after a short clock time when the surrounding text matches. A time and its label can stay together.

这两例保留了原时间，同时采用 `share` 和「交稿」。只有部分句式、动作词和简短时刻可以拆开取舍。若把「发送时间」改成「提交时间」，它可能仍与时刻合并成一处，请核对成稿。

**Percentages and order codes · 百分比和订单号**

A change from `10 %` to `10 ‰` changes the scale. A changed suffix can point to a different order even if the digits match. Try these two proposals. The first prints `Earn 10 % tomorrow` and the second prints `Send PO-123-A tomorrow`.

```sh
printf '%s' '["Save 10 % today","Earn 10 ‰ tomorrow"]' | Build/bin/oneclick review --keep-flagged
printf '%s' '["Ship PO-123-A today","Send SO-123-B tomorrow"]' | Build/bin/oneclick review --keep-flagged
```

These rules cover some short codes and numeric scales. Check complex identifiers, expressions like `10 % 3` and unusual spacing yourself. A spacing change alone between a value and its percent sign can remain unflagged.

`10 %` 和 `10 ‰` 的含义相差十倍。订单编号即使数字相同，前后缀变化也可能指向另一笔订单。上面的命令分别输出 `Earn 10 % tomorrow` 和 `Send PO-123-A tomorrow`。规则仅覆盖部分短编号和数值写法。请自行核对复杂编号、`10 % 3` 等表达式和特殊间距。只调整百分号前的空格可能不会触发提醒。

If you feed the result back into `review`, check its UTF-8 byte count first. Keeping some original edits and accepting others can produce a draft larger than the **128 KiB input limit**.

若要将成稿再次送入 `review`，请先检查 UTF-8 字节数。混合保留原文和采用修订后，成稿可能超过 **128 KiB 的单稿输入上限**。

### Read two text files · 读取两份文本文件

Use the two fictional notices included in the source tree. You can also open [the original](../Demo/original.txt) and [the revision](../Demo/revision.txt) in **Compare** on the Mac.

以下命令使用源码中的两份虚构通知。也可以在 Mac 的**对比**页打开[原稿](../Demo/original.txt)和[修订稿](../Demo/revision.txt)。

```sh
Build/bin/oneclick review --files Demo/original.txt Demo/revision.txt
Build/bin/oneclick review --keep-flagged --files Demo/original.txt Demo/revision.txt
Build/bin/oneclick --check review --files Demo/original.txt Demo/revision.txt
```

The report contains **six edits**. Four are flagged because the time moved to 16:00 and the unit changed to °F in each language. The second command prints both notices with **share** and **分享** while keeping **15:00** and **20°C**. The last command exits with **1** because the drafts differ.

报告显示 **6 处改动**。时间和温标在两种语言中都变了，共 **4 处标记**。第二条命令采用 **share** 和**分享**，保留 **15:00** 和 **20°C**。两稿内容有差异，最后一条命令返回 **1**。

- Put `--files ORIGINAL REVISION` last. Both inputs must be readable regular files containing UTF-8, at most 128 KiB each. Empty files, a UTF-8 BOM, CRLF and final newlines are preserved. Prefix a name starting with a dash with `./`. An unreadable file or directory returns 74. Bad UTF-8 and size errors return 65.
- This mode opens files read-only and does not consume stdin. The OS can resolve symbolic links or download cloud files. Paths may be visible in shell history and process listings. Only pass trusted paths. **Redirect to a separate file**, since the shell can truncate an input before the program starts.

将 `--files 原稿路径 修订稿路径` 放在最后。要求两份可读的 UTF-8 普通文件，每份最多 128 KiB。支持空稿，保留 BOM、CRLF 和末尾换行。文件名以短横线开头时加上 `./`。文件无法读取或路径指向目录时返回 74，编码错误或超限返回 65。

文件模式只读两份文件，不读取标准输入。系统可能解析符号链接或下载云端文件。文件路径可能出现在命令历史和进程列表中，请仅使用可信路径。**重定向时另存到新文件**，避免 Shell 在命令启动前清空原稿。

### Check for flags · 只检查标记

[Get the source](#get-the-source--获取源码) and run this from the folder with `Makefile`. Each check stays silent. The shell captures both exit codes even with `set -e` and prints `meeting 1` for the changed times and units, then `wording 0` for the change from “Send” to “Share”.

先[下载并校验源码](#get-the-source--获取源码)，在含 `Makefile` 的目录运行下面的示例。两次检查都不输出正文或位置。最后由 Shell 显示两个退出码。会议时间和温标有变，得到 `meeting 1`。第二组只改了措辞，得到 `wording 0`。

```sh
make cli && (
  meeting=0
  Build/bin/oneclick --check review --flagged --files Demo/original.txt Demo/revision.txt || meeting=$?
  wording=0
  printf '%s' '["Send the draft at 15:00.","Share the draft at 15:00."]' |
    Build/bin/oneclick --check review --flagged || wording=$?
  printf 'meeting %s\nwording %s\n' "$meeting" "$wording"
)
```

Use the check directly in scripts and handle its status before running another command. It uses the same comparison as the JSON report. Treat **0** as “no number or link flag detected.” For instance, `Do not send.` → `Do send.` can still return **0**. A grouped edit can include an unchanged number. Use plain `--check review` for any byte difference and inspect the text before acting on it. Keep error statuses separate from the two comparison outcomes.

在自己的脚本里直接调用 `--check review --flagged`，请在执行下一条命令之前处理退出码。它与 JSON 报告使用同一套对比规则。**0 只表示没有检测到标记。** 例如把 `Do not send.` 改成 `Do send.` 也可能返回 **0**。多处改动被合并时，没变的数字也可能落入标记。要检查任何字节差异，用普通的 `--check review`。请核对全文，脚本应另外处理错误码。

### Save the final text · 保存成稿

To write the result to a new file in 1.6.0, put `--output NEW.txt` immediately after `--keep-flagged`. Keep the original and revision paths last. You can also pipe in the JSON pair. Omit shell redirection, which could truncate a file before the command starts.

```sh
Build/bin/oneclick review --keep-flagged --output Build/final.txt --files Demo/original.txt Demo/revision.txt
printf '%s' '["Send at 15:00","Share at 16:00"]' | Build/bin/oneclick review --keep-flagged --output Build/note.txt
```

On success, stdout stays empty. The second file contains `Share at 15:00` with no added newline. The command requests mode `0600` subject to your umask. It refuses an existing file or link with exit code **74**. Use a trusted private directory and a new name for each run. The file is unencrypted. A failed or interrupted write can leave an empty or partial file.

从 1.6.0 起，可在 `--keep-flagged` 后紧跟 `--output 新文件.txt`。两个输入路径放在末尾，也可从管道传入 JSON。请勿再加 `>` 重定向，避免 Shell 提前截断文件。

成功时标准输出为空。第二份文件含 `Share at 15:00`，不额外换行。新文件申请权限 `0600`，受 umask 约束。路径已存在时会返回 **74**，不会覆盖文件或链接。请使用可信的私有目录，每次换新文件名。输出未经加密，写入失败或中断时可能留下空文件或部分内容。

## Offline review · 离线审阅

**Which HTML file do I need?** The [standalone reviewer](../Portable/README.md) lets you open different pairs and edit the final text. The CLI command below creates a private page for **one fixed pair**. Anyone who can read that page can see both drafts.

**该用哪个 HTML？** [单文件离线版](../Portable/README.md)可打开不同稿件，还能微调定稿。下面的命令只为**指定的两份稿件**生成私用审阅页。拿到审阅页的人能读到两份完整草稿。

[Download and verify the source ZIP](#get-the-source--获取源码) if you're starting from the demo. Use Swift 6 and Make from the folder with `Makefile` on macOS or Linux. HTML export requires **oneclick 1.5.0** or newer. Keep this unencrypted page in a private local folder. It retains rejected text too.

从演示页来到这里，可以先[下载并校验源码 ZIP](#get-the-source--获取源码)。在 macOS 或 Linux 上准备好 Swift 6 和 Make，进入含 `Makefile` 的目录。生成私用审阅页需要 **oneclick 1.5.0** 或更高版本。页面未经加密，还会保留后来舍弃的内容。请存放在私有本地目录中。

```sh
make cli &&
review_page='Build/review.html' &&
Build/bin/oneclick review --html "$review_page" --files Demo/original.txt Demo/revision.txt &&
printf 'Created %s\n' "$review_page"
```

Wait for the final `Created` message from the shell. The CLI itself is silent on success. If the path is taken, the old page is still there. Set `review_page` to a new path before repeating.

看到最后一行 `Created` 再打开文件。提示由终端里的最后一条命令输出。若路径已存在，旧页面仍在原处。重试时请为 `review_page` 换一个新路径。

1. Open `Build/review.html` locally with JavaScript enabled. No server, model or account is required. All six changes start checked, including four flagged changes to the time or temperature.
2. Choose **Keep flagged originals**. The two notices now use **share** and **分享** while keeping **15:00** and **20°C**. Click a line to locate it. Tab to a checkbox, use ↑ or ↓ to move, and press Space to change a decision. Use ⌘Z or Ctrl+Z to undo and add Shift to redo. With focus in the list, both commands return you to the changed row.
3. Switch between **Original**, **Revision** and **Final text**. **Save final text** requests a UTF-8 download named `oneclick-final.txt` using the current choices. A reference view or a detected task conflict prompts for confirmation. Check the downloaded file in your browser. Reloading the page resets your choices.

用启用 JavaScript 的浏览器在本地打开 `Build/review.html`，无需服务器、模型或账号。六处改动默认全选，包括时间和温度的四处提醒。点**提醒处保留原文**，两种语言中的 **15:00** 和 **20°C** 都会保留，另两处采用 **share** 和**分享**。点击改动可定位，聚焦复选框后用 ↑ 和 ↓ 移动，空格切换勾选。用 ⌘Z 或 Ctrl+Z 撤销，加 Shift 重做。焦点在列表里时，撤销和重做都会回到刚修改的那一行。

在**原文**、**修订稿**和**定稿**之间切换，点**保存定稿**会请求下载 `oneclick-final.txt`。即使正在对照原文，下载的仍是按当前勾选生成的 UTF-8 定稿。查看参考稿或有调序冲突时会先请你确认。请确认浏览器已完成下载，刷新页面会重置勾选。

**Starting from the original.** In a page generated by 1.6.0, choose **All → Reject all**, then check only the edits you want. In **Flagged**, both **Accept flagged** and **Keep flagged originals** leave hidden rows alone. Undo reverses the entire batch in one step. Older HTML files keep the controls and behavior of the CLI that made them.

**从原稿开始。** 在 1.6.0 生成的页面上，点**全部 → 保留全部原文**，再勾选想采纳的改动。在**提醒**列表中，无论点**提醒处采用修订**还是**提醒处保留原文**，隐藏的行都不会变化。每次批量操作都能一步撤销。旧版生成的 HTML 沿用当时的操作方式。

**Review your own files.** Replace the two sample paths after `--files` with the paths to your original and revision, each in quotes. Replace `Build/review.html` with a fresh `.html` path in a private local directory. Use UTF-8 files of at most 128 KiB each.

**审阅自己的文件时**，将 `--files` 后的两个示例路径依次换成原稿和修订稿的路径，分别加引号。把 `Build/review.html` 换成本机私有目录中新的 `.html` 路径。两份输入都要使用 UTF-8 编码，每份最多 128 KiB。

In the change list, words wrap at ordinary spaces. A dot `·` can mark a leading, trailing or repeated space. `Spaces × 60` means the edit consists of 60 spaces. `↵` marks a line feed and `U+2060` identifies an invisible word joiner. The downloaded text keeps the characters you chose.

改动列表里的英文短语会在普通空格处换行。首尾空格和连续空格可显示为 `·`。如果一处改动全是空格，`空格 × 60` 表示这里有 60 个空格。`↵` 表示换行，`U+2060` 表示不可见的单词连接符。下载的定稿保留你选中的实际字符。

To try a schedule, uncheck the first edit. **Lights** appears twice and **Seating** is missing. Follow the row hints to check both positions.

再试试下面的调序示例。取消第一处勾选后，灯光任务 **Lights** 出现两次，座位任务 **Seating** 消失了。点击行号提示查看对应位置。

```sh
printf '%s' '["09:00 Lights\n10:00 Sound\n11:00 Seating","09:00 Seating\n10:00 Lights\n11:00 Sound"]' | Build/bin/oneclick review --html Build/schedule.html
```

- Put `--html NEW.html` immediately after `review`. Use either the JSON pipe or `--files ORIGINAL REVISION`. The same input limits apply. Leave out `--check`, `--keep-flagged` and shell redirection. Quote paths containing spaces. For a name starting with a dash, use `./-review.html`.
- A successful export creates a new file with mode `0600` subject to the process umask. It writes nothing to stdout. An existing output path, including a symlink, returns **74**. Choose a fresh name when repeating the command. A failed write can leave a file behind.
- The page stores decisions in memory and makes no network requests. Your browser, extensions, downloads, backups and cloud sync have their own data policies. Use only files you generated from trusted builds. Never publish a private review or attach it to an issue. [Privacy](../PRIVACY.md)

`--html 新文件.html` 紧跟 `review`，输入可用 JSON 管道或 `--files 原稿 修订稿`，大小限制相同。无需重定向，不能与 `--check` 或 `--keep-flagged` 同用。带空格的路径请加引号，文件名以短横线开头时请写成 `./-review.html`。成功时只创建新文件，申请权限 `0600`，受系统 umask 约束。输出路径已存在时，即使是符号链接，也会返回 **74**。再次执行请换新文件名。写入失败后可能留下文件。

页面本身不联网，勾选只存在内存中。请留意浏览器、扩展、下载目录、备份和云同步的隐私设置。仅打开自己用可信版本生成的审阅页，请勿发布或附在公开反馈里。

**Find the right edit · 找到要核对的改动**

In 1.6.0, the page follows your light or dark appearance. **⌘S** or **Ctrl+S** requests the checked text. If it exceeds 128 KiB, you can still save the full file and split it before the next comparison.

从 1.6.0 起，页面跟随系统的浅色或深色外观。按 **⌘S** 或 **Ctrl+S** 可下载勾选结果。定稿超过 128 KiB 时仍可完整保存，再次对比前请分段。

In either HTML reviewer, click a highlight to find the matching row. A hidden row brings the list back to **All**. To focus its checkbox, choose **Show in list** or press **Enter** with the preview focused. Your choices stay the same.

两种 HTML 审阅页都可以点击预览中的高亮处找到对应行。如果这行被隐藏，列表会切回**全部**。点**定位改动**或在预览区按回车键，焦点就会移到勾选框。定位不会改变勾选。

When two edits on one line show the same before and after text, the list numbers all changes on that line. For example, **Line 2 · Change 4** is the fourth change in the whole draft. Filtering to **Flagged** keeps the same numbers. For moved tasks, the checkbox description includes any current warning and the other line to check. If undoing or redoing removes a focused **Next task** button, focus returns to the changed checkbox.

同一行中有两处改动的前后摘要相同时，列表会给这一行的每处改动加上全稿序号。例如，**第 2 行 · 改动 4** 指全文第 4 处改动。筛选到**提醒**后序号不变。调序任务出现重复或缺失时，复选框的辅助说明会带上提醒和对应行号。如果撤销或重做使当前聚焦的**下一项**按钮消失，焦点会回到刚改动的复选框。

In the schedule above, **Paired with Line 2** tells you where the first task moved. Uncheck 09:00 and follow the underlined warning to inspect the other row. Following a warning leaves your choices intact. On a small screen, check the highlighted row after scrolling. Use the checkbox or press Space to change it.

上面的日程里，第一项下方的**关联第 2 行**表示「灯光」移到了第二行。取消勾选 09:00，点带下划线的提醒即可查看对应行，勾选保持不变。小屏滚动后请先看清高亮行，再点复选框或按空格。

A long field can look unchanged after an invisible character is inserted. Try this example to see **U+200D** next to the revised excerpt. The saved text contains the actual zero-width joiner if you accept the edit. This hint covers some clipped edits longer than 36 code points with one to six consecutive join controls, variation selectors or tag characters added or removed. Other invisible changes may still be hard to see.

下面两稿相差一个零宽连接符。列表会在修订摘要旁标出 **U+200D**。勾选后，保存的定稿包含实际的连接符。这个提示适用于部分超过 36 个码位的截断摘要，且改动仅增删了连续一到六个连接控制符、变体选择符或标签字符。其他不可见的差异仍可能难以察觉。

```sh
printf '%s' '["CustomerFeedbackExportForQuarterlyReviewSummary","CustomerFeedbackExportForQuarterly\u200dReviewSummary"]' | Build/bin/oneclick review --html Build/joiner.html
```

## Check a file without writing · 检查文件但不改写

```sh
Build/bin/oneclick --check clean-spacing < Demo/original.txt
printf '%s' '{"n":1}' | Build/bin/oneclick --check format-json
```

Both checks are silent. The bundled notice with LF line endings returns **0**. The JSON is valid but needs indentation, so the second command returns **1**. Run `echo $?` immediately after either command to see its exit code. By default, `--check` compares every UTF-8 byte, including line endings and any final newline. `--check review --flagged` only checks for flags.

两条命令都不会输出正文或改写文件。示例通知使用 LF 换行时，第一条返回 **0**。第二条的 JSON 合法，但需要缩进，返回 **1**。在任一命令后立即执行 `echo $?` 可查看退出码。`--check` 默认逐字节比较 UTF-8，包括换行形式和末尾换行。`--check review --flagged` 只检查标记。

| Exit | Meaning · 含义 |
| ---: | --- |
| 0 | Success, no change or no flag with `--flagged` · 处理成功、没有差异或指定 `--flagged` 后未检出标记 |
| 1 | A change, or a flag with `--flagged` · 检出差异，指定 `--flagged` 时表示有标记 |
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

**Which version will SwiftPM select?** GitHub marks this release as a preview. SwiftPM reads the Git tag `v1.6.3` as version 1.6.3. A fresh resolution of `from: "1.5.0"` can also pick it. To test only this tag, replace `from: "1.6.3"` with `exact: "1.6.3"` in the example.

**SwiftPM 会选择哪个版本？** GitHub 上的预览标记不影响 SwiftPM。它会把 Git 标签 `v1.6.3` 解析为版本 1.6.3。即使下限是 `from: "1.5.0"`，重新解析依赖也可能选到本版。若只想试用这个版本，可把示例中的 `from: "1.6.3"` 换成 `exact: "1.6.3"`。

**Upgrading from an earlier version?** A normal build can reuse an older `Package.resolved`. To select this release or later, set the minimum to `from: "1.6.3"` and run `swift package resolve` in your app. Update any exact pin or upper bound that excludes 1.6.3. If your constraints already allow the release, `swift package update oneclickai` can also select a newer compatible version. Check the resolved version and commit the refreshed lockfile if your app tracks it, especially before running CI with `--force-resolved-versions`.

**从旧版升级时**，普通构建可能继续使用 `Package.resolved` 中的旧版。若要选用本版或更新的兼容版本，请把最低版本改为 `from: "1.6.3"`，在应用项目中运行 `swift package resolve`。若精确版本或上限排除了 1.6.3，也要同步调整。原有约束已允许新版时，也可以用 `swift package update oneclickai` 更新到兼容版本。核对实际解析到的版本。应用若跟踪锁文件，请提交更新后的文件，尤其是 CI 使用 `--force-resolved-versions` 时。

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OfflineDemo",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/linw-dev/OneclickAI.git", from: "1.6.3")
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
- Mixed choices can form a single Swift `Character` across an edit boundary. Keep the original ranges for exact slices. For an insertion point, also check that `String.Index(index, within: preview.text)` succeeds at the intended position.

**读取审阅结果**

- `OneclickReview` 从 1.3.0 开始提供。每份稿件最多 128 KiB UTF-8，超限返回 `nil`，逐字节相同则没有改动。取消会抛出 `CancellationError`。
- 传给 `preview(rejecting:)` 的 ID 仅对本轮有效。该方法保留对应**整处改动**的原文，其余采用修订。最多 256 处，触及计算量或改动数上限而合并时 `grouped` 为真。
- `9 AM` 改成 `9 PM` 或 `20°C` 改成 `20°F`，即使数字没变也可能标上 `.number`。带时段的汉字时刻如“上午八点二十分”也可能得到提示。HTTP(S) 标记 `.link` 不会打开链接。两类提示都可能漏标，调序后还要核对成稿中是否有遗漏或重复。
- 行号从 1 开始，按原文计算。每次改变选择后，请使用新预览的 UTF-16 范围。长度为零表示插入点。用 Swift 截取对应文字时，先 `import Foundation`，再用 `Range(preview.ranges[edit.id], in: preview.text)` 转换。
- 混合勾选后，相邻片段可能拼成一个 Swift `Character`。精确读取片段时请保留原范围。若要放置光标，还应确认目标位置满足 `String.Index(index, within: preview.text) != nil`。

**Review the whole sentence.** For `目标均速16 km/h` → `建议速度5 m/s`, keeping the flagged reading gives `建议速度16 km/h`. A longer shared phrase can still split a word. For `当前风速2.5 m/s` → `台风速度18 km/h`, the same action gives `台风速2.5 m/s`. For `服务台` → `会务组`, accepting just the first change gives `会务台`. In a table, a choice may cover an adjacent cell. Show the final text and offer a way to correct it before applying changes.

**请核对整句。** 从“目标均速16 km/h”改为“建议速度5 m/s”时，保留带标记的原文会得到“建议速度16 km/h”。较长的共同片段仍可能拆开词语。从“当前风速2.5 m/s”改为“台风速度18 km/h”时，同样的操作会得到“台风速2.5 m/s”，少了一个“度”。“服务台”改成“会务组”时，只采用第一处会得到“会务台”。表格中一处改动还可能带上相邻列。批量应用前，请展示成稿并允许用户手动修正。

### Check moved tasks · 核对调序任务

With OneclickReview 1.5.0 or later, read `taskMoves` once per comparison. When a choice changes, call `conflict(rejecting:)` with the same IDs used for the preview. Connect the two rows using `originalID` and `proposedID`. These are edit indices in the current review. Each edit may show only part of a name. The check never changes your choices.

```swift
import OneclickReview

// Check moved tasks with exactly the IDs used for the preview.
let before = "09:00 Lights\n10:00 Sound\n11:00 Seating"
let after = "09:00 Seating\n10:00 Lights\n11:00 Sound"
guard let schedule = try await DraftReview.compare(before, after) else {
    fatalError("A draft exceeded the review limit")
}
let moves = schedule.taskMoves
let rejected: Set<Int> = [0]
let mixed = schedule.preview(rejecting: rejected)
precondition(mixed.text == "09:00 Lights\n10:00 Lights\n11:00 Sound")
let missing = moves.filter { $0.conflict(rejecting: rejected) == .missing }
let repeated = moves.filter { $0.conflict(rejecting: rejected) == .duplicate }
precondition(missing.count == 1 && repeated.count == 1)
precondition(missing[0].originalID == 2 && missing[0].proposedID == 0)
precondition(repeated[0].originalID == 0 && repeated[0].proposedID == 1)
```

`.missing` means neither row contains the task. `.duplicate` means both do. A `nil` result applies to that one move. The default CLI JSON report keeps its existing fields. Use this API or the private HTML page to check a mix of decisions.

The rule looks for distinct, unchanged task names in a different order under the same increasing numbers or `HH:mm` labels. It needs one decision per moved row. Repeated names, amounts, links, ambiguous or grouped edits and cancellation can prevent detection.

**Why does a row without digits have a number flag?** In 1.6.0, try replacing `Lights` above with `Room 1` in both drafts. The three rows form a cycle. Keeping the original for only the two edits containing `Room 1` would lose Seating and repeat Sound. All three edits receive the number flag so `--keep-flagged` keeps the original schedule together. You can still choose each row independently. A separate rotation of tasks without numbers can still use the proposed order.

Each complete draft must fit in **16 KiB and 512 lines**, including empty lines. A block of time slots must fit in 2,048 UTF-8 bytes per side. When an unchanged prefix or suffix cuts through a list, recovering the complete rows also requires the comparison window and the recovered block together to fit in 2,048 bytes per side. This extra check applies to numbered lists too. An empty result can mean a limit was reached. Read the final text before copying it.

从 1.5.0 起，每次对比后可读取一次 `taskMoves`。改变勾选时，将传给预览的同一组 ID 传给 `conflict(rejecting:)`。用 `originalID` 和 `proposedID` 找到任务原先所在行和新位置对应的两处改动。改动可能只包含部分任务名。`.missing` 表示两处都没保留该任务，`.duplicate` 表示两处都出现了它，`nil` 只说明这一项没有冲突。检查不会修改勾选。命令行默认的 JSON 报告保持原有字段。

识别要求编号或 `HH:mm` 时间严格递增且未改动，任务名唯一、内容相同，调序所涉及的每行都能独立取舍。重名、语义不明、涉及金额或链接、改动被合并、操作被取消时，都可能没有提醒。

**没有数字的那行为什么也有数字标记？** 在 1.6.0 中，把上面两份稿里的 `Lights` 都改为 `Room 1`。三项任务轮换了位置，如果只在两处含有 `Room 1` 的改动保留原文，Seating 就会遗漏，Sound 会重复。三行都加上数字标记后，`--keep-flagged` 就能保留原来的三项安排。仍可逐行勾选，独立调序的纯文字任务也仍可采用新顺序。

每份完整草稿最多 **16 KiB 且不超过 512 行**，空行也计入。每段日程在两份草稿中各自最多占 2,048 个 UTF-8 字节。若去掉相同的开头或结尾后只剩部分清单，补齐任务行时，原对比区间连同补回的内容在每侧都要能放进 2,048 字节。编号清单也受这个补齐限制。没有提醒可能只是超出识别范围，复制前请通读定稿。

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
