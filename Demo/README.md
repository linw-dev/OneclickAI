# Try OneclickAI · 试用 OneclickAI

**[Try the Mac action palette · English](https://linw-dev.github.io/OneclickAI/#en)** · **[试用 Mac 动作面板 · 中文](https://linw-dev.github.io/OneclickAI/#zh)** · [Install on Mac](../README.md#mac-app) · [安装与授权](../README_ZH.md#mac-应用)

## From selection to result · 从选中文字到写回

**Try the Mac action palette**

1. Start with the highlighted sample. Choose **Translate**, **Polish**, **Summarize** or **Explain code** from the action list. Click the sparkle to focus the suggested action, then use **↑** or **↓** and **Return**. Press **Esc** to return to the list.
2. Inspect the result in the floating panel. Try **Replace** to see the text change, then undo and try **Append** to keep the original alongside the result.
3. Choose **Look up ticket** to simulate an HTTP workflow. The preview shows the title in `data.title`. Replace and Append use the link in `data.url`.
4. Try **Copy**. This browser demo simulates the action. It uses fictional text and preset replies, with no access to your clipboard, other apps or an AI service.

**试用 Mac 动作面板**

1. 从示例中高亮的文字开始，在动作列表选择**翻译**、**润色**、**总结**或**代码解释**。点星光图标聚焦推荐动作，用 **↑** 或 **↓** 选择，按回车运行。按 **Esc** 返回列表。
2. 在浮窗中核对结果。试试**回填替换**，再撤销，改用**增添**，看看原文和结果如何同时保留。
3. 点**查询工单**模拟 HTTP 工作流。预览使用 `data.title` 的标题，替换和增添使用 `data.url` 的链接。
4. 试试**复制**。网页只模拟操作，使用虚构文字和预设回复，不读写剪贴板，不访问其他应用，也不调用模型。

To process your own selection, install the Mac app from the universal DMG, set up a provider or an HTTP workflow, then grant Accessibility access. Select text and press **⌃⇧Space**. The browser demo also supports keys **1–5** in the list if the running Mac app captures the shortcut. The preview uses an ad hoc signature and has no Apple notarization. See the installation guide above.

要处理自己的选区，请按上方安装指南下载 Mac 通用 DMG，配置供应商或 HTTP 工作流并开启辅助功能权限。选中文字后按 **⌃⇧空格** 调出动作面板。若已运行的 Mac 应用接管了快捷键，可以在网页示例列表中按 **1–5**。预览版使用临时签名，未经 Apple 公证。

## Separate HTML reviewer · 独立 HTML 审阅器

[Try the meeting](https://linw-dev.github.io/OneclickAI/#en/meeting) · [试试会议通知](https://linw-dev.github.io/OneclickAI/#zh/meeting) · [Review your own files offline · 离线审阅自己的文件](../Portable/README.md)

These examples show the separate browser tool for comparing two drafts. The Mac app retired its text workbench in v1.7.0.

下面的例子演示如何用独立的浏览器工具对比两份草稿。Mac 应用已于 v1.7.0 移除文本工作台。

All five examples use fictional drafts. Try the meeting first. Uncheck the move to **16:00** to keep **15:00** and accept the new wording. In the [temperature example](https://linw-dev.github.io/OneclickAI/#en/units), the digits stay the same but **20°C** becomes **20°F**.

会议、金额、链接、单位和调序五组示例均为虚构。先取消勾选会议时间的改动，保留原定的 **15:00**，采用新措辞。再试试[温度示例](https://linw-dev.github.io/OneclickAI/#zh/units)，数字没变，**20°C** 却变成了 **20°F**。

### Find a missing task · 找回漏掉的任务

1. Open [Tasks](https://linw-dev.github.io/OneclickAI/#en/tasks). The revision moves **Seating** to 09:00.
2. Uncheck 09:00. Now **Lights** appears twice and **Seating** is missing.
3. Choose **Check 09:00**. The page moves focus to that checkbox. Press Space or tap the checkbox to restore all three tasks. Undo brings back the warning.

打开[调序示例](https://linw-dev.github.io/OneclickAI/#zh/tasks)。修订稿把「座位」调到 09:00。取消勾选这一行后，「灯光」出现了两次，「座位」却消失了。点**核对 09:00**，焦点会回到该行，勾选由你决定。按空格或点选复选框，三个任务就都回来了。撤销一次可以重现提醒。

### Resume a final edit · 继续微调成稿

In the meeting example, keep **15:00** and choose **Edit final text**. Switch the reference between **Original** and **Revision**. Choose **Add a sentence** to ask for sketches. Press Esc and select **Resume edit**. You can still undo the sentence. The review has a separate undo history.

If you change a checkbox after adding the sentence, choose **Review edit**. Compare **Current choices** with **Your edit**. **Restore choices** resumes the version you edited. **Discard edit** starts again with your current choices. Go back to keep both versions for now.

保留原定会议时间 **15:00** 后点**微调成稿**。切换原稿和修订稿作为对照，点**加一句话**提醒大家带上草图。按 Esc 返回，再点**继续微调**，仍可撤销刚加的句子。审阅和微调各自撤销。

如果加句子后改了勾选，点**查看微调**即可对照当前勾选和微调稿。点**恢复勾选**回到微调时的版本，或点**放弃微调**按当前勾选重新开始。直接返回可暂时保留两版。

Each sample offers one preset sentence. To work with your own drafts, download the [offline reviewer](../Portable/README.md), [verify the HTML file](../Portable/README.md#check-the-download--核对下载文件) and open it from disk in a desktop browser.

每个审阅示例都提供一句预设文字。想对比自己的两份草稿，请下载[离线审阅页](../Portable/README.md)，[核对下载文件](../Portable/README.md#check-the-download--核对下载文件)，再用桌面浏览器打开本机的 HTML。

## Build the demo · 构建演示页

From the repository root, use Swift 6, Python 3 and Make on macOS or Linux.

```sh
make demo
```

Open `Build/Demo/index.html` in a browser. The Mac demo follows the browser language unless you choose `#en` or `#zh`. Append `/meeting`, `/price`, `/link`, `/units` or `/tasks` to open a reviewer sample directly. Each sample keeps its choices, history and optional sentence in memory separately for each language. Reload to start over.

构建后双击 `Build/Demo/index.html` 即可离线运行。首页默认打开 Mac 演示，用地址末尾的 `#zh` 或 `#en` 指定语言。再加 `/meeting`、`/price`、`/link`、`/units` 或 `/tasks` 直达对应的审阅示例。链接不含你的勾选。切换语言和示例时，各自的选择、审阅记录和已添加的句子都保留在内存里，刷新后重置。[隐私说明](../PRIVACY.md)

## Explore the timings · 查看性能实测

[Historical benchmarks](https://linw-dev.github.io/OneclickAI/benchmarks/#en) · [历史性能数据](https://linw-dev.github.io/OneclickAI/benchmarks/#zh) · [Report and data · 报告和数据](../docs/PERFORMANCE.md)

The measurements compare v1.5.0 and a v1.6.0 candidate. Import and preview timings cover the retired Mac workbench. For the current menu, see the separate [offscreen benchmark](../Tests/OneclickAITests/StatusMenuBenchmark.swift).

这些数据对比 v1.5.0 与 v1.6.0 候选版。换稿和预览耗时来自已移除的 Mac 文本工作台。当前菜单栏有独立的[离屏测试](../Tests/OneclickAITests/StatusMenuBenchmark.swift)。

Search for `review_link_unicode_start` in either language. Select the Swift comparison, then follow **CLI pipe** to see what changes when a process also reads both drafts and writes the result. **Link to this case** gives you a bookmark with the language and public ID. Search terms and sort order stay in the tab. Use **Enter** on a task to move to the details. **Esc** returns to the list. In the readings, **Esc** closes the tables first.

在搜索框输入「价格」或 `review_price_percent`，点**展开本项读数**核对五轮结果。比较两列中位数时，用时增加约 5 微秒。多出的一处勾选可以让你单独保留百分比。用**本项链接**分享这一项，只带语言和指标编号，不含搜索词和排序方式。用键盘选中一项后按 **Enter** 查看详情，按 **Esc** 返回列表。焦点在读数表内时，先按 **Esc** 收起表格。

From a checkout that includes [the viewer sources](Benchmarks), `make demo` builds both pages. To build only the timings, use Python 3.9 or later with no external dependencies. The v1.9.2 source ZIP includes the viewer, the v1.6.0 measurements and the summary scripts.

```sh
python3 -IB Demo/Benchmarks/build.py
```

Open `Build/Demo/benchmarks/index.html` locally. The [builder](Benchmarks/build.py) checks the six CSVs against their published digests. `make check-package` rebuilds from the source archive and compares all 208 items with the two summary scripts. On macOS, `make check-demo` also checks [links, readings, keyboard focus and narrow layouts](Benchmarks/check.js) in WebKit.

性能页在 v1.6.0 发布后加入主分支。请在含 [Benchmarks](Benchmarks) 目录的源码中运行上面的命令，或用 `make benchmarks-page`。双击生成的 `Build/Demo/benchmarks/index.html` 即可离线筛选。只需 Python 3.9 或更新版本的标准库。v1.9.2 源码包中有性能页、v1.6.0 的六份 CSV 和复算脚本。

## How it works · 实现

[build.py](build.py) bundles the Mac simulation and the HTML reviewer samples in one page. For the reviewer, [Samples.swift](Samples.swift) uses [OneclickReview](../Sources/OneclickReview) to compute 60 outcomes across five samples in two languages. It checks 160 UTF-16 ranges and all 12 combinations with a missing and repeated task. [review.js](review.js) selects a precomputed outcome and renders the drafts as plain text.

构建脚本把 Mac 操作模拟和 HTML 审阅示例打包到同一个页面。审阅示例由独立的 `OneclickReview` 库预先计算两种语言共 60 种结果，核对 160 处 UTF-16 高亮范围和 12 种有调序冲突的组合。网页在内存中切换结果，示例中的网址显示为纯文本。

## Check a change · 复核改动

On a Mac with recent WebKit, run `make check-demo`. It rebuilds the page and checks the 60 outcomes, 12 task warnings, sample edits and recovery in both light and dark mode, at desktop width and in a narrow window with a 32 px minimum font. [The checks](check.js) run offscreen and stay out of the public page.

在配有新版 WebKit 的 Mac 上运行 `make check-demo`。命令会在离屏窗口用两种外观检查所有勾选结果、任务提醒和微调恢复，同时检查窄窗口下的 32 像素最小字号。测试代码不随页面发布。

- Open `#en` and `#zh`. Check action list navigation with the keyboard, four AI actions and sample HTTP mapping, the result panel, simulated Copy, Replace, Append and undo. Verify that the DMG link opens the Mac download and the HTML link opens the standalone reviewer download.
- Open `#en/meeting` or `#zh/meeting`. Use the arrow keys, Home or End on the sample tabs. Tab to a checkbox and press Space. Check that the count, marks and reviewed text agree.
- Try **Undo**, **Redo** and **Reset**. With focus in the demo, use ⌘Z or Ctrl+Z to undo and add Shift to redo. Reset is reversible.
- Check both languages. Keep **15:00**, **$24.50** or **248.00 元**, `https://go.test/a` and **20°C**. Try all six mixed task choices. Use the location button, then toggle the focused box to clear the warning.
- Add the sentence and return with Esc. Verify focus, resume and undo. Redo, go back, change a checkbox and try both ways to resolve the difference. Switch languages and back. Reload the link to verify it opens that same example with fresh choices.
- Verify that the HTML, checksum and release links all use the same version. Check the offline guide and switch languages to confirm that the Mac installation instructions follow the selected language.
- Try 32 px default text at a viewport width of 320 px. Check that the toolbar wraps and both amounts stay readable. Change tabs and confirm that the tab you just clicked stays under the pointer.

从 `#zh` 和 `#en` 进入 Mac 演示，检查动作列表的键盘导航、四种 AI 动作和 HTTP 示例映射、浮窗、模拟复制、回填替换、增添和撤销。确认 DMG、HTML 和校验文件属于同一版本，安装说明使用当前语言。

在桌面和手机宽度下，检查键盘操作、勾选、重置与撤销。用两种语言分别保留时间、金额、原链接和温度。试遍六种混合调序，核对定位不会改变选择。添加示例句后返回，确认焦点、继续微调与撤销。改变勾选后分别试试恢复和放弃。刷新应停留在同一示例，清除之前的选择和微调。把默认字号调到 32 像素，在 320 像素宽的窗口确认工具栏能换行，标记不会遮住金额，切换示例时标签不会移位。
