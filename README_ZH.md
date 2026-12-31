<p align="center"><img src="docs/images/app-icon.png" width="78" alt="OneclickAI 图标"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>在 Mac 上选中文字，一键调用 AI 或你自己的 HTTP 服务。</strong></p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-macOS-universal-adhoc.dmg"><img src="docs/images/zh/download-macos.svg" width="226" alt="下载 macOS 版 OneclickAI（DMG）"></a><br>
  Apple Silicon 与 Intel · <strong>未公证预览版</strong><br>
  <a href="#mac-应用">首次打开指南</a> · <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-macOS-universal-adhoc.dmg.sha256">SHA-256</a>
</p>
<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.9.3">v1.9.3 发布说明</a> ·
  <a href="https://linw-dev.github.io/OneclickAI/#zh"><strong>在线试用</strong></a> ·
  <a href="PRIVACY.md#中文说明">隐私说明</a>
</p>

在编辑器里选中文字，按 **⌃⇧空格**，或单击菜单栏的星光图标。选择**翻译**、**润色**、**代码解释**或 HTTP 工作流。结果可以在原文旁预览，也可以复制、替换选区或增添到原文后。

<p align="center"><img src="docs/images/zh/palette.png" width="430" alt="动作面板显示可用的 AI 动作和 HTTP 工作流、目标服务及结果处理方式。"> <img src="docs/images/zh/bar-list.png" width="338" alt="直接在 Mac 菜单栏中查找动作。"></p>

