# Try draft review · 试用草稿审阅

[English sample](https://linw-dev.github.io/OneclickAI/#en) · [中文示例](https://linw-dev.github.io/OneclickAI/#zh) · [Command line](../docs/CLI.md#read-two-text-files--读取两份文本文件) · [Swift API](../docs/CLI.md#review-two-drafts--对比两份草稿)

A rewrite moves a meeting from **15:00** to **16:00**. Uncheck the time change and keep the new wording. In the [temperature example](https://linw-dev.github.io/OneclickAI/#en/units), the digits stay the same but **20°C** becomes **20°F**. Keep the original temperature with one click. All four examples are fictional. To compare your own drafts, use the [Mac app](../README.md#start-here), [CLI](../docs/CLI.md#review-from-a-pipe--在命令行对比两稿) or [OneclickReview](../Sources/OneclickReview).

取消勾选时间改动，保留原定的 **15:00**。再试试[温度示例](https://linw-dev.github.io/OneclickAI/#zh/units)，数字没变，**20°C** 却变成了 **20°F**。取消勾选，温度就会连同单位一起保留。会议、报价、链接和温度四份草稿均为虚构。要对比自己的文字，请使用 [Mac 应用](../README_ZH.md#快速开始)、[命令行](../docs/CLI.md#review-from-a-pipe--在命令行对比两稿)或 Swift 库。

## Try one last edit · 微调成稿

With **15:00** back in place, choose **Edit final text**. Switch the reference between **Original** and **Revision**. Choose **Add a sentence** to ask everyone to bring their latest sketches. Undo and redo this line, then press Esc or go back. The sample line disappears. Your review choices and their undo history are still there.

保留 **15:00** 后点**微调成稿**，切换原稿和修订稿作为对照。点**加一句话**，提醒大家带上最新的草图。试试撤销和重做。按 Esc 或点返回后，示例句会消失，之前的审阅选择和撤销记录都会保留。

This step needs a browser that supports native dialogs. It offers one preset sentence per example. To type your own text, press **⇧⌘E** during review in the Mac app.

这一步需要浏览器支持原生对话框。网页每个示例只提供一句预设文字。要自由编辑，请在 Mac 应用的审阅界面按 **⇧⌘E**。

## Run offline · 离线运行

From the repository root, use Swift 6, Python 3 and Make on macOS or Linux.

```sh
make demo
```

Open `Build/Demo/index.html` in a browser. Everything needed for review is in that file. The language follows the browser unless you choose `#en` or `#zh`. Append `/price`, `/link` or `/units` to open a particular example. The address records only the language and example. Your choices and undo history stay in memory, separately for each example in each language. Reload to start over.

从项目根目录构建后，双击 `Build/Demo/index.html` 即可离线运行。无需服务器、包管理器、模型或账号。地址末尾的 `#zh` 或 `#en` 指定语言，再加 `/price`、`/link` 或 `/units` 即可直达对应示例。链接不含你的选择。切换语言或示例时，各自的选择和撤销记录都保留在内存里，刷新后重置。[隐私说明](../PRIVACY.md)

## How it works · 实现

[Samples.swift](Samples.swift) compiles with the same review sources as the app. It checks both drafts and the UTF-16 highlight ranges of all 44 outcomes. [build.py](build.py) checks the invitation against both app languages and embeds the results, icon, styles and script in a single page. [review.js](review.js) selects the precomputed outcome. It renders the text and links as text nodes.

构建时用应用的审阅代码计算两种语言的 8 组示例共 44 种结果，核对 112 处 UTF-16 高亮范围。网页只在内存中选择已生成的结果，示例网址不会打开。发布目录另含 `.nojekyll` 和分享图片 `social-preview.png`。

## Check a change · 复核改动

- Use the arrow keys, Home or End on the sample tabs. Tab to a checkbox and press Space. Check that the count, word marks and reviewed text agree.
- Try **Undo**, **Redo** and **Reset**. With focus in the demo, use ⌘Z or Ctrl+Z to undo and add Shift to redo. Reset is reversible.
- Open **Edit final text**, switch the reference, and add a line. Check that undo affects only that line and that returning restores focus to the same button. Open the editor again and verify that the line is gone.
- Check both languages on a narrow screen. Keep **15:00**, **$24.50** or **248.00 元**, and `https://go.test/a`. Keep **20°C** in the units example, switch languages and check that the choices stay separate. Reload the link to verify it opens that same example with fresh choices.
- Set the browser’s default font to 32 px and try a 320 px viewport. Check that the toolbar wraps and the flag leaves both amounts readable. Change tabs and confirm that the tab you just clicked stays under the pointer.

在桌面和手机宽度下，检查勾选、键盘操作、撤销和重做。重置也可以撤销。用两种语言分别保留时间、金额、原链接和温度。切换后再返回，核对成稿。刷新链接应停留在对应示例，所有改动重新勾选。微调成稿时试着切换对照和撤销示例句。返回后确认焦点回到原来的按钮，重新打开时不会残留示例句。把浏览器默认字号调到 32 像素，在 320 像素宽的窗口确认工具栏能换行，标记不会遮住金额，切换示例时标签不会移位。
