<p align="center"><img src="docs/images/app-icon.png" width="78" alt="OneclickAI 图标"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>在 Mac 上选中文字，从菜单栏翻译、润色或运行工作流。</strong></p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-macOS-universal-adhoc.dmg"><img src="docs/images/zh/download-macos.svg" width="226" alt="下载 macOS 版 OneclickAI（DMG）"></a><br>
  Apple Silicon 与 Intel · <strong>未公证预览版</strong><br>
  <a href="#mac-应用">首次打开指南</a> · <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-macOS-universal-adhoc.dmg.sha256">SHA-256</a>
</p>
<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.8.0">v1.8.0 发布说明</a> ·
  <a href="https://linw-dev.github.io/OneclickAI/#zh"><strong>在线体验扇形菜单</strong></a> ·
  <a href="PRIVACY.md#中文说明">隐私说明</a>
</p>

在编辑器里选中一段文字，点菜单栏的星光图标，选择「翻译」或「润色」。使用「仅浮窗显示」时，可以在原文旁核对结果，再决定复制、增添还是回填替换。也可以运行已配置的 HTTP 工作流，或用快捷键直接调用。

<p align="center"><img src="docs/images/zh/fan.png" width="378" alt="扇形菜单显示当前应用、完成动作和五个快捷入口。"> <img src="docs/images/zh/commands-dark.png" width="378" alt="使用键盘搜索 Agent 和工作流。"></p>

