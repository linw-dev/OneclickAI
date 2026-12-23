<p align="center"><img src="docs/images/app-icon.png" width="92" alt="OneclickAI 图标"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>修复粘贴后的断行，对比多份 AI 改写，逐处决定保留哪些修改。</strong></p>
<p align="center">原生 macOS 菜单栏应用 · 支持 macOS 和 Linux 的离线命令行与 Swift 库</p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/actions/workflows/verify.yml"><img src="https://github.com/linw-dev/OneclickAI/actions/workflows/verify.yml/badge.svg?branch=main" alt="macOS 与 Linux 验证状态"></a>
</p>
<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.2.0">v1.2.0 源码预览版</a> ·
  <a href="docs/CLI.md">命令行与 Swift</a> · <a href="docs/WORKFLOWS.md">工作流</a> ·
  <a href="docs/PERFORMANCE.md">性能实测</a> · <a href="PRIVACY.md">隐私说明</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/workbench-dark.png">
  <img src="docs/images/zh/workbench.png" width="100%" alt="工作台将从 PDF 复制的六行中英文修复为三行，保留段落之间的空行">
</picture>

从 PDF 复制一段文字，粘进工作台，右侧就会显示修复后的段落。想保留某个换行，按 **⇧⌘D** 逐处选择。整理重复的笔记时，试试**整理空格 → 逐行去重**。首次打开自带可编辑的双语示例，**本地工具无需账号、密钥、模型或辅助功能权限**。

## 快速开始

### Mac 应用

请使用新版 Apple Command Line Tools 或 Xcode 提供的 Swift 6 和 Make。应用面向 macOS 13 及以上版本，已随附 [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) 源码，构建时无需下载第三方依赖。

```sh
git clone --depth 1 --branch v1.2.0 https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
make run
```

