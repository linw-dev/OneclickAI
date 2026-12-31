# Compare your own drafts offline · 离线对比两份草稿

**[Download the reviewer · 下载离线审阅页](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.1/OneclickAI-1.9.1-offline.html)** · [SHA-256](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.1/OneclickAI-1.9.1-offline.html.sha256) · [Try a fictional meeting](https://linw-dev.github.io/OneclickAI/#en/meeting) · [试用虚构会议通知](https://linw-dev.github.io/OneclickAI/#zh/meeting)

Use this standalone HTML file to compare your own drafts. Save it, [verify it](#check-the-download--核对下载文件) and open it from disk in a current desktop browser. It works offline, with no account, model, server or installation. The online examples offer only preset actions on fictional text. To process selected text in another app with AI, use the [Mac app](../README.md#mac-app).

要对比自己的两份草稿，请下载这个独立的 HTML 文件，[核对文件](#check-the-download--核对下载文件)后用新版桌面浏览器从本机打开。断网可用，无需账号、模型、服务器或安装。在线示例只提供虚构文字和预设操作。要用 AI 处理其他应用里的选中文字，请安装 [Mac 应用](../README_ZH.md#mac-应用)。

## One minute with the sample · 一分钟试用

1. Choose **Load example** and **Review changes**. All six edits start checked. The English and Chinese notices use new wording, move the meeting to **16:00** and set the gallery temperature to **20°F**.
2. Choose **Keep flagged originals**. Look for **share**, **分享**, **15:00** and **20°C** in the final text. Undo that step and try choosing edits one by one.
3. Choose **Edit final text** and add “Please bring your latest sketches.” Choose **Revision** on the left to check the original suggestion against your copy.
4. Choose **Save edited copy**. Look for `oneclick-edited.txt` in your downloads. Your browser may ask for permission or rename the file.

**中文操作**

1. 点**载入示例**和**审阅改动**。六处改动默认全选。中英两段通知都换了措辞，还把会议改到 **16:00**，把展厅温度改为 **20°F**。
2. 点**提醒处保留原文**。定稿应采用 **share** 和**分享**，两段都保留 **15:00** 和 **20°C**。试试撤销，再逐项勾选。
3. 点**微调定稿**，补一句“请带上最新的草图。”在左边切换到**修订稿**，核对时间和温度。
4. 点**保存微调稿**。在下载记录中查找 `oneclick-edited.txt`。浏览器可能提示确认或调整文件名。

| Action · 操作 | Mac | Windows / Linux |
| --- | --- | --- |
| Review the drafts · 审阅两稿 | ⌘ Return | Ctrl+Enter |
| From the preview, focus the current checkbox · 从预览跳到当前勾选框 | Return | Enter |
| Move between checkboxes · 在勾选框间移动 | ↑ ↓ Home End | ↑ ↓ Home End |
| Toggle the focused edit · 切换当前选择 | Space / Return | Space / Enter |
| Undo / redo a choice · 撤销 / 重做勾选 | ⌘Z / ⇧⌘Z | Ctrl+Z / Ctrl+Shift+Z |
| Download the selections or edited copy · 保存当前勾选结果或微调稿 | ⌘S | Ctrl+S |
| Return from the editor · 微调后返回审阅 | Esc | Esc |
| Cancel the current read or comparison · 取消读取或对比 | Esc | Esc |

## Use your own files · 换成自己的文件

Paste text, open a UTF-8 plain text file or drop one file on each side. Each draft can hold **128 KiB** of UTF-8. One side can be empty. Open a file to preserve its line endings. Edits keep uniform CRLF or CR endings. In a mixed file, edits convert CRLF and CR to LF. Paste can also normalize line breaks. Undoing back to the original display restores the file's original bytes, including any UTF-8 BOM or trailing newline.

Checked changes take the revision. Clear a checkbox to keep the original for the **whole edit**. Up to 256 edits can be selected separately. Some changes are grouped. The flags cover some values, times and web links, and the reviewer can point out some missing or repeated tasks. Check the full result. A result over 128 KiB downloads in full. Split it before comparing again.

**Which 15:00?** Click the second highlighted **15:00** in the example. The matching row lights up without changing the text. **Show in list** moves focus to its checkbox. If a filter hides that row, the list switches to **All**.

**Want only a few edits?** Under **All**, choose **Reject all**. The final text is now the original. Check the few changes you want. **Accept all** takes the full revision. In **Flagged**, the two actions affect only flagged edits. Undo reverses one batch at a time.

**Which copy will I save?** In review, Save downloads `oneclick-final.txt` from the checked edits, even when a reference is on screen. In the editor, Save downloads `oneclick-edited.txt` from the editable field, including your own changes. The editor starts with the checked text. Its task warnings refer to that starting point. Check your additions yourself.

Press **Esc** to return to review. **Resume editing** brings back your copy. If you change a checkbox in between, **Check edits** puts the current preview beside your earlier copy. Your earlier edit stays read only until you choose what to do.

- **Save earlier edit** or **⌘S** / **Ctrl+S** asks before saving your earlier copy as `oneclick-edited.txt`. Your newer choices stay in place. Press **Esc** and save again in review to get those choices in `oneclick-final.txt`. Check for both files before leaving.
- **Restore earlier choices** lets you keep writing. You can undo this restoration in review.
- **Use current preview** asks before discarding your edits. Discarded typing cannot be recovered.

Use **Back to drafts** and **Resume review** to return to the same choices and hand edits. If you change an input, **Restore previous drafts** brings the last pair back. A new comparison replaces that review only when it succeeds.

**Undo in the right place.** To undo typing, return to the text field you edited. To undo a checkbox choice, return to review. If the browser sends Undo to a hidden or read-only field, the reviewer keeps its text and may clear that field’s typing history.

**Before you close the tab**, check your downloads. The page asks the browser to warn you about hand edits until you request the edited file. Browsers can skip this prompt. A download request doesn’t confirm that the file reached disk. Drafts and checkbox choices alone don’t trigger the warning. Clearing or leaving the page ends the session.

每侧可粘贴文字、打开或拖入一个 UTF-8 纯文本文件，每稿最多 **128 KiB**，允许一侧为空。直接打开文件可保留原换行。统一使用 CRLF 或 CR 的文件在编辑后仍沿用原格式。若换行混用，编辑后 CRLF 和 CR 会变成 LF。粘贴也可能改变换行。撤销回最初的显示内容，可恢复原始字节，包括开头的 UTF-8 BOM 和末尾换行。

勾选表示采用修订稿，取消则整处保留原文。最多可独立选择 256 处改动，有些改动会合并。数值、时间、网址以及任务重复或遗漏的提醒可能不全，保存前请通读定稿。超过 128 KiB 仍可完整保存，再次对比时请分段。

**想找第二处 15:00？** 点示例预览中第二处高亮的 **15:00**，对应行随即亮起，勾选保持原样。点**定位改动**跳到勾选框。若该行被筛选条件隐藏，列表会切回**全部**。

**只想采纳几处改动？** 在**全部**下点**保留全部原文**，定稿就回到原稿。勾选想采用的几处即可。点**采用全部**可换成完整修订稿。筛选到**提醒**时，两个批量操作都只影响有提醒的改动。每次批量操作都能一步撤销。

**保存的是哪一份？** 在审阅页，即使查看的是参考稿，下载的 `oneclick-final.txt` 也是当前勾选结果。在微调页，下载的 `oneclick-edited.txt` 含手动修改。微调从勾选结果开始，调序提醒仍以微调前的文字为准，请自行核对补写的内容。

按 **Esc** 返回审阅，点**继续微调**可接着写。中途改过勾选，点**核对手动修改**即可对照当前预览和之前的微调稿。之前的微调稿暂时只读。

- 点**另存微调稿**或按 **⌘S** / **Ctrl+S**，确认后下载之前的 `oneclick-edited.txt`。新勾选保持不变。按 **Esc** 返回审阅再保存，得到按新勾选生成的 `oneclick-final.txt`。关闭前请确认两份文件都已下载。
- 点**恢复之前的勾选**可接着写。这一步可在审阅页撤销。
- 点**使用当前预览**会先询问是否放弃手动修改。已放弃的文字无法找回。

**返回草稿**后，点**继续审阅**可找回勾选和手动修改。输入已改变时，可以**恢复上次审阅的草稿**。新对比成功后才会替换上次审阅。

**如何撤销？** 想撤销输入，先回到刚才编辑的文本框。想撤销勾选，先回到审阅页。浏览器有时会把撤销指令发给隐藏或只读的文本框。此时页面会保留框内文字，可能会清空该框的输入撤销记录。

**关掉标签页前，请核对下载文件。** 微调稿有手动修改时，页面会请浏览器在离开前提醒，直到你请求下载微调稿。浏览器可能不显示提醒，发起下载也无法确认文件已保存。只有草稿或勾选变化时不会触发这项提醒。清空、关闭或刷新后无法恢复。

### Replacing the entire copy · 整篇替换

Select all and type over the selection. In Chrome 158 on macOS, deleting the entire edited copy, typing a letter, undoing twice and redoing twice can leave the editor empty. If the download prompt says **The edited copy is empty**, cancel it.

**Keep this tab open.** Press **Esc** to return to review and check the current choices. Save them as `oneclick-final.txt`. Both input drafts are still there. Once you have saved what you need, **Start over** in the editor can rebuild the copy from the current choices. It discards any remaining hand edits. The reviewer has no separate backup of text you typed.

整篇改写时请全选后直接输入。在 macOS 的 Chrome 158 中，若先删空微调稿，再输入一个字母，连续撤销两次又重做两次，编辑框可能停在空白。看到**微调稿为空**时，请取消下载。

**先别关闭或刷新标签页。** 按 **Esc** 返回审阅，核对勾选后保存 `oneclick-final.txt`。两份输入稿也都还在。保存好需要的内容后，可在微调页点**重新开始**，从当前勾选结果重建一份副本。此操作会放弃剩余的手动修改。页面没有为手动输入的文字另做备份。

## Check the download · 核对下载文件

Keep the HTML and its `.sha256` file together under their original names. Open a terminal in that directory, run the command for your system and check for `OK`. A matching checksum detects download errors. Get the file and reference hash from a source you trust.

将 HTML 和 `.sha256` 放在同一目录，保留原名。在该目录打开终端，按系统选择下方命令，核对结果应为 `OK`。校验值可发现下载损坏，请确认文件和校验值的来源可信。

**macOS**

```sh
shasum -a 256 -c OneclickAI-1.9.1-offline.html.sha256
```

**Linux**

```sh
sha256sum -c OneclickAI-1.9.1-offline.html.sha256
```

**Windows PowerShell**

Paste the whole block, including the braces. Stop if you see an error or the block does not print `OK`.

请连同大括号一起粘贴。出现报错或未显示 `OK` 时，请先检查文件，暂勿打开。

```powershell
& {
    $ErrorActionPreference = "Stop"
    $name = "OneclickAI-1.9.1-offline.html"
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $name).Hash
    $expected = (Get-Content -Raw -LiteralPath "$name.sha256").Trim()
    if ($hash -and $expected -eq "$hash  $name") { "OK" }
    else { throw "Checksum mismatch" }
}
```

**Can't see the editors?** Open a local copy directly in a desktop browser. A hosted page, embedded preview or network host won't activate the inputs. JavaScript, WebAssembly, workers and gzip decompression must be available. A managed browser may restrict these features. Leave security protections in place. On macOS or Linux, [get the source](../docs/CLI.md#get-the-source--获取源码), run `make cli`, then [compare two files in a terminal](../docs/CLI.md#read-two-text-files--读取两份文本文件).

**看不到输入框？** 请把文件保存在本机，直接用新版桌面浏览器打开。在线页面、嵌入式预览或带远程主机名的文件地址不会启用输入框。需要 JavaScript、WebAssembly、后台线程和 gzip 解压支持。若浏览器策略有限制，请保留安全防护。在 macOS 或 Linux 上也可[获取源码](../docs/CLI.md#get-the-source--获取源码)，执行 `make cli` 后通过[命令行对比两份文件](../docs/CLI.md#read-two-text-files--读取两份文本文件)。

## What's private · 隐私边界

The release HTML contains only the program and sample text. It makes no network requests, writes no draft history and never modifies your input files. A worker can prepare the engine while you type. It gets your text only when you start a comparison. Reloading the original file starts fresh.

Downloads are unencrypted. Browsers, extensions, clipboard tools, input methods and synced folders can still keep copies. Use a trusted local folder. A [CLI-generated review](../docs/CLI.md#offline-review--离线审阅) embeds **both complete drafts**, including rejected text. Keep it private. [Privacy details](../PRIVACY.md)

发布的 HTML 只含程序和示例文字。它不请求网络，不保存草稿历史，不改写原文件。输入期间后台线程可以准备引擎，开始对比时才会收到文字。重新载入原文件会从头开始。

下载的定稿未经加密。浏览器、扩展、剪贴板工具、输入法及同步文件夹仍可能保留副本。请选择可信的本机目录。[命令行生成的审阅页](../docs/CLI.md#offline-review--离线审阅)包含两份完整草稿，连同后来舍弃的内容，请妥善保管。[隐私说明](../PRIVACY.md)

## Verify from source · 从源码验证

Use a clean, trusted checkout at the same tag. Put the pair in `Build/Portable` or pass the path to the HTML as `PORTABLE_HTML`. Make uses the path literally after shell expansion. The first command needs Swift 6, Python 3 and Make. It checks the sidecar, decompresses the bounded data, verifies the engine against [the committed hash](engine.sha256) and reconstructs the entire HTML from local sources. It never executes the download.

```sh
make verify-portable PORTABLE_HTML="$HOME/Downloads/OneclickAI-1.9.1-offline.html"
make check-portable PORTABLE_HTML="$HOME/Downloads/OneclickAI-1.9.1-offline.html" PORTABLE_CASES=50000
```

The second command also needs a recent Node.js with WebAssembly and `DecompressionStream`. It runs the fast tests, checks the same engine hash again before compilation, then compares the embedded module with native Swift. It exercises positions, flags, moved tasks, invalid UTF-8 and size limits. Differences in Swift Unicode tables or the host's currency list can affect results. The default is 20,000 pairs. Run `node Portable/Tests/parity.mjs --help` for the options to replay a single case by ID and seed. If a `currency-prefix` sample differs, check the named code in `Locale.Currency.isoCurrencies` on both hosts. Report the replay ID, seed and toolchain versions. Keep personal drafts private.

在相同标签的可信源码目录运行。将两份文件放在 `Build/Portable`，或按示例传入 `PORTABLE_HTML`。Make 会原样使用 Shell 展开后的路径。首条命令只需 Swift 6、Python 3 与 Make。它核对校验文件、限定解压大小、核对引擎摘要，再从本地源码还原整个页面，期间不运行下载文件。第二条命令还需支持 WebAssembly 和 `DecompressionStream` 的新版 Node.js。它会在编译前复核引擎，再与原生 Swift 对比范围、标记、调序、编码和大小限制。默认对比两万对合成草稿，Unicode 数据或系统货币列表不同可能影响结果。若 `currency-prefix` 样例出现差异，请检查两台主机的 `Locale.Currency.isoCurrencies` 是否包含提示的代码。反馈时请附样例编号、种子和工具链版本，勿附个人文稿。

On macOS with Swift 6 and recent WebKit, you can also run the fictional example in an offscreen window. This command verifies the download before opening a temporary copy. It checks review choices, edited text, undo and download bytes, then leaves light and dark screenshots under `.build/screenshots/{en,zh-Hans}/` (`portable`, `edit`).

在配备 Swift 6 和新版 WebKit 的 macOS 上，还可以运行离屏测试。命令先核对文件，再打开临时副本，以虚构示例检查勾选、微调、撤销与下载字节。中英文的浅色和深色截图保存在 `.build/screenshots/{en,zh-Hans}/`。

```sh
make screenshots-portable PORTABLE_HTML="$HOME/Downloads/OneclickAI-1.9.1-offline.html"
```

## Build the reviewer · 构建离线版

The Mac app, libraries, CLI and public demo build without a WebAssembly SDK. For the optional reviewer use the [Swift.org toolchain and matching Wasm SDK](https://www.swift.org/install/). This release uses Swift 6.4.4 for `wasm32-unknown-wasip1`. Set `WASM_SWIFTC` to the Swift.org compiler and `WASM_SDK` to the directory containing `WASI.sdk` and `swift.xctoolchain` inside the extracted bundle. Use `SWIFTC` for the native compiler if `swiftc` on your path is unsuitable.

```sh
export WASM_SWIFTC="/path/to/toolchain/usr/bin/swiftc"
export WASM_SDK="/path/to/swift-6.4.4-RELEASE_wasm.artifactbundle/swift-6.4.4-RELEASE_wasm/wasm32-unknown-wasip1"
make portable
make test-portable
```

[build.py](build.py) uses the same [Swift sources](../Sources/OneclickReview) as the CLI. [Export.swift](Export.swift) exports the host's ISO currency list and the CLI's review UI. [Engine.swift](Engine.swift) returns numeric UTF-16 ranges, flags and move pairs to [engine.js](engine.js). Each comparison uses a fresh worker and a fresh instance with its own linear memory, limited to 128 MiB. This excludes other browser memory. For another comparison in the same tab, the page can reuse the compiled program for up to a minute after a successful review. It drops this reference on **Clear both** or when the tab is hidden. If the browser can’t pass the program between workers and the page, the worker compiles the embedded bytes again. The UI builds text nodes from the selected slices. [Runtime licenses](NOTICE.txt) are available offline under **Help**.

The result and checksum are under `Build/Portable`. The release SDK archive has SHA-256 `01e9c7af493f398d545050d5279901fff0fd9f3d0bd2fb345fd5ea862063a734`. The release used 308 currency identifiers from a macOS host. A different host, code change, compiler or compression library can change the bytes. `make test-portable` runs Python and Node tests without the SDK or a built page. For an engine you've just built from trusted local modifications, run the differential tool directly without the release pin.

```sh
node Portable/Tests/parity.mjs --source . --html Build/Portable/OneclickAI-1.9.1-offline.html
```

只有构建独立离线页才需要 Swift.org 编译器和同版本 Wasm SDK。指定工具链和解包目录后运行 `make portable`，文件和校验值在 `Build/Portable`。本版使用 Swift 6.4.4、macOS 提供的 308 个货币标识和与命令行相同的 Swift 审阅代码。每次对比都新建后台线程与实例，各自使用独立的线性内存，上限为 128 MiB，浏览器其他开销另计。成功对比后的一分钟内，同一标签页可复用已编译的程序。点击**清空**或隐藏标签页会释放页面持有的程序引用。若浏览器不支持传递程序，后台线程会从文件内的字节重新编译。许可文本已嵌入**帮助**。

主机、源码、编译器或压缩库差异都可能改变文件内容。`make test-portable` 只需 Python 和 Node。最后一条命令会直接执行模块，仅用于自己从可信源码构建的版本。
