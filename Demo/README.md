# Try draft review · 试用草稿审阅

[English sample](https://linw-dev.github.io/OneclickAI/#en) · [中文示例](https://linw-dev.github.io/OneclickAI/#zh) · [Swift API](../docs/CLI.md#review-two-drafts--对比两份草稿)

A rewrite moves a meeting from **15:00** to **16:00**. Uncheck the time change and keep the new wording. Try the quote and link too. Every example is fictional. To compare your own drafts, use the [Mac app](../README.md#start-here) or [OneclickReview](../Sources/OneclickReview).

取消勾选时间改动，保留原定的 **15:00**。也可以试试金额和链接。网页只提供虚构示例。要对比自己的文字，请使用 [Mac 应用](../README_ZH.md#快速开始)或 Swift 库。

## Run offline · 离线运行

From the repository root, use Swift 6, Python 3 and Make on macOS or Linux.

```sh
make demo
```

Open `Build/Demo/index.html` in a browser. Everything needed for review is in that file. The language follows the browser unless you choose `#en` or `#zh`. The page keeps decisions in memory for each example and language. Reload to start over.

从项目根目录构建后，双击 `Build/Demo/index.html` 即可离线运行。无需服务器、包管理器、模型或账号。切换语言或示例会保留本页的选择，刷新后重置。[隐私说明](../PRIVACY.md)

## How it works · 实现

[Samples.swift](Samples.swift) compiles with the same review sources as the app. It checks both drafts and the UTF-16 highlight ranges of all 36 outcomes. [build.py](build.py) checks the invitation against both app languages and embeds the results, icon, styles and script in a single page. [review.js](review.js) selects the precomputed outcome. It renders the text and links as text nodes.

构建时用应用的审阅代码计算 6 组示例共 36 种结果，核对每一处 UTF-16 高亮范围。网页只在内存中选择已生成的结果，示例网址不会打开。发布目录另含 `.nojekyll` 和分享图片 `social-preview.png`。

## Check a change · 复核改动

- Use the arrow keys, Home or End on the sample tabs. Tab to a checkbox and press Space. Check that the count, word marks and reviewed text agree.
- Try **Undo**, **Redo** and **Reset**. With focus in the demo, use ⌘Z or Ctrl+Z to undo and add Shift to redo. Reset is reversible.
- Check both languages on a narrow screen. Keep **15:00**, **$24.50** or **248.00 元**, and `https://go.test/a`. Check that switching languages keeps the choices separate.
- Set the browser’s default font to 32 px and try a 320 px viewport. Check that the toolbar wraps and the flag leaves both amounts readable.

在桌面和手机宽度下，检查勾选、键盘操作、撤销和重做。重置也可以撤销。用两种语言分别保留时间、金额和原链接，再切换回来核对成稿。把浏览器默认字号调到 32 像素，在 320 像素宽的窗口确认工具栏能换行，标记不会遮住金额。