也可以解压[发布页的源码 ZIP](https://github.com/linw-dev/OneclickAI/releases/tag/v1.2.0)，进入含 `Package.swift` 的目录运行 `make run`。命令会构建并打开使用本机临时签名的 `Build/OneclickAI.app`。本次只发布源码，尚无经过 Apple 公证的安装包。

从旧版升级前请阅读[钥匙串迁移说明](PRIVACY.md)。希望使用独立偏好设置试用时，可运行 `./script/build_and_run.sh --preview`。在**通用 → 界面语言**选择简体中文或英语，重启后生效。

### 命令行或 Swift

macOS 与 Linux 可以直接使用相同的离线工具。在源码目录运行下列命令，结果是 `green tea` 和 `茶` 两行。

```sh
make cli
printf ' green   tea\ngreen tea\n茶\n' | Build/bin/oneclick clean-spacing unique-lines
```

用 `oneclick --check` 只检查是否需要调整，不输出正文。Swift 项目可引入 `OneclickCore`，调用 `try TextPipeline([.cleanSpacing, .uniqueLines]).apply(to: text)`。[安装、退出码与 SwiftPM 接入方法](docs/CLI.md) · [可运行的 Swift 示例](Examples/OfflineDemo.swift)

## 只接受想要的改动

一段通知润色后，措辞更顺了，开会时间却从三点变成了四点。**取消勾选最后一处**，就能保留新措辞和原定时间。右侧显示将要复制的全文。点**用作原文**可以继续编辑，点**撤销**可以恢复替换前的输入。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/review-dark.png">
  <img src="docs/images/zh/review.png" width="100%" alt="审阅列出两处建议，可保留措辞调整并取消把三点改为四点的建议">
</picture>

审阅在本机进行，适用于已经完成、原文与结果各不超过 128 KiB 的文本。改动较多时会分组。更长的文档仍可使用本地工具。关闭窗口后工作台草稿会丢弃。

<details>
<summary><strong>保存常用组合，或直接定位 JSON 错误</strong></summary>

点**组合**选择步骤。在每个步骤的菜单里可以调整顺序、移除步骤。支持收藏一组常用操作，也可以复制等效的命令行指令。每次预览都从原文重新计算。

<img src="docs/images/zh/pipeline.png" width="100%" alt="整理空格后再逐行去重，把五行内容整理成三行">

**格式化 JSON** 单独运行，保留键序、重复键、转义写法和 `1e9000` 这样的数字原文。试着输入 `{"items":[1,2,]}`，点**定位到原文**，删除已选中的多余逗号即可看到格式化结果。

<img src="docs/images/zh/json-error.png" width="100%" alt="JSON 第 2 行第 17 列出错，可以定位到原文中的多余逗号">
</details>

## 文字会发到哪里

| 使用方式 | 如何操作 | 数据去向 |
| --- | --- | --- |
| 本地工具 | 输入、粘贴，或在支持的应用中点**服务 → 用 OneclickAI 打开选中文本** | 在本机处理。系统服务只导入选区副本，不会发出请求或改动原文 |
| 本机 AI | 选择 Agent 后按 **⌘↩** | Apple 本机 Foundation Models 会话。模型不可用时禁止运行，不会转发给供应商 |
| 供应商 AI | 在工作台选定一个供应商，按 **⌘↩** | 仅该配置收到处理后的文字、提示词和模型参数 |
| HTTP 工作流 | 先试[离线示例](docs/WORKFLOWS.md)，再配置请求和响应字段 | 本地预览不联网。实际请求会把请求头和渲染后的请求体发送到指定 URL |

本机 AI 需要兼容的 Apple Silicon Mac、macOS 26 或更高版本、包含 Foundation Models SDK 的构建，以及可用的 Apple 智能模型。两种 AI 模式的输入上限为 12,000 个字符，模型本身的上下文可能更短。工作台不写历史。

### 在原来的编辑器里使用

在其他应用中选中文字，点菜单栏的星光图标，再选择操作。跨应用读取和写回需要辅助功能权限。本地工具会先预览，新安装时 Agent 和工作流也默认先展示浮窗。可选择复制、增添或回填替换。目标应用或选区变化时，程序可能会阻止写回。

<p align="center"><img src="docs/images/zh/comparison.png" width="566" alt="浮窗里的两份示例译文，可选择采用哪份结果，再追问、复制、增添或回填"></p>

**顺序模式**按优先级逐个尝试可用供应商。**并发比较**仅用于浮窗审阅，去重后的配置会排队，同时最多发出 2 至 4 个请求，默认采用首先成功的结果。多个服务可能收到同一段文字。追问会再次发送处理后的原文、当前结果和新指令。

<details>
<summary><strong>连接供应商、限制 Agent 的发送范围和设置快捷键</strong></summary>

<img src="docs/images/zh/provider.png" width="100%" alt="供应商配置中有模型查询、钥匙串保存、连接测试和明文 HTTP 提醒">

1. 打开**供应商**，核对 Base URL 和模型 ID。需要鉴权时使用**保存到钥匙串**。新安装时 22 个可编辑的预置配置全部关闭。
2. **查询模型**会使用已保存的凭据向同源地址发出一次 GET，不发送草稿。也可以手动填写模型 ID。**测试连接**只发送一次固定的 `ping`，可能计费。
3. 打开**启用此供应商**。Agent 默认包含所有已启用的供应商。选择**仅保留此供应商**后，今后新启用的供应商也不会自动加入。使用快捷键前请核对发送范围。

客户端使用 OpenAI 兼容的 Chat Completions 协议。预置包括 Ollama、vLLM、CLIProxyAPI、OpenAI、Azure OpenAI、DeepSeek、OpenRouter、Groq、Qwen 等。请核对实际地址、模型、协议和功能支持，部分服务需要兼容网关。瞬时错误时每个供应商最多重试两次。HTTP 400 后的兼容性尝试可能再次发送原文。

可以调整提示词、供应商参数覆盖、快捷键和按应用区分的完成动作。单按 Fn 可能需要输入监控权限。不配置全局快捷键也能通过菜单操作。
</details>

## 键盘操作与隐私

<img align="right" src="docs/images/zh/menu.png" width="196" alt="开启历史后的菜单栏示例，包含本地工具与七日趋势">

| OneclickAI 位于前台时 | 操作 |
| --- | --- |
| **⌘1** / **⌘,** | 打开工作台 / 打开设置 |
| **⇧⌘D** | 逐处审阅已完成的结果 |
| **⇧⌘C** | 复制结果或审阅后的文本 |
| **⌘↩** | 运行当前选择的 AI 模式 |
| **⌘F** | 在支持查找的设置列表中搜索 |

新安装时历史记录默认关闭。开启后最多保留最近 100 条跨应用 Agent 或工作流成功记录，包括原文和结果。可以搜索，也可在工作台重新打开结果。暂停不会删除之前的记录。

供应商密钥和工作流请求头值保存在钥匙串。URL、提示词、模板和已开启的历史保存在偏好设置中，请勿在这些字段放入密钥。全文变量可能发送选区之外的内容，剪贴板工具可能保留临时副本。[数据流与权限说明](PRIVACY.md) · [私密报告漏洞](SECURITY.md)

<br clear="right">

## Apple Silicon 实测

| 本机操作 | v1.1.0 | v1.2.0 | 提速 |
| --- | ---: | ---: | ---: |
| 解码 50 KiB 结构化回复，2,048 帧 | 985.63 毫秒 | 6.88 毫秒 | **143.2 倍** |
| 同内容普通文本流 | 5.06 毫秒 | 5.02 毫秒 | 1.01 倍 |
| 格式化 305,001 字节 JSON | 5.99 毫秒 | 0.86 毫秒 | 6.95 倍 |
| 整理一万行空格 | 13.67 毫秒 | 2.25 毫秒 | 6.08 倍 |

同一台 Mac 连测三轮。所有流式预览帧和文本工具样例均核对了输出。用时不含模型生成、网络等待和界面绘制。[原始数据、限制与复现命令](docs/PERFORMANCE.md)

## 构建与贡献

```sh
make test check-cli check-package    # macOS 与 Linux
make verify integration              # macOS 应用和本机 HTTP 回环
make universal                       # 在支持双架构的 Mac SDK 上生成 arm64 + x86_64 应用
```

应用测试建议使用 macOS 14+ 和 Swift Testing。图片来自真实界面，内容和模型回复均为虚构示例。[参与贡献](CONTRIBUTING.md) · [提交问题或建议](https://github.com/linw-dev/OneclickAI/issues/new/choose) · [更新记录](CHANGELOG.md) · [发布检查](docs/RELEASE_CHECKLIST.md) · [致谢](ACKNOWLEDGEMENTS.md) · [第三方许可](Sources/OneclickAI/Resources/ThirdPartyNotices.txt) · [MIT](LICENSE)
