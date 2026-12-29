<p align="center"><img src="docs/images/app-icon.png" width="78" alt="OneclickAI 图标"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>在 Mac 上选中文字，从菜单栏翻译、润色或运行工作流。</strong></p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-macOS-universal-adhoc.dmg"><img src="docs/images/zh/download-macos.svg" width="226" alt="下载 macOS 版 OneclickAI（DMG）"></a><br>
  Apple Silicon 与 Intel · <strong>未公证预览版</strong><br>
  <a href="#mac-应用">首次打开指南</a> · <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-macOS-universal-adhoc.dmg.sha256">SHA-256</a>
</p>
<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.7.1">v1.7.1 发布说明</a> ·
  <a href="#离线审阅页">浏览器离线版</a> · <a href="#命令行与-swift">命令行与 Swift</a> ·
  <a href="https://linw-dev.github.io/OneclickAI/benchmarks/#zh">性能实测</a> · <a href="PRIVACY.md#中文说明">隐私说明</a>
</p>

在编辑器里选中一段文字，通过菜单栏或快捷键运行 Agent 或 HTTP 工作流。在原文旁预览结果，再决定复制、增添还是回填替换。

**无需授权或 API Key 就能练习。** 打开**通用 → 结果窗口 → 用示例试一试**。用 **⌥↑ / ⌥↓** 浏览两个候选结果，按**空格**采用，按住 **⌘** 查看快捷键。

<p align="center"><img src="docs/images/zh/keyboard-sample.png" width="460" alt="用示例练习选择候选结果，查看复制、增添和回填替换的快捷键。"></p>

## 快速开始

### Mac 应用

**[下载 macOS 版 v1.7.1](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-macOS-universal-adhoc.dmg)** · DMG · Apple Silicon 和 Intel · 面向 macOS 13 及以上版本。无需编译或安装 Xcode。

