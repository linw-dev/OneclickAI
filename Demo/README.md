# Try draft review · 试用草稿审阅

[English samples](https://linw-dev.github.io/OneclickAI/#en) · [中文示例](https://linw-dev.github.io/OneclickAI/#zh) · [Review your own files offline · 离线审阅自己的文件](../Portable/README.md)

All five examples use fictional drafts. Try the meeting first. Uncheck the move to **16:00** to keep **15:00** and accept the new wording. In the [temperature example](https://linw-dev.github.io/OneclickAI/#en/units), the digits stay the same but **20°C** becomes **20°F**.

会议、金额、链接、单位和调序五组示例均为虚构。先取消勾选会议时间的改动，保留原定的 **15:00**，采用新措辞。再试试[温度示例](https://linw-dev.github.io/OneclickAI/#zh/units)，数字没变，**20°C** 却变成了 **20°F**。

## Find a missing task · 找回漏掉的任务

1. Open [Tasks](https://linw-dev.github.io/OneclickAI/#en/tasks). The revision moves **Seating** to 09:00.
2. Uncheck 09:00. Now **Lights** appears twice and **Seating** is missing.
3. Choose **Check 09:00**. The page moves focus to that checkbox. Press Space or tap the checkbox to restore all three tasks. Undo brings back the warning.

打开[调序示例](https://linw-dev.github.io/OneclickAI/#zh/tasks)。修订稿把「座位」调到 09:00。取消勾选这一行后，「灯光」出现了两次，「座位」却消失了。点**核对 09:00**，焦点会回到该行，勾选由你决定。按空格或点选复选框，三个任务就都回来了。撤销一次可以重现提醒。

## Resume a final edit · 继续微调成稿

In the meeting example, keep **15:00** and choose **Edit final text**. Switch the reference between **Original** and **Revision**. Choose **Add a sentence** to ask for sketches. Press Esc and select **Resume edit**. You can still undo the sentence. The review has a separate undo history.

If you change a checkbox after adding the sentence, choose **Review edit**. Compare **Current choices** with **Your edit**. **Restore choices** resumes the version you edited. **Discard edit** starts again with your current choices. Go back to keep both versions for now.

保留原定会议时间 **15:00** 后点**微调成稿**。切换原稿和修订稿作为对照，点**加一句话**提醒大家带上草图。按 Esc 返回，再点**继续微调**，仍可撤销刚加的句子。审阅和微调各自撤销。

如果加句子后改了勾选，点**查看微调**即可对照当前勾选和微调稿。点**恢复勾选**回到微调时的版本，或点**放弃微调**按当前勾选重新开始。直接返回可暂时保留两版。

The public demo offers one preset sentence per sample. To work with your own drafts, choose **Download offline reviewer**. [Verify the HTML file](../Portable/README.md#check-the-download--核对下载文件) with the **SHA-256** link, then open the file from disk in a desktop browser. You can also use **⇧⌘E** in the [Mac app](../README.md#mac-app).

公开演示的每组示例都只有一句预设文字。想对比自己的两份草稿，请点**下载离线版**，用 **SHA-256** 链接[核对下载文件](../Portable/README.md#check-the-download--核对下载文件)，再用桌面浏览器打开本机的 HTML。也可以在 [Mac 应用](../README_ZH.md#mac-应用)中按 **⇧⌘E** 微调。

## Build the demo · 构建演示页

From the repository root, use Swift 6, Python 3 and Make on macOS or Linux.

```sh
make demo
```

Open `Build/Demo/index.html` in a browser. The language follows the browser unless you choose `#en` or `#zh`. Append `/price`, `/link`, `/units` or `/tasks` for a specific sample. The address records only the language and example. Each example in each language has its own choices, review history and optional sentence in memory. Reload to start over.

构建后双击 `Build/Demo/index.html` 即可离线运行。无需服务器、模型或账号。用地址末尾的 `#zh` 或 `#en` 指定语言，再加 `/price`、`/link`、`/units` 或 `/tasks` 直达对应示例。链接不含你的勾选。切换语言和示例时，各自的选择、审阅记录和已添加的句子都保留在内存里，刷新后重置。[隐私说明](../PRIVACY.md)

## Explore the timings · 查看性能实测

[Compare versions](https://linw-dev.github.io/OneclickAI/benchmarks/#en) · [中文性能页](https://linw-dev.github.io/OneclickAI/benchmarks/#zh) · [Report and data · 报告和数据](../docs/PERFORMANCE.md)

Search for `review_link_unicode_start` in either language. Select the Swift comparison, then follow **CLI pipe** to see what changes when a process also reads both drafts and writes the result. **Link to this case** gives you a bookmark with the language and public ID. Search terms and sort order stay in the tab. Use **Enter** on a task to move to the details. **Esc** returns to the list. In the readings, **Esc** closes the tables first.

在搜索框输入「价格」或 `review_price_percent`，点**展开本项读数**核对五轮结果。比较两列中位数时，用时增加约 5 微秒。多出的一处勾选可以让你单独保留百分比。用**本项链接**分享这一项，只带语言和指标编号，不含搜索词和排序方式。用键盘选中一项后按 **Enter** 查看详情，按 **Esc** 返回列表。焦点在读数表内时，先按 **Esc** 收起表格。

From a checkout that includes [the viewer sources](Benchmarks), `make demo` builds both pages. To build only the timings, use Python 3.9 or later with no external dependencies. This addition follows the v1.6.0 release. The release ZIP includes the measurements and summary scripts.

```sh
python3 -IB Demo/Benchmarks/build.py
```

Open `Build/Demo/benchmarks/index.html` locally. The [builder](Benchmarks/build.py) checks the six CSVs against their published digests. `make check-package` rebuilds from the source archive and compares all 208 items with the two summary scripts. On macOS, `make check-demo` also checks [links, readings, keyboard focus and narrow layouts](Benchmarks/check.js) in WebKit.

性能页在 v1.6.0 发布后加入主分支。请在含 [Benchmarks](Benchmarks) 目录的源码中运行上面的命令，或用 `make benchmarks-page`。双击生成的 `Build/Demo/benchmarks/index.html` 即可离线筛选。只需 Python 3.9 或更新版本的标准库。发布版 ZIP 中有六份 CSV 和复算脚本。

## How it works · 实现

[Samples.swift](Samples.swift) uses [OneclickReview](../Sources/OneclickReview) to compute 60 outcomes across five samples in two languages. It checks 160 UTF-16 ranges and all 12 combinations with a missing and repeated task. [build.py](build.py) checks the invitation in both app languages and embeds the results, icon, styles and script in one file. [review.js](review.js) selects a precomputed outcome and renders the drafts as plain text.

构建时用应用的审阅代码计算两种语言共 10 组示例的 60 种结果，核对 160 处 UTF-16 高亮范围和 12 种有调序冲突的组合。网页只在内存中切换预先生成的结果，示例中的网址显示为纯文本。发布目录另含 `.nojekyll` 和分享图片 `social-preview.png`。

## Check a change · 复核改动

On a Mac with recent WebKit, run `make check-demo`. It rebuilds the page and checks the 60 outcomes, 12 task warnings, sample edits and recovery in both light and dark mode, at desktop width and in a narrow window with a 32 px minimum font. [The checks](check.js) run offscreen and stay out of the public page.

在配有新版 WebKit 的 Mac 上运行 `make check-demo`。命令会在离屏窗口用两种外观检查所有勾选结果、任务提醒和微调恢复，同时检查窄窗口下的 32 像素最小字号。测试代码不随页面发布。

- Use the arrow keys, Home or End on the sample tabs. Tab to a checkbox and press Space. Check that the count, marks and reviewed text agree.
- Try **Undo**, **Redo** and **Reset**. With focus in the demo, use ⌘Z or Ctrl+Z to undo and add Shift to redo. Reset is reversible.
- Check both languages. Keep **15:00**, **$24.50** or **248.00 元**, `https://go.test/a` and **20°C**. Try all six mixed task choices. Use the location button, then toggle the focused box to clear the warning.
- Add the sentence and return with Esc. Verify focus, resume and undo. Redo, go back, change a checkbox and try both ways to resolve the difference. Switch languages and back. Reload the link to verify it opens that same example with fresh choices.
- Verify that the HTML, checksum, release and offline guide links all use the same version. Switch languages and check that **Mac app** opens the matching installation guide on the default branch. The v1.6.0 DMG was added after the tag.
- Try 32 px default text at a viewport width of 320 px. Check that the toolbar wraps and both amounts stay readable. Change tabs and confirm that the tab you just clicked stays under the pointer.

v1.6.0 的 DMG 在打标签后追加。切换语言，确认「Mac 应用」打开主分支中对应语言的安装说明。

在桌面和手机宽度下，检查键盘操作、勾选、重置与撤销。用两种语言分别保留时间、金额、原链接和温度。试遍六种混合调序，核对定位不会改变选择。添加示例句后返回，确认焦点、继续微调与撤销。改变勾选后分别试试恢复和放弃。刷新应停留在同一示例，清除之前的选择和微调。把默认字号调到 32 像素，在 320 像素宽的窗口确认工具栏能换行，标记不会遮住金额，切换示例时标签不会移位。