**不用安装就能试。** [选一个扇叶，试试把结果填回例文](https://linw-dev.github.io/OneclickAI/#zh)。网页只用预设文案和回复，不读取真实选区、不调用模型、不改剪贴板，也不会写入其他应用。

## 快速开始

### Mac 应用

**[下载 macOS 版 v1.8.0](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-macOS-universal-adhoc.dmg)** · DMG · Apple Silicon 和 Intel · 面向 macOS 13 及以上版本。无需编译或安装 Xcode。

**这是未公证的预览版。** 应用使用临时签名，没有 Developer ID 签名，macOS 可能会阻止首次打开。

**从旧版升级？** 请先保存草稿，再退出旧版。安装包会沿用常规源码构建版的设置，首次使用前请[核对原有规则和历史记录](PRIVACY.md#哪些数据保存在本机)。

- **v1.7.0** 移除了文本工作台、配套的文件与草稿工具、Apple 本机模型模式和选区导入服务。现在直接在编辑器选中文字，从菜单栏操作。需要比较两份草稿时，可使用独立的[离线审阅页](#离线审阅页)。
- **v1.7.1** 从 Mac 应用移除了「选区工具」和其中四个本地操作。[命令行工具和 Swift 库](#命令行与-swift)仍独立提供。

**安装并首次启动**

1. 确认下载来源可信并核对文件，打开 DMG，把 **OneclickAI** 拖到 **Applications（应用程序）**。
2. 推出磁盘映像，从「应用程序」启动 **OneclickAI**。首次启动进入**通用**页。以后点菜单栏的星光图标，再点扇形菜单下方的齿轮即可返回。
3. 如果 macOS 仅提示无法验证开发者或无法检查恶意软件，请先关闭提示。确认信任这份应用且设备允许时，前往**系统设置 → 隐私与安全性**，找到 OneclickAI，点**仍要打开**并按提示确认。[Apple 说明](https://support.apple.com/zh-cn/102445)

如提示文件损坏、含恶意软件、会损害电脑，或设备策略禁止打开，请停止安装。保持 Gatekeeper 开启。

**跨应用读取选区和写回需要辅助功能权限。** 首次启动时可在引导中点**暂时跳过**或按 **Esc**，先[用示例练习](#智能停靠与键盘操作)。之后可在**通用 → 权限与状态**中授权。普通组合键无需输入监控权限。

<details>
<summary><strong>如何处理其他应用里的选中文字</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/first-launch-dark.png">
  <img src="docs/images/zh/first-launch.png" width="496" alt="首次启动时，可选择暂时跳过或请求辅助功能权限。">
</picture>

在首启引导中点**请求辅助功能权限**，或在**通用 → 权限与状态 → 辅助功能**中点**请求权限**。如果系统未弹窗，点**打开系统设置**。OneclickAI 的浮窗会在系统设置旁显示，切换到其他应用时隐藏。

- **macOS 27.3 及以上**。在「系统与App保护覆盖」中点 **＋ → 最近请求 → OneclickAI**。已有条目就点开它。点**选取App**，仅添加需要处理文字的应用。如果没有最近请求，点**选取App…**，把浮窗图标拖进文件选择器。也可点**复制应用路径**，在文件选择器按 ⇧⌘G 后粘贴路径。
- **较早版本**。在「辅助功能」中打开 OneclickAI 旁的开关。若列表中没有它，将浮窗图标拖入列表。如果系统不接受拖放，点 **＋** 再选取应用。

<img src="docs/images/zh/coach-modern.png" width="300" alt="新版系统中从最近请求添加，再选择允许访问的应用。"> <img src="docs/images/zh/coach-legacy.png" width="300" alt="较早系统中将图标拖入辅助功能列表。">

在系统中确认授权，返回 OneclickAI 后会自动检查，也可点**重新检查**。

**仍显示未授权？** 先保存编辑中的内容。需要完整重启时，右键点菜单栏的星光图标，选择「退出应用」，再从「应用程序」启动。

- **macOS 27.3 及以上**。确认「选取App」中包含要使用的编辑器，切回该编辑器再试。若仍未生效，退出并重新打开 OneclickAI。
- **较早版本**。升级临时签名版后，如果开关已开但重启仍未生效，macOS 可能保留了旧副本的[授权记录](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)。退出 OneclickAI，推出安装磁盘映像，在「辅助功能」列表中只选中 **OneclickAI**，点 **−** 移除该条目。点 **＋**，按 **⇧⌘G**，输入 `/Applications/OneclickAI.app`，添加并打开开关。重新打开应用，查看「通用 → 权限与状态」。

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

把 [校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-macOS-universal-adhoc.dmg.sha256) 与 DMG 放在同一文件夹。若保留了原文件名，在这个文件夹的终端中运行下列命令。应看到文件名和 `OK`。如果结果不匹配，请勿打开。校验值只能核对内容是否一致，请另外确认发布来源。

```sh
shasum -a 256 -c OneclickAI-1.8.0-macOS-universal-adhoc.dmg.sha256
```

</details>

<details>
<summary><strong>可选 · 从源码构建</strong></summary>

请使用新版 Apple Command Line Tools 或 Xcode 提供的 Swift 6 和 Make。已随附 [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) 源码，构建时无需下载第三方依赖。如需用独立设置试用，把下面的 `make run` 换成 `./script/build_and_run.sh --preview`。这两条命令都会以 `--settings` 启动应用，打开「通用」页。

```sh
git clone https://github.com/linw-dev/OneclickAI.git &&
cd OneclickAI &&
git switch --detach v1.8.0 &&
make run
```

也可以下载[源码 ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-source.zip) 和 [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-source.zip.sha256)。[校验下载文件](docs/CLI.md#get-the-source--获取源码)后解压，进入含 `Package.swift` 的目录运行 `make run`。命令会构建并打开使用本机临时签名的 `Build/OneclickAI.app`。

</details>

### 菜单栏快捷操作

**单击星光打开扇形菜单，右键点星光打开详情面板。** 点扇形中央的应用图标也能进入详情。搜索结果中的 Agent 和工作流须通过本地配置检查，实际连接需另行测试。

- **鼠标**　点击扇叶，或按住菜单栏图标滑向目标后松开。滑出扇叶或移回图标松开即可取消。未配置服务时，点中间的扇叶可进入设置。
- **键盘**　用左右键选择扇叶，回车执行。直接打字、按 **/**、**⌘F** 或点「更多」进入搜索。用上下键选择并按回车，或按列表提示的 **⌘数字**。**Esc** 返回扇形菜单，再按一次关闭。
- **固定方向**　点开详情可给应用指定首选 Agent。临时执行一次其他操作不会重新排列扇叶。HTTP 工作流从搜索列表中明确选择。打开菜单和搜索都不会读取选区或发送文字。
- **记录与设置**　下方时钟可打开历史记录，划线的眼睛表示暂停记录。右键点星光图标可切换记录、查看趋势、修改完成动作或退出。

### 在原来的编辑器里使用

<img align="right" src="docs/images/zh/menu-empty.png" width="235" alt="右键详情面板，尚未配置供应商，历史记录关闭。">

1. 想用**翻译**或**润色**，先在「供应商」中[配置并启用一个服务](#供应商与工作流)，确认该 Agent 可以使用它。[HTTP 工作流](docs/WORKFLOWS.md)使用自己配置的 URL 和请求头，无需启用 AI 供应商。
2. 在支持的应用中选中文字，右键点菜单栏的星光图标打开详情面板。运行前先核对**选中应用**、**AI 完成后动作**和历史开关。新安装时默认为**仅浮窗显示**，升级后沿用已有规则。
3. 点主按钮运行当前 Agent，或点 **…** 选择其他 Agent 或已保存的工作流。也可以为它们设置快捷键。接收方、编辑器或选区变化时，写回可能被阻止。

**未发起写回**表示本次操作在向编辑器写入前已停止。**上次写回未确认**表示原文可能已经变更。重试前请先回原应用核对，尤其要避免重复增添。

在**通用 → 外观与菜单栏**点选**跟随系统**、**浅色**或**深色**，外观立即生效。切换界面语言后需重启应用。在设置窗口按 **⌘K** 搜索设置项、应用、Agent、模型或工作流。用 **↑↓** 选择，按 **回车** 跳转，按 **Esc** 关闭。**⌘F** 在当前页查找。

<br clear="right">

### 智能停靠与键盘操作

打开**通用 → 结果窗口 → 用示例试一试**。无需授权、供应商或 API Key。复制会更新剪贴板，追问、回填替换和增添只显示模拟反馈。

<p align="center"><img src="docs/images/zh/keyboard-sample.png" width="460" alt="用示例练习选择候选结果，查看复制、增添和回填替换的快捷键。"></p>

- 智能停靠按唤起时的指针位置选择一条边。可在 Agent 页指定哪个按钮离指针更近，在**通用 → 结果窗口 → 操作按钮布局**切换为底栏或左侧竖排。
- 浮窗显示时按 **⌃⇧J** 聚焦。开启**键盘优先**后，用快捷键调用并展示浮窗时会自动聚焦。按住 **⌘** 查看提示。
- **⇧⌘C** 复制当前结果，**⌥⌘↩** 替换，**⇧⌘↩** 增添。这三个动作和聚焦键都可以重新设置。生成中可以复制已有内容，写回前请等生成结束或明确点停止。
- **Tab** 和 **⇧Tab** 选择操作，**空格**执行。用 **⌥↑ / ⌥↓** 浏览其他候选结果，按**空格**采用。
- **/** 开始追问。输入框内按回车提交，按 **Esc** 收起并保留草稿。再按 **Esc** 离开浮窗，置顶时保留窗口。

<details>
<summary>查看快捷键设置</summary>

<p align="center"><img src="docs/images/zh/result-settings.png" width="100%" alt="结果窗口设置中的键盘优先、快捷键与本地示例入口。"></p>

</details>

### 这段文字会发给谁

打开**应用**，点顶部应用名称切换应用。沿着「应用 → 首选 Agent → 供应商 → 完成动作」查看菜单栏默认操作，点任意一步即可编辑。使用多个供应商时，可以查看尝试顺序或并发范围。快捷键和独立 HTTP 工作流按各自的配置执行。

<p align="center"><img src="docs/images/zh/settings-route.png" width="100%" alt="TextEdit 的翻译操作通过 OpenAI 处理，结果仅预览。"></p>

点**预览**或按 **⌥⌘P** 试用扇形菜单和结果窗口。左侧的首选 Agent 和完成动作只对当前应用生效，按钮布局对所有应用生效，调整后立即保存。右侧使用内置例文，演示时不会读取选区、调用模型、修改剪贴板或写回原文。

### 供应商与工作流

<details>
<summary><strong>连接供应商、限制 Agent 的发送范围和设置快捷键</strong></summary>

<img src="docs/images/zh/provider.png" width="100%" alt="供应商配置分开显示启用开关、钥匙串、模型和连接测试状态">

1. 打开**供应商**，核对**请求地址**和**模型**。需要鉴权时使用**保存到钥匙串**。新安装时 33 个可编辑的预置配置全部关闭。
2. **查询模型**会使用已保存的凭据向同源地址发出一次 GET，不发送草稿。列表会略过规范等价但编码不同的同名选项，可以手动填写精确的模型 ID。**测试连接**只发送一次固定的 `ping`，可能计费。
3. 打开**基础配置**右侧的开关。**已启用**只决定它能否参与请求，连接测试结果单独显示。新 Agent 默认包含所有已启用的供应商。
4. 如需限制发送范围，打开 **Agent** 页选择目标 Agent。在**供应商与参数覆盖**中为目标供应商点**仅保留此供应商**。只启用一家时，页面直接显示它的参数。以后新启用的供应商不会自动加入。使用快捷键前请核对发送范围。

**用 OpenAI 翻译文本**时，**请求地址**填 `https://api.openai.com/v1`，**模型**填 `gpt-5.4-mini`。`gpt-transcribe` 需要音频输入。遇到 404 时，检查模型 ID、聊天接口支持和项目访问权限。

**升级后**通过「新增供应商」单独添加预置，无需恢复默认。旧代理配置会作为自定义兼容接口保留。选择与密钥匹配的地区，阿里云请替换工作空间 ID，Azure 请替换资源名并填写部署名称，LM Studio 请查询或填写已加载的模型 ID。

客户端使用 OpenAI 兼容的 Chat Completions 协议。预置包括 Ollama、vLLM、LM Studio、OpenAI、Azure OpenAI、Claude、Gemini、DeepSeek、OpenRouter、Groq、Qwen、百度千帆、腾讯混元等。请核对实际地址、模型、协议和功能支持，部分服务需要兼容网关。瞬时错误时每个供应商最多重试两次。HTTP 400 后的兼容性尝试可能再次发送原文。

可以调整提示词、供应商参数覆盖、快捷键和按应用区分的完成动作。不配置全局快捷键也能通过菜单操作。
</details>

在**通用 → 默认处理**中勾选**并发比较供应商结果**，完成动作设为**仅浮窗显示**时生效。可用配置去重后排队，并发上限可设为 2 至 4 个请求，先显示第一份成功返回的结果。多个服务可能收到同一段文字。关闭此选项或启用自动写回时，按优先级逐个尝试。追问会再次发送处理后的原文、当前结果和新指令。

如需自行指定 HTTP 接口，可以先试[工作流离线示例](docs/WORKFLOWS.md)。实际请求会把配置的请求头和渲染后的请求体直接发送到指定 URL。

工作流的两个字段不同时，**复制**取当前可见的内容，**增添**和**回填替换**均使用实际写回的字段。[查看两个字段的示例](docs/WORKFLOWS.md)

## 历史记录与隐私

<img align="right" src="docs/images/zh/menu.png" width="196" alt="右键详情面板，历史记录已开启，显示七日趋势。">

右键点菜单栏的星光图标，查看详情面板右上角的「不记历史」或「记录已开」。新安装时历史记录默认关闭。开启后最多保留最近 100 条跨应用 Agent 或工作流成功记录，包括原文和结果。可以搜索记录，单独复制原文或结果。暂停会保留已有记录。暂停或清空后，在途请求也不会补写历史。

较大的历史记录会在后台保存。正常退出时应用会补写，强制退出可能丢失最近尚未保存的记录。

供应商密钥和工作流请求头值保存在钥匙串。URL、提示词、模板和已开启的历史保存在偏好设置中，请勿在这些字段放入密钥。全文变量可能发送选区之外的内容，剪贴板工具可能保留临时副本。[数据流与权限说明](PRIVACY.md#哪些操作会发送数据) · [私密报告漏洞](SECURITY.md)

<br clear="right">

## 其他工具

以下工具独立运行，无需安装 Mac 应用，也不在扇形菜单或设置中。

### 离线审阅页

**[试试会议通知](https://linw-dev.github.io/OneclickAI/#zh/meeting)** · [找回漏掉的任务](https://linw-dev.github.io/OneclickAI/#zh/tasks) · **[下载离线审阅页](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-offline.html)** · [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-offline.html.sha256)

上面两个网页示例只用虚构草稿。要对比自己的两份文本，请先[校验下载的 HTML](Portable/README.md#check-the-download--核对下载文件)，再从磁盘用桌面浏览器打开。每侧最多 128 KiB。离线页不联网，不保存历史。所有改动默认勾选，提醒可能漏报，保存前请逐项检查。下载的文件未经加密，关闭或刷新前请确认文件已保存。[操作指南与常见问题](Portable/README.md)

### 命令行与 Swift

在 macOS 或 Linux 上使用 Swift 6 和 Make。[命令行指南](docs/CLI.md) · [SwiftPM 接入](docs/CLI.md#use-swift-package-manager--接入-swift-项目) · [示例源码](Examples/OfflineDemo.swift)

<details>
<summary>下载源码，用两份示例文件试跑</summary>

下载 [v1.8.0 源码 ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-source.zip) 和 [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.8.0/OneclickAI-1.8.0-source.zip.sha256)。[校验](docs/CLI.md#get-the-source--获取源码)后解压，在含 `Makefile` 的目录运行以下命令。

```sh
make cli &&
review_page='Build/review.html' &&
Build/bin/oneclick review --html "$review_page" --files Demo/original.txt Demo/revision.txt &&
printf '已创建 %s\n' "$review_page"
```

看到 `已创建 Build/review.html` 后再打开文件。再次运行时请更换输出路径。HTML 含两份未经加密的完整草稿，包括未采用的内容，请存入私有目录，切勿分享。刷新会重置勾选。[文件安全](docs/CLI.md#offline-review--离线审阅)

也可以直接导出文本、从管道读取两稿或清理空格。第一条命令会新建文件，拒绝覆盖已有文件。写入中断后请检查内容是否完整。

```sh
Build/bin/oneclick review --keep-flagged --output Build/final.txt --files Demo/original.txt Demo/revision.txt
printf '%s' '["Send the draft at 15:00.","Share the draft at 16:00."]' | Build/bin/oneclick review --keep-flagged
printf '\n'
printf ' green   tea\ngreen tea\n茶\n' | Build/bin/oneclick clean-spacing unique-lines
printf 'green tea\n' | Build/bin/oneclick --check clean-spacing
```

</details>

## Apple Silicon 实测

[历史基准数据](https://linw-dev.github.io/OneclickAI/benchmarks/#zh)对比 v1.5.0 和 v1.6.0 的本地操作，包含旧工作台的测试。数据不含网络与模型耗时，不能用来估算当前 Mac 版的响应速度。[原始数据与复现方法](docs/PERFORMANCE.md)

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