**这是未公证的预览版。** 应用使用临时签名，没有 Developer ID 签名，macOS 可能会阻止首次打开。若从旧版升级，请先保存草稿、退出应用并阅读[迁移说明](PRIVACY.md#哪些数据保存在本机)。此版本会沿用常规源码构建版的设置。需要对比两份草稿时，可以使用[离线审阅页](#离线审阅页)或[命令行](#命令行与-swift)。

1. 确认下载来源可信并核对文件，打开 DMG，把 **OneclickAI** 拖到 **Applications（应用程序）**。
2. 推出磁盘映像，从「应用程序」启动 **OneclickAI**。首次启动进入**通用**页。以后点菜单栏的星光图标，再点**打开设置**即可返回。
3. 如果 macOS 仅提示无法验证开发者或无法检查恶意软件，请先关闭提示。确认信任这份应用且设备允许时，前往**系统设置 → 隐私与安全性**，找到 OneclickAI，点**仍要打开**并按提示确认。[Apple 说明](https://support.apple.com/zh-cn/102445)

如提示文件损坏、含恶意软件、会损害电脑，或设备策略禁止打开，请停止安装。保持 Gatekeeper 开启。也可以使用[离线审阅页](#离线审阅页)。

**跨应用读取选区和写回需要辅助功能权限。** 首次启动时可在引导中点**暂时跳过**或按 **Esc**，先用示例练习。之后可在**通用 → 权限与状态**中授权。普通组合键无需输入监控权限。

<details>
<summary><strong>如何处理其他应用里的选中文字</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/first-launch-dark.png">
  <img src="docs/images/zh/first-launch.png" width="496" alt="首次启动时，可选择暂时跳过或请求辅助功能权限。">
</picture>

点**请求辅助功能权限**。如果系统未弹窗，点**打开系统设置**。OneclickAI 的浮窗会在系统设置旁显示，切换到其他应用时隐藏。

- **macOS 27.3 及以上**。在「系统与App保护覆盖」中点 **＋ → 最近请求 → OneclickAI**。已有条目就点开它。点**选取App**，仅添加需要处理文字的应用。如果没有最近请求，点**选取App…**，把浮窗图标拖进文件选择器。也可点**复制应用路径**，在文件选择器按 ⇧⌘G 后粘贴路径。
- **较早版本**。在「辅助功能」中打开 OneclickAI 旁的开关。若列表中没有它，将浮窗图标拖入列表。如果系统不接受拖放，点 **＋** 再选取应用。

<img src="docs/images/zh/coach-modern.png" width="300" alt="新版系统中从最近请求添加，再选择允许访问的应用。"> <img src="docs/images/zh/coach-legacy.png" width="300" alt="较早系统中将图标拖入辅助功能列表。">

**开关已开，仍显示未授权？** 升级临时签名版后，macOS 可能仍保留旧副本的[授权记录](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)。先保存编辑中的内容，从菜单栏的星光图标点「退出应用」，再从「应用程序」启动。若仍未授权，再次退出，推出安装磁盘映像。在「辅助功能」列表中选中 **OneclickAI**，点 **−** 移除该条目。点 **＋**，按 **⇧⌘G**，输入 `/Applications/OneclickAI.app`，添加并打开开关。重新打开应用，查看「通用 → 权限与状态」。无需重置其他应用的权限。

请在系统中确认授权。返回 OneclickAI 会自动检查，也可点**重新检查**。

</details>

<details>
<summary><strong>为单按 Fn 的快捷键设置输入监控</strong></summary>

只有**单按 Fn** 的快捷键才可能需要这项权限。启用 Fn 单键规则后，前往**通用 → 权限与状态 → 监控键盘输入**。

1. 尚未授权时，点**请求权限**或**打开系统设置**。「系统设置」旁会出现输入监控引导浮窗。
2. 在输入监控列表中打开 **OneclickAI** 旁的开关。若列表里没有它，将浮窗里的应用图标拖入列表。如果系统不接受拖放，先在浮窗中点**复制应用路径**，再点系统设置中的 **＋**，按 **⇧⌘G** 粘贴路径，添加应用并打开开关。
3. 按系统提示确认，OneclickAI 会自动刷新权限状态。如果 macOS 提示退出并重新打开应用，请按提示操作。

<img src="docs/images/zh/coach-input.png" width="300" alt="输入监控引导浮窗中有可拖动的 OneclickAI 图标和复制应用路径按钮。">

</details>

<details>
<summary><strong>核对 DMG 的 SHA-256</strong></summary>

把 [校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-macOS-universal-adhoc.dmg.sha256) 与 DMG 放在同一文件夹。若保留了原文件名，在这个文件夹的终端中运行下列命令。应看到文件名和 `OK`。如果结果不匹配，请勿打开。校验值只能核对内容是否一致，请另外确认发布来源。

```sh
shasum -a 256 -c OneclickAI-1.7.1-macOS-universal-adhoc.dmg.sha256
```

</details>

<details>
<summary><strong>可选 · 从源码构建</strong></summary>

请使用新版 Apple Command Line Tools 或 Xcode 提供的 Swift 6 和 Make。已随附 [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) 源码，构建时无需下载第三方依赖。如需用独立设置试用，把下面的 `make run` 换成 `./script/build_and_run.sh --preview`。这两条命令都会以 `--settings` 启动应用，打开「通用」页。

```sh
git clone https://github.com/linw-dev/OneclickAI.git &&
cd OneclickAI &&
git switch --detach v1.7.1 &&
make run
```

也可以下载[源码 ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-source.zip) 和 [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-source.zip.sha256)。[校验下载文件](docs/CLI.md#get-the-source--获取源码)后解压，进入含 `Package.swift` 的目录运行 `make run`。命令会构建并打开使用本机临时签名的 `Build/OneclickAI.app`。

</details>

### 智能停靠与键盘操作

打开**通用 → 结果窗口 → 用示例试一试**。无需授权、供应商或 API Key。复制会更新剪贴板，追问、回填替换和增添只显示模拟反馈。

- 智能停靠按唤起时的指针位置选择一条边。可在 Agent 页指定哪个按钮离指针更近，在**通用 → 结果窗口 → 操作按钮布局**切换为底栏或左侧竖排。
- 浮窗显示时按 **⌃⇧J** 聚焦。开启**键盘优先**后，用快捷键调用并展示浮窗时会自动聚焦。按住 **⌘** 查看提示。
- **⇧⌘C** 复制当前结果，**⌥⌘↩** 替换，**⇧⌘↩** 增添。这三个动作和聚焦键都可以重新设置。生成中可以复制已有内容，写回前请等生成结束或明确点停止。
- **Tab** 和 **⇧Tab** 选择操作，**空格**执行。用 **⌥↑ / ⌥↓** 浏览其他候选结果，按**空格**采用。
- **/** 开始追问。输入框内按回车提交，按 **Esc** 收起并保留草稿。再按 **Esc** 离开浮窗，置顶时保留窗口。

<details>
<summary>查看快捷键设置</summary>

<p align="center"><img src="docs/images/zh/result-settings.png" width="100%" alt="结果窗口设置中的键盘优先、快捷键与本地示例入口。"></p>

</details>

### 菜单栏快捷操作（当前源码）

**已发布的 v1.7.1 仍使用原面板。** 从本分支构建后，点菜单栏星光图标打开扇形菜单。右键点图标或点扇形中央的应用图标，仍可打开下方的详情面板。

<p align="center"><img src="docs/images/zh/fan.png" width="378" alt="扇形菜单显示当前应用、完成动作和五个快捷入口。"> <img src="docs/images/zh/commands-dark.png" width="378" alt="使用键盘搜索 Agent 和工作流。"></p>

- **鼠标**　点击扇叶，或按住菜单栏图标滑向目标后松开。滑出扇叶或移回图标松开即可取消。未配置服务时，中心操作会带你去设置。
- **键盘**　用左右键选择扇叶，回车执行。直接打字、按 **/**、**⌘F** 或点「更多」进入搜索。用上下键选择并按回车，或按列表提示的 **⌘数字**。**Esc** 返回扇形菜单，再按一次关闭。
- **固定方向**　点开详情可给应用指定首选 Agent。临时执行一次其他操作不会重新排列扇叶。HTTP 工作流从搜索列表中明确选择。打开菜单和搜索都不会读取选区或发送文字。
- **记录与设置**　下方时钟可打开历史记录，划线的眼睛表示暂停记录。右键点星光图标可切换记录、查看趋势、修改完成动作或退出。

### 在原来的编辑器里使用

<img align="right" src="docs/images/zh/menu-empty.png" width="235" alt="尚未配置供应商、历史记录关闭时的菜单栏界面。">

1. 想用**翻译**或**润色**，先在**供应商**中启用一个服务，确认该 Agent 可以使用它。[HTTP 工作流](docs/WORKFLOWS.md)使用自己配置的 URL 和请求头，无需启用 AI 供应商。
2. 在支持的应用中选中文字，点菜单栏的星光图标。运行前先核对**选中应用**、**AI 完成后动作**和历史开关。新安装时默认为**仅浮窗显示**，升级后沿用已有规则。
3. 点主按钮运行当前 Agent，或点 **…** 选择其他 Agent 或已保存的工作流。也可以为它们设置快捷键。接收方、编辑器或选区变化时，写回可能被阻止。

**未发起写回**表示本次操作在向编辑器写入前已停止。**上次写回未确认**表示原文可能已经变更。重试前请先回原应用核对，尤其要避免重复增添。

在**通用 → 外观与菜单栏**点选**跟随系统**、**浅色**或**深色**，外观立即生效。切换界面语言后需重启应用。在设置窗口按 **⌘K** 搜索设置项、应用、Agent、模型或工作流。用 **↑↓** 选择，按 **回车** 跳转，按 **Esc** 关闭。**⌘F** 在当前页查找。

<br clear="right">

### 这段文字会发给谁

打开**应用**，点顶部应用名称切换应用。沿着「应用 → 首选 Agent → 供应商 → 完成动作」查看菜单栏默认操作，点任意一步即可编辑。使用多个供应商时，可以查看尝试顺序或并发范围。快捷键和独立 HTTP 工作流按各自的配置执行。

<p align="center"><img src="docs/images/zh/settings-route.png" width="100%" alt="TextEdit 的翻译操作通过 OpenAI 处理，结果仅预览。"></p>

点**预览**或按 **⌥⌘P** 试用扇形菜单和结果窗口。左侧的首选 Agent 和完成动作只对当前应用生效，按钮布局对所有应用生效，调整后立即保存。右侧使用内置例文，演示时不会读取选区、调用模型、修改剪贴板或写回原文。

### 供应商与工作流

<details>
<summary><strong>连接供应商、限制 Agent 的发送范围和设置快捷键</strong></summary>

<img src="docs/images/zh/provider.png" width="100%" alt="供应商配置分开显示启用开关、钥匙串、模型和连接测试状态">

1. 打开**供应商**，核对 Base URL 和模型 ID。需要鉴权时使用**保存到钥匙串**。新安装时 33 个可编辑的预置配置全部关闭。
2. **查询模型**会使用已保存的凭据向同源地址发出一次 GET，不发送草稿。列表会略过规范等价但编码不同的同名选项，可以手动填写精确的模型 ID。**测试连接**只发送一次固定的 `ping`，可能计费。
3. 打开**基础配置**右侧的开关。**已启用**只决定它能否参与请求，连接测试结果单独显示。新 Agent 默认包含所有已启用的供应商。
4. 如需限制发送范围，打开 **Agent** 页选择目标 Agent。在**供应商与参数覆盖**中为目标供应商点**仅保留此供应商**。只启用一家时，页面直接显示它的参数。以后新启用的供应商不会自动加入。使用快捷键前请核对发送范围。

**用 OpenAI 翻译文本**时，Base URL 填 `https://api.openai.com/v1`，Model 填 `gpt-5.4-mini`。`gpt-transcribe` 需要音频输入。遇到 404 时，检查模型 ID、聊天接口支持和项目访问权限。

**升级后**通过「新增供应商」单独添加预置，无需恢复默认。旧代理配置会作为自定义兼容接口保留。选择与密钥匹配的地区，阿里云请替换工作空间 ID，Azure 请替换资源名并填写部署名称，LM Studio 请查询或填写已加载的模型 ID。

客户端使用 OpenAI 兼容的 Chat Completions 协议。预置包括 Ollama、vLLM、LM Studio、OpenAI、Azure OpenAI、Claude、Gemini、DeepSeek、OpenRouter、Groq、Qwen、百度千帆、腾讯混元等。请核对实际地址、模型、协议和功能支持，部分服务需要兼容网关。瞬时错误时每个供应商最多重试两次。HTTP 400 后的兼容性尝试可能再次发送原文。

可以调整提示词、供应商参数覆盖、快捷键和按应用区分的完成动作。不配置全局快捷键也能通过菜单操作。
</details>

在**通用 → 默认处理**中勾选**并发比较供应商结果**，完成动作设为**仅浮窗显示**时生效。可用配置去重后排队，并发上限可设为 2 至 4 个请求，先显示第一份成功返回的结果。多个服务可能收到同一段文字。关闭此选项或启用自动写回时，按优先级逐个尝试。追问会再次发送处理后的原文、当前结果和新指令。

如需自行指定 HTTP 接口，可以先试[工作流离线示例](docs/WORKFLOWS.md)。实际请求会把配置的请求头和渲染后的请求体直接发送到指定 URL。

工作流的两个字段不同时，**复制**取当前可见的内容，**增添**和**回填替换**均使用实际写回的字段。[查看两个字段的示例](docs/WORKFLOWS.md)

## 历史记录与隐私

<img align="right" src="docs/images/zh/menu.png" width="196" alt="开启历史记录后的菜单栏和七日趋势。">

新安装时历史记录默认关闭。开启后最多保留最近 100 条跨应用 Agent 或工作流成功记录，包括原文和结果。可以搜索记录，单独复制原文或结果。暂停会保留已有记录。暂停或清空后，在途请求也不会补写历史。

较大的历史记录会在后台保存。正常退出时应用会补写，强制退出可能丢失最近尚未保存的记录。

供应商密钥和工作流请求头值保存在钥匙串。URL、提示词、模板和已开启的历史保存在偏好设置中，请勿在这些字段放入密钥。全文变量可能发送选区之外的内容，剪贴板工具可能保留临时副本。[数据流与权限说明](PRIVACY.md#哪些操作会发送数据) · [私密报告漏洞](SECURITY.md)

<br clear="right">

## 其他工具

### 离线审阅页

**[试试会议通知](https://linw-dev.github.io/OneclickAI/#zh)** · [找回漏掉的任务](https://linw-dev.github.io/OneclickAI/#zh/tasks) · **[下载离线审阅页](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-offline.html)** · [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-offline.html.sha256)

网页演示只使用虚构内容。要对比自己的两份草稿，下载独立 HTML 文件，在电脑上打开即可。离线版通过 WebAssembly 运行 `OneclickReview` 的 Swift 对比引擎，无需安装、账号、服务器、模型或密钥。

1. [核对下载文件](Portable/README.md#check-the-download--核对下载文件)，再用新版桌面浏览器直接打开本机的 HTML 文件。可以先断网。
2. 点**载入示例**，再点**审阅改动**。也可在两侧粘贴自己的草稿，或在每一栏打开或拖入一份 UTF-8 纯文本。
3. **所有改动默认勾选**。示例里有四处提醒。点**提醒处保留原文**，两段都应采用新措辞，保留 **15:00** 和 **20°C**。换成自己的稿件后，即使没有提醒，也请逐项核对。
4. 点**微调定稿**，补上一句“请带上最新的草图。”按 **⌘S** 或 **Ctrl+S**，关掉标签页前请确认下载记录中有 `oneclick-edited.txt`。

**需要整篇替换？** 请全选后直接输入。在 macOS 的 Chrome 158 中，先删空再输入，经历撤销和重做后，微调稿可能变空。若提示「微调稿为空」，请取消下载，先核对正文。[这时还能保存什么](Portable/README.md#replacing-the-entire-copy--整篇替换)

**已返回审阅页？** 此时保存的 `oneclick-final.txt` 只含勾选结果。想保留自己补写的句子，请点**继续微调**后再保存。若已改过勾选，点**核对手动修改 → 另存微调稿**，可以保留新勾选并单独保存之前的微调稿。

<details>
<summary><strong>看看两份草稿和微调后的定稿</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/portable-dark.png">
  <img src="docs/images/zh/portable.png" width="100%" alt="原稿和修订稿的措辞、时间、温度单位有差异。每栏分别显示打开文件按钮与字节数。">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/edit-dark.png">
  <img src="docs/images/zh/edit.png" width="100%" alt="左侧修订稿写着 16:00 和 20°F，右侧微调稿保留了 15:00 和 20°C，还补上了带草图的提醒。">
</picture>

按 **Esc** 可回去核对勾选。改动勾选后，点**恢复之前的勾选**可接着写。点**使用当前预览**会先询问是否放弃手动修改。

</details>

每侧最多 **128 KiB**。离线页不请求网络、不保存草稿历史。刷新或关闭后进度会清空，下载的文件未经加密。[快捷键、换行处理与常见问题](Portable/README.md)

### 命令行与 Swift

在 macOS 或 Linux 上准备好 Swift 6 和 Make。还没有源码时，可下载 [v1.7.1 源码 ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-source.zip) 和 [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.7.1/OneclickAI-1.7.1-source.zip.sha256)。[确认校验通过](docs/CLI.md#get-the-source--获取源码)后解压，在终端进入含 `Makefile` 的目录，先对比随附的[原稿](Demo/original.txt)和[修订稿](Demo/revision.txt)。

```sh
make cli &&
review_page='Build/review.html' &&
Build/bin/oneclick review --html "$review_page" --files Demo/original.txt Demo/revision.txt &&
printf '已创建 %s\n' "$review_page"
```

看到 `已创建 Build/review.html` 后，再用浏览器打开 `Build/review.html`，无需服务器。若路径已存在，旧文件会原样保留。再次导出时，请为 `review_page` 换一个新路径。

点**提醒处保留原文**，两种语言中的 **15:00** 和 **20°C** 都会保留。检查另外两处措辞，点**保存定稿**下载 `oneclick-final.txt`。

**审阅自己的文件时**，把 `--files` 后的两个路径依次换成原稿和修订稿路径，分别加上引号。在私有目录中为 `.html` 选择新文件名。里面有两份未经加密的完整草稿，也能看到你舍弃的内容。刷新会重置勾选。[离线操作和文件安全](docs/CLI.md#offline-review--离线审阅)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/offline-dark.png">
  <img src="docs/images/zh/offline.png" width="100%" alt="本地离线审阅页的六处改动中，勾选了 share 和“分享”。四处提醒保留原文，定稿中的时间和温度仍为 15:00 和 20°C。">
</picture>

要直接保存成稿，选一个未使用的 `.txt` 路径。第一条命令新建 `Build/final.txt`，如果文件已存在，会拒绝覆盖。第二条输出 `Share the draft at 15:00.`。

```sh
Build/bin/oneclick review --keep-flagged --output Build/final.txt --files Demo/original.txt Demo/revision.txt
printf '%s' '["Send the draft at 15:00.","Share the draft at 16:00."]' | Build/bin/oneclick review --keep-flagged
printf '\n'
printf ' green   tea\ngreen tea\n茶\n' | Build/bin/oneclick clean-spacing unique-lines
printf 'green tea\n' | Build/bin/oneclick --check clean-spacing
swift run --package-path Examples OfflineDemo
```

`review` 默认输出含改动范围和标记的 JSON 报告，省略正文。用 `--files` 指定两份文件，也可从管道传入两个字符串组成的数组。加 `--keep-flagged` 会输出完整成稿，所有标记处整组保留原文。请核对是否有漏标或带上相邻词语。使用 `--output` 时，如果写入中断，请检查文件是否完整。`--check` 不输出正文，示例空格已规范，退出码为 0。脚本也可用 [`--check review --flagged`](docs/CLI.md#check-for-flags--只检查标记) 单独检查有没有数字或链接标记。[文件注意事项和退出码](docs/CLI.md#read-two-text-files--读取两份文本文件)

Swift 项目可引入 `OneclickCore` 处理文本，或引入 `OneclickReview` 获取改动分组、标记和预览范围。用 [`taskMoves`](docs/CLI.md#check-moved-tasks--核对调序任务) 检查任务缺失与重复。[SwiftPM 接入](docs/CLI.md#use-swift-package-manager--接入-swift-项目) · [示例源码](Examples/OfflineDemo.swift)

## Apple Silicon 实测

| 本机操作 | v1.5.0（毫秒） | v1.6.0（毫秒） | 耗时比（旧 / 新） |
| --- | ---: | ---: | ---: |
| 超长网址的路径以中文开头，仅对比 | 16.118 | 2.202 | 7.37× |
| 同一对草稿经命令行管道读写，保留原链接 | 20.595 | 6.483 | 3.17× |
| 短链接，命令行管道读写 | 2.824 | 2.797 | 1.01× |
| 对比金额和百分比，新版可分别取舍 | 0.00796 | 0.01313 | 0.62× |
| Swift 库保留 45,000 条混合数字编号的列表项 | 7.781 | 5.481 | 1.41× |
| 本地解码 16,384 段消息，同时保留两份旧预览 | 102.70 | 36.35 | 2.83× |

首行的 120,045 字节压力样本把「讲义」放在很长的链接路径开头。单测 Swift 对比函数，耗时比为 **7.37 倍**。计入进程启动和读写后为 **3.17 倍**。日常短链接的整条命令两版都约 2.8 毫秒。金额与百分比能分开勾选后，对比多用约 5 微秒。流式测试的进程峰值内存从 16.4 增至 17.1 MiB。

测试使用一台 Apple M6 Mac 和合成输入，不含网络、模型与屏幕绘制耗时。每轮计时 21 次，耗时和逐轮耗时比分别取五轮中位数。[查看全部 208 项](https://linw-dev.github.io/OneclickAI/benchmarks/#zh) · [原始数据与复现方法](docs/PERFORMANCE.md)

## 构建与贡献

<a href="https://github.com/linw-dev/OneclickAI/actions/workflows/verify.yml"><img src="https://github.com/linw-dev/OneclickAI/actions/workflows/verify.yml/badge.svg?branch=main" alt="macOS 与 Linux 验证状态"></a>

检查两个库、命令行、源码包和离线示例需要 Swift 6、Make、Python 3 和 Git。可使用 Linux，或装有 Swift Testing 的 macOS 14 及以上版本。

```sh
make test check-cli check-package check-replays
```

在装有 Swift Testing 的 macOS 14 或更高版本上，验证应用的 Debug 和 Release 构建，并在本机进行 HTTP 回环测试。

```sh
make verify integration
```

如需构建同时支持 arm64 与 x86_64 的应用，请使用支持这两种架构的 Mac SDK 运行 `make universal`。

图片来自真实界面，内容和模型回复均为虚构示例。[参与贡献](CONTRIBUTING.md) · [提交问题或建议](https://github.com/linw-dev/OneclickAI/issues/new/choose) · [更新记录](CHANGELOG.md) · [发布检查](docs/RELEASE_CHECKLIST.md) · [致谢](ACKNOWLEDGEMENTS.md) · [第三方许可](Sources/OneclickAI/Resources/ThirdPartyNotices.txt) · [MIT](LICENSE)
