<p align="center">
  <img src="docs/images/app-icon.png" width="100" alt="OneclickAI 图标">
</p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>修复从 PDF 复制的断行，对比两份译文，或用 HTTP 工作流处理当前选区。</strong></p>
<p align="center">原生 macOS 菜单栏工具 · SwiftUI + AppKit · MIT</p>
<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> ·
  <a href="docs/WORKFLOWS.md">工作流示例</a> ·
  <a href="docs/PERFORMANCE.md">性能实测</a> ·
  <a href="PRIVACY.md">隐私说明</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/workbench-dark.png">
  <img src="docs/images/workbench.png" alt="工作台将六行断开的中英文还原成三行，保留段落之间的空行" width="100%">
</picture>

**打开就能离线试用。** 首次运行会打开双栏工作台，左边编辑原文，右边实时查看结果。四个本地工具无需账号、API Key、模型或辅助功能权限。应用界面以简体中文为主。

## 快速开始

**[v1.1.0 为源码预览版](https://github.com/linw-dev/OneclickAI/releases/tag/v1.1.0)。** 请在 Mac 上使用提供 Swift 6 和 `make` 的新版 Apple Command Line Tools 或 Xcode 编译。应用面向 macOS 13 及以上版本，已随附 [KeyboardShortcuts 源码](Vendor/KeyboardShortcuts/README.md)，构建时无需下载第三方依赖。

```sh
git clone --depth 1 --branch v1.1.0 https://github.com/linw-dev/OneclickAI.git
cd OneclickAI
make run
```

如果下载了 `OneclickAI-1.1.0-source.zip`，解压后进入包含 `Package.swift` 的目录，直接运行 `make run` 即可。该命令会生成并打开本地临时签名的 `Build/OneclickAI.app`。本次预览不提供经过 Apple 公证的安装包。

从旧版升级前，请先阅读[钥匙串迁移说明](PRIVACY.md)。如需使用独立偏好设置试用，可将最后一步换成 `./script/build_and_run.sh --preview`。

### 试用工作台

1. 打开**工作台**，对照示例试试**修复断行、逐行去重、整理空格、格式化 JSON**。JSON 格式化会保留原始键顺序、重复键和数字字面量。
2. 点击**粘贴**换成自己的输入。用**用作原文**把结果接着交给下一个工具。替换后点**撤销**可以恢复上一步原文。**⇧⌘C** 复制结果。
3. 关闭窗口会丢弃工作台草稿。可从菜单栏星光图标重新进入。在 OneclickAI 位于前台时，**⌘1** 打开工作台，**⌘,** 打开设置。

长结果使用可选中的原生文本视图，保留完整内容。Agent 输入上限为 12,000 个字符，含空格和换行。本地工具不受这个上限限制。

## 三种用法

| 场景 | 操作 | 数据去向 |
| --- | --- | --- |
| 本地工具 | 在工作台粘贴，或从菜单栏处理其他应用里的选区 | 全程在本机处理 |
| AI Agent | 工作台选择一个供应商后按 **⌘↩**，也可在其他应用中触发 | 处理后的文字、Agent 提示词和模型参数会发送给选用的服务 |
| HTTP 工作流 | 设置地址、方法、请求头、模板和响应映射 | 请求头和渲染后的请求体发送到工作流指定地址 |

### 在当前编辑器里完成操作

在支持的应用中选中文字，点击菜单栏星光图标，再选择操作。跨应用读取或写回需要**辅助功能**权限。菜单栏本地工具始终先预览，新安装时 Agent 和工作流也默认先显示浮窗。可选择回填替换、增添或复制。如果目标或选区发生变化，程序会尝试拦截写回，保留手动复制的途径。

<p align="center">
  <img src="docs/images/comparison.png" width="570" alt="浮窗对比两种翻译，可切换采用结果、继续追问、复制、增添或回填替换">
</p>

浮窗支持折叠供应商分组、采用另一份输出、切换 Agent 和追问。追问会再次发送原文、当前结果及新指令。生成时可关闭浮窗取消请求，已有部分输出时可点击停止并保留。可选置顶、最大高度、自动关闭时间，以及底部、侧边或跟随鼠标的按钮布局。HTTP 工作流等待完整响应后展示映射结果。

### 连接自己的供应商

进入**供应商**页，核对 Base URL 和模型 ID。如果需要鉴权，输入 API Key 并点击**保存到钥匙串**。**测试连接**使用已保存的凭据，仅向所选地址发送一次固定的 `ping` 请求，可能产生费用。确认后打开**启用此供应商**。新安装时 22 个预置全部关闭。

<details>
<summary>查看预置、参数覆盖和请求策略</summary>

<img src="docs/images/provider.png" alt="供应商设置中的钥匙串保存、连接测试和明文 HTTP 提醒" width="100%">

| 分类 | 内置连接预置 |
| --- | --- |
| 本机与网关 | CLIProxyAPI、Ollama、vLLM |
| API 服务 | OpenAI、Azure OpenAI、DeepSeek、Gemini Compatible、Claude Compatible、Grok Compatible |
| 路由与推理平台 | Groq、OpenRouter、Together、Fireworks、Perplexity、Mistral |
| 更多供应商 | Moonshot、SiliconFlow、Zhipu、Volcengine、MiniMax、Baichuan、DashScope/Qwen |

客户端采用 OpenAI 风格的 Chat Completions 协议。预置用来帮助填写初始配置。请根据实际服务核对 Endpoint、模型、Header、流式输出和 Structured Output 支持情况，部分原生协议需搭配兼容网关或自定义工作流。

- **工作台**只调用当前选择的一个供应商，不写历史。
- **跨应用顺序模式**按优先级逐个尝试，首个成功后结束。瞬时错误可能重试，HTTP 400 时可尝试关闭结构化输出或流式输出。前面的调用失败时，多个服务可能收到同一段输入。
- **并发比较**仅在完成动作为“仅浮窗显示”时可用。去重后的各配置都会排队，同时最多发出 2 到 4 个请求。首个成功响应成为主结果，其他分组仍可查看或采用。自动替换和增添始终使用顺序模式。
- 去重比较地址、凭据引用、鉴权配置及实际请求体，包含 Agent 对模型参数的覆盖。单独保存的凭据按不同配置处理。

</details>

### 自定义 Agent、快捷键和应用规则

初始 Agent 包含翻译、润色、总结、代码解释。可修改提示词，设置文字、Emoji 或 PNG 图标，排除特定供应商，覆盖温度和输出长度等参数。新启用的供应商默认参与未排除它的 Agent 请求。

在**应用**页为不同编辑器设置偏好 Agent、专属快捷键、无选区时选中当前行或段落、完成动作。可对某个应用单独禁用全局快捷键。

菜单调用无需快捷键。Agent 与工作流共用一个全局 **Fn** 单键名额，每个应用也最多有一条专属 Fn 规则。请先在该应用中关闭冲突的全局规则。Fn 可能需要输入监控权限，普通组合键使用 [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md)。

### HTTP 工作流

无需 AI 供应商即可调用自己的接口。支持 GET、POST、PUT、PATCH 和 DELETE，以及 JSON、纯文本和表单编码。GET 需留空请求体。JSON 可按 `choices[0].message.content` 等路径分别指定显示、写回和错误字段。文本或 HTML 支持全文、正则表达式、常见 CSS 选择器子集和 XPath。参见[请求模板、示例响应和映射方法](docs/WORKFLOWS.md)。

## 隐私与本机历史

<img align="right" src="docs/images/menu.png" width="215" alt="菜单栏示例，已开启历史记录，显示操作入口、常用操作和七天趋势">

- 新安装时默认不记录历史。在**历史记录**页开启后，最多保存最近 100 条跨应用 Agent 或工作流的成功记录，包含原文和结果。可搜索、单条删除、清空或暂停。暂停保留已有内容。
- API Key 和工作流请求头的值保存在本机钥匙串。URL、提示词、模板、模型参数及已开启的历史保存在偏好设置中，请勿将密钥填入这些字段。
- 工作流引用 `selection.fullText` 或 `selection.fullJSON` 时，可能把输入框的全部内容或相应字段发送出去。剪贴板回退期间，其他剪贴板管理工具可能读取临时内容。
- 优先使用 HTTPS。明文 HTTP 和不安全 TLS 可能使数据遭到拦截。详见[隐私与迁移说明](PRIVACY.md)及[安全说明](SECURITY.md)。

## 可复现的性能数据

在一台 Apple Silicon Mac 上使用 100 条示例记录，**首次汇总历史趋势**的三轮加速比中位数为七天 **189.7 倍**、30 天 **160.3 倍**，单次分别节省约 1.02 和 2.62 毫秒。11,200 字的中文样本在关闭历史时，选区预处理从 1.08 毫秒降到 0.042 毫秒。测速范围不含网络、模型响应和界面绘制。

另一项模拟测试把 10,000 次中间界面更新合并到 31 次，并逐字核对最终输出。

[原始数据和测试方法](docs/PERFORMANCE.md) · [测试源码](Tests/OneclickAITests)

<br clear="right">

## 构建与贡献

| 命令 | 用途 |
| --- | --- |
| `make build` / `make run` | 构建应用包 / 构建并启动 |
| `make universal` | 在支持双架构的开发环境中构建并校验 `Build/Universal/OneclickAI.app`，包含 arm64 和 x86_64 |
| `make test` | 运行离线测试，使用模拟 HTTP 响应和内存凭据存储 |
| `make verify` | 运行测试，构建并校验应用元数据、资源、许可证和签名 |
| `make benchmark` | 运行 Release 历史统计和选区预处理基准 |
| `make screenshots` | 用真实视图和示例数据生成界面图，输出到 `.build/screenshots` |
| `make source-archive` | 用 Python 3 在 `Build` 生成源码 ZIP 和 SHA-256 校验文件 |
| `make install` | 安装到 `/Applications`，遇到已安装的同名应用会停止 |

应用部署目标为 macOS 13+。运行测试建议使用 macOS 14 或以上版本及带 Swift Testing 的新版 Swift 6 工具链。Intel 版本已通过交叉编译，尚待 Intel 真机验证。文档图片采用示例数据和示例译文，生成时无需连接真实模型。

[参与贡献与项目结构](CONTRIBUTING.md) · [发布前检查](docs/RELEASE_CHECKLIST.md) · [变更记录](CHANGELOG.md) · [致谢](ACKNOWLEDGEMENTS.md) · [第三方许可](Sources/OneclickAI/Resources/ThirdPartyNotices.txt) · [MIT 许可证](LICENSE)