**[在线试用](https://linw-dev.github.io/OneclickAI/#zh)** · [配置第一个动作](#在原来的编辑器里使用) · [连接自己的服务](#供应商与工作流) · [动作面板指南](docs/ACTIONS.md)

网页演示只使用虚构例文和预设回复，不读取真实选区、不调用模型、不改剪贴板，也不会写入其他应用。

## 快速开始

### Mac 应用

**[下载 macOS 版 v1.9.3](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-macOS-universal-adhoc.dmg)** · DMG · Apple Silicon 和 Intel · 面向 macOS 13 及以上版本。无需编译或安装 Xcode。

**这是未公证的预览版。** 应用使用临时签名，没有 Developer ID 签名，macOS 可能会阻止首次打开。

**正在用 v1.9.0 或更早版本？** 这次还需要手动安装 DMG。先保存草稿，退出旧版，替换「应用程序」中的旧副本。安装包会沿用常规源码构建版的设置，首次使用前请[核对原有规则和历史记录](PRIVACY.md#哪些数据保存在本机)。

**已安装 v1.9.2 或更新版本的 DMG？** 保存草稿后即可在应用内更新。打开**设置 → 通用 → 软件更新**，也可以右键点菜单栏星光，选择**检查更新…**。第二次启动时，Sparkle 会询问是否定期检查。允许后，应用运行时大约每天检查一次。有新版时，菜单栏星光旁会出现圆点。由你决定何时下载、安装和重启。[了解更新检查](PRIVACY.md#哪些操作会发送数据)

- **v1.9.3** 移除了扇形菜单。单击星光可以搜索动作，右键查看应用详情和趋势。拖动图标不会再执行动作。
- **v1.9.0** 单击星光打开可搜索的动作列表。原来的 Agent 和工作流都能在「动作库」中找到。
- **v1.7.0** 移除了文本工作台、配套的文件与草稿工具、Apple 本机模型模式和选区导入服务。现在直接在编辑器选中文字，从菜单栏操作。需要比较两份草稿时，可使用独立的[离线审阅页](#离线审阅页)。
- **v1.7.1** 从 Mac 应用移除了「选区工具」和其中四个本地操作。[命令行工具和 Swift 库](#命令行与-swift)仍独立提供。

**安装并首次启动**

1. 确认下载来源可信并核对文件，打开 DMG，把 **OneclickAI** 拖到 **Applications（应用程序）**。
2. 推出磁盘映像，从「应用程序」启动 **OneclickAI**。首次启动进入**通用**页。以后点菜单栏的星光图标，再点列表下方的齿轮即可返回。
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

把 [校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-macOS-universal-adhoc.dmg.sha256) 与 DMG 放在同一文件夹。若保留了原文件名，在这个文件夹的终端中运行下列命令。应看到文件名和 `OK`。如果结果不匹配，请勿打开。校验值只能核对内容是否一致，请另外确认发布来源。

```sh
shasum -a 256 -c OneclickAI-1.9.3-macOS-universal-adhoc.dmg.sha256
```

</details>

<details>
<summary><strong>可选 · 从源码构建</strong></summary>

请使用新版 Apple Command Line Tools 或 Xcode 提供的 Swift 6 和 Make。已随附 [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) 源码，默认的 `make build` 可离线构建，不含更新器。如需用独立设置试用，把下面的 `make run` 换成 `./script/build_and_run.sh --preview`。这两条命令都会以 `--settings` 启动应用，打开「通用」页。

```sh
git clone https://github.com/linw-dev/OneclickAI.git &&
cd OneclickAI &&
git switch --detach v1.9.3 &&
make run
```

也可以下载[源码 ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-source.zip) 和 [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-source.zip.sha256)。[校验下载文件](docs/CLI.md#get-the-source--获取源码)后解压，进入含 `Package.swift` 的目录运行 `make run`。命令会构建并打开使用本机临时签名的 `Build/OneclickAI.app`。

</details>

### 菜单栏快捷操作

| 操作 | 用法 |
| --- | --- |
| **⌃⇧空格** | 唤起动作面板。输入名称或拼音缩写，用 ↑↓ 选择、回车运行，或按 **⌘1–9** 执行当前可见的编号动作。 |
| **单击星光** | 搜索动作列表。按 **Esc** 清空搜索词，搜索框为空时按 **Esc** 关闭。 |
| **右键点星光** | 查看当前应用、首选 Agent、快捷键、完成方式和历史记录。 |
| **⌘T** | 在面板或菜单中切到手动输入，按 **⌘回车** 运行。手动输入始终先预览，不记历史，也不会覆盖原编辑器的内容。 |
| **⌘I** | 在动作面板里临时替换本次 AI 指令，结果先在浮窗中显示。 |

打开面板或菜单、输入搜索词时不会读取选区。执行动作才会把输入发送给配置的服务。如果默认快捷键与其他功能冲突，可以在「动作库」顶部重新录制或清除组合键。

### 在原来的编辑器里使用

1. 想用 AI 动作，先[连接供应商](#供应商与工作流)。要调用自己的服务，打开**动作库 → 新建动作 → HTTP 工作流**。工作流使用自己的网址和请求头，无需启用 AI 供应商。
2. 在「动作库」每行的**完成后**选择结果处理方式。例如，翻译只预览，润色替换选区，代码解释增添到原文后。动作单独设置的优先级最高，其次是应用规则和全局默认。新安装时默认仅预览，升级沿用已有规则。
3. 在支持的编辑器里选中一句话，按 **⌃⇧空格**，选择动作运行。对常用动作，点快捷键栏的「添加」录制直达键，下次可直接执行。

<p align="center"><img src="docs/images/zh/action-library.png" width="100%" alt="动作库列出 AI 动作和 HTTP 工作流的服务、快捷键与完成方式。"></p>

写回前会重新核对原编辑器和选区。**本次未发起写回**表示本次操作在向编辑器写入前已停止。**上次写回未确认**表示原文可能已经变更。重试前请先核对，尤其要避免重复增添。

在设置窗口按 **⌘K** 搜索设置项，按 **⌘F** 在当前列表查找。在[通用 → 外观与菜单栏](docs/images/zh/menu-settings.png)切换主题，预览单击和右键菜单。更改趋势设置会自动展示示例图表。外观立即生效，界面语言在重新启动后生效。

### 智能停靠与键盘操作

在[通用 → 结果窗口](docs/images/zh/result-settings.png)切换短文、长文和多服务示例。点例文不同位置可预览按钮停靠。预览中的复制、增添和替换都只在例文中模拟。

打开**通用 → 结果窗口 → 用示例试一试**。无需授权、供应商或 API Key。复制会更新剪贴板，追问、回填替换和增添只显示模拟反馈。

<p align="center"><img src="docs/images/zh/keyboard-sample.png" width="460" alt="用示例练习选择候选结果，查看复制、增添和回填替换的快捷键。"></p>

- 智能停靠按唤起时的指针位置选择一条边。可在 Agent 页指定哪个按钮离指针更近，在**通用 → 结果窗口 → 操作按钮布局**切换为底栏或左侧竖排。
- 浮窗显示时按 **⌃⇧J** 聚焦。开启**键盘优先**后，用快捷键调用并展示浮窗时会自动聚焦。按住 **⌘** 查看提示。
- **⇧⌘C** 复制当前结果，**⌥⌘↩** 替换，**⇧⌘↩** 增添。这三个动作和聚焦键都可以重新设置。生成中可以复制已有内容，写回前请等生成结束或明确点停止。
- **Tab** 和 **⇧Tab** 选择操作，**空格**执行。用 **⌥↑ / ⌥↓** 浏览其他候选结果，按**空格**采用。
- **/** 开始追问。输入框内按回车提交，按 **Esc** 收起并保留草稿。再按 **Esc** 离开浮窗，置顶时保留窗口。

### 这段文字会发给谁

**应用**按「有专属规则」和「仅跟随全局」分组。按 **⌘F** 查找应用或动作，比较专属快捷键、无选区时的行为和默认完成动作。即使某个专属值和全局默认相同，它也不会跟着全局修改。动作单独指定的完成方式优先。

<p align="center"><img src="docs/images/zh/action-applications.png" width="100%" alt="应用规则总览，展示专属快捷键、停用的全局动作、选区行为和完成方式。"></p>

首次安装时列表为空，全局快捷键照常可用。点**添加应用**或点已有应用进入详情。点**调用路径**核对首选 Agent 的供应商顺序或并发范围。按 **⌥⌘P** 在调用路径和规则编辑之间切换，按 **⌘[** 返回列表。

在应用详情点**试运行**或按 **⌘R**，使用内置例文体验菜单和结果窗口。演示不会读取真实选区、调用模型、修改剪贴板或写回原文。规则修改会立即保存。

右键单个应用可以移除其设置。选择**应用 → 更多 → 清空应用规则**并确认后，会移除列表及所有应用专属规则和快捷键。全局设置、Agent 和工作流都会保留。

### 供应商与工作流

<details>
<summary><strong>连接供应商、限制 Agent 的发送范围和设置快捷键</strong></summary>

<img src="docs/images/zh/action-services.png" width="100%" alt="供应商按启用状态分组，每行显示名称、模型和开关，已启用的供应商可以拖动排序">

1. 打开**供应商**，按 **⌘F** 搜索名称或模型。点一行进入详情，核对**请求地址**和**模型**。需要鉴权时使用**保存到钥匙串**。新安装时 33 个可编辑的预置配置全部关闭。
2. **查询模型**会使用已保存的凭据向同源地址发出一次 GET，不发送草稿。列表会略过规范等价但编码不同的同名选项，可以手动填写精确的模型 ID。**测试连接**只发送一次固定的 `ping`，可能计费。
3. 在详情或列表中打开开关。按 **⌘[** 返回列表，清空搜索后拖动行首手柄调整优先级。**已启用**只决定它能否参与请求，连接测试结果在本次浏览供应商页时单独显示。新 Agent 默认包含所有已启用的供应商。
4. 如需限制发送范围，打开「动作库」，点目标 AI 动作的名称。在**供应商与参数覆盖**中为目标供应商点**仅保留此供应商**。只启用一家时，页面直接显示它的参数。以后新启用的供应商不会自动加入。使用快捷键前请核对发送范围。

**用 OpenAI 翻译文本**时，**请求地址**填 `https://api.openai.com/v1`，**模型**填 `gpt-5.4-mini`。`gpt-transcribe` 需要音频输入。遇到 404 时，检查模型 ID、聊天接口支持和项目访问权限。

**升级后**通过「新增供应商」单独添加预置，无需恢复默认。旧代理配置会作为自定义兼容接口保留。选择与密钥匹配的地区，阿里云请替换工作空间 ID，Azure 请替换资源名并填写部署名称，LM Studio 请查询或填写已加载的模型 ID。

客户端使用 OpenAI 兼容的 Chat Completions 协议。预置包括 Ollama、vLLM、LM Studio、OpenAI、Azure OpenAI、Claude、Gemini、DeepSeek、OpenRouter、Groq、Qwen、百度千帆、腾讯混元等。请核对实际地址、模型、协议和功能支持，部分服务需要兼容网关。瞬时错误时每个供应商最多重试两次。HTTP 400 后的兼容性尝试可能再次发送原文。

点开 AI 动作即可调整提示词和供应商参数。也可在动作库通过 **… → 导出动作模板** 分享指令，分享前请检查 JSON 文件中的隐私信息。[查看模板包含的内容](docs/ACTIONS.md)
</details>

在**通用 → 默认处理**中勾选**并发比较供应商结果**，完成动作设为**仅浮窗显示**时生效。可用配置去重后排队，并发上限可设为 2 至 4 个请求，先显示第一份成功返回的结果。多个服务可能收到同一段文字。关闭此选项或启用自动写回时，按优先级逐个尝试。追问会再次发送处理后的原文、当前结果和新指令。

**调用自己的服务。** 在**动作库 → 新建动作 → HTTP 工作流**中填写可信的 HTTPS 地址。新工作流默认把原始选区作为 JSON 发送。粘贴一份样例响应，就能在本机选择字段，预览时不会发送请求。

例如，选中工单号 `DEV-2048`，让工单系统返回标题和链接。显示字段选 `data.title`，写回字段选 `data.url`，就能在浮窗中看到标题，写回时插入链接。**回填替换**、**增添**和自动复制都使用写回字段。浮窗中的**复制**按钮取当前可见内容。

<details>
<summary>查看 HTTP 向导和工作流设置</summary>

<p align="center"><img src="docs/images/zh/http-action.png" width="530" alt="用样例 JSON 分别指定浮窗中显示的内容和写回原文的内容。"></p>

点已保存的工作流可以编辑请求头、请求体模板和响应映射。实际运行时，请求会发送到所填网址，可能改变服务端数据。建议[先在本机检查请求](docs/WORKFLOWS.md)。

<img src="docs/images/zh/action-workflows.png" width="100%" alt="工作流设置展示请求地址、请求方法、请求体类型与响应解析方式。">

</details>

## 历史记录与隐私

<img align="right" src="docs/images/zh/bar-history.png" width="196" alt="右键详情面板，历史记录已开启，显示七日趋势。">

右键点菜单栏的星光图标，查看详情面板右上角的「不记历史」或「记录已开」。新安装时历史记录默认关闭。手动输入始终不记历史。开启后最多保留最近 100 条跨应用 Agent 或工作流成功记录，包括原文和结果。可以搜索记录，单独复制原文或结果。暂停会保留已有记录。暂停或清空后，在途请求也不会补写历史。

较大的历史记录会在后台保存。正常退出时应用会补写，强制退出可能丢失最近尚未保存的记录。

供应商密钥和工作流请求头值保存在钥匙串。URL、提示词、模板和已开启的历史保存在偏好设置中，请勿在这些字段放入密钥。全文变量可能发送选区之外的内容，剪贴板工具可能保留临时副本。[数据流与权限说明](PRIVACY.md#哪些操作会发送数据) · [私密报告漏洞](SECURITY.md)

<br clear="right">

## 其他工具

以下工具独立运行，无需安装 Mac 应用，也不在动作库中。

### 离线审阅页

**[试试会议通知](https://linw-dev.github.io/OneclickAI/#zh/meeting)** · [找回漏掉的任务](https://linw-dev.github.io/OneclickAI/#zh/tasks) · **[下载离线审阅页](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-offline.html)** · [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-offline.html.sha256)

上面两个网页示例只用虚构草稿。要对比自己的两份文本，请先[校验下载的 HTML](Portable/README.md#check-the-download--核对下载文件)，再从磁盘用桌面浏览器打开。每侧最多 128 KiB。离线页不联网，不保存历史。所有改动默认勾选，提醒可能漏报，保存前请逐项检查。下载的文件未经加密，关闭或刷新前请确认文件已保存。[操作指南与常见问题](Portable/README.md)

### 命令行与 Swift

在 macOS 或 Linux 上使用 Swift 6 和 Make。[命令行指南](docs/CLI.md) · [SwiftPM 接入](docs/CLI.md#use-swift-package-manager--接入-swift-项目) · [示例源码](Examples/OfflineDemo.swift)

<details>
<summary>下载源码，用两份示例文件试跑</summary>

下载 [v1.9.3 源码 ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-source.zip) 和 [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.9.3/OneclickAI-1.9.3-source.zip.sha256)。[校验](docs/CLI.md#get-the-source--获取源码)后解压，在含 `Makefile` 的目录运行以下命令。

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

如需构建同时支持 arm64 与 x86_64 的应用，请使用支持这两种架构的 Mac SDK 运行 `make universal`。DMG 发行版通过 [`make update-release`](docs/RELEASE_CHECKLIST.md) 集成 [Sparkle 2.11.2](ACKNOWLEDGEMENTS.md)。

图片来自真实界面，内容和模型回复均为虚构示例。[参与贡献](CONTRIBUTING.md) · [提交问题或建议](https://github.com/linw-dev/OneclickAI/issues/new/choose) · [更新记录](CHANGELOG.md) · [发布检查](docs/RELEASE_CHECKLIST.md) · [致谢](ACKNOWLEDGEMENTS.md) · [第三方许可](Sources/OneclickAI/Resources/ThirdPartyNotices.txt) · [MIT](LICENSE)
