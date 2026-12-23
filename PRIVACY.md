# Privacy · 隐私说明

OneclickAI runs on your Mac. This source tree contains no project-operated accounts, analytics, telemetry or request relay. A provider, gateway or HTTP server that you configure has its own retention practices.

## When data leaves the Mac

| Action | Data and recipient |
| --- | --- |
| Local tools, review, CLI and Swift library | In-memory text processing. No network or history entry. A shell or app wrapping the library controls its own files and logs. |
| Services → Open in OneclickAI | macOS passes the selected text to the local workbench. Import does not submit it or write it back. |
| On-device AI | Uses Apple's system language model on eligible Macs. A new session receives the Agent instructions and prepared text for each run. There is no HTTP provider fallback. macOS manages model availability and downloads. |
| Find models | One explicit GET for a model list on the same scheme, host and effective port, with the configured query and saved authentication. No workbench text or Agent instruction is included. |
| Provider connection test | A single request with a fixed `ping` and fixed instruction, model and saved authentication goes to the configured endpoint. A call may be billable. |
| Workbench → Provider AI | Only the chosen provider receives the processed input, Agent prompt, effective model parameters and configured authentication. Run explicitly with the button or ⌘↩. |
| Cross-app Agent | The same fields go to the included providers. Sequential fallback may contact multiple providers. Parallel review schedules all distinct configurations, with 2–4 requests in flight. Retries and compatibility attempts may send the input again. |
| Follow-up | Original processed text, current output and the new instruction go back to eligible providers. |
| HTTP workflow | The selected method, configured headers and rendered body go to the specified URL. Templates can include raw or processed text, language, segments, app name and bundle ID, workflow metadata and explicit full-text references. |
| Workflow example, offline preview and response replay | Use the test input for both selection and full text and a fictional app identity. No Keychain lookup or network request by the preview. In a saved workflow, choosing a field stores its path in preferences. |
| Live workflow test | Sends one request with test input, the sample identity and saved headers. A remote action can incur charges, modify data or delete it. Only reuse responses you can safely display. |

New Agents allow all enabled providers by default. **Only this provider** restricts an Agent to the selected configuration, including after more providers are enabled. Check saved settings when upgrading, especially if you previously excluded individual providers. Unreadable Agent settings pause Agent calls. Workbench runs use only the selected mode.

Cancellation stops pending work where possible. It cannot recall a request already received by a server. Network sessions disable shared URL caches, automatic cookies, stored URL credentials and HTTP redirects. A remote server can still log a request. Unsuccessful HTTP responses are reported by status without showing the error page. A successful response can still contain sensitive information, even when a mapping fails. Use HTTPS. Plain HTTP lacks transport encryption. A workflow with insecure TLS enabled accepts untrusted server certificates.

## What is stored

- **Keychain.** Provider API keys and all workflow header values saved through their dedicated controls use non-synchronizing generic password items in the login Keychain. The app keeps separate provider and workflow collections. It records a credential reference and verifies the saved scheme, host and effective port before sending. Check changes to paths, queries, headers and trusted gateways yourself. Changing the origin requires saving the value again.
- **Migration.** Existing plain-text values from older versions are migrated on launch. The app verifies the Keychain write before replacing the old preferences. If migration fails, those preferences still contain the old values. Related editing and execution are blocked until a successful retry. Previously copied files and backups are unaffected. Ad-hoc rebuilds can prompt macOS to ask for Keychain access again.
- **Preferences.** Interface language, favorite tool sequence (tool names only), app configuration, provider URLs and header prefixes, parameters, Agent prompts/icons, workflow URLs, header names, templates, mappings, accessibility-related choices, shortcut rules and managed app paths use `UserDefaults`. These fields have no application-level encryption. Keep secrets in the dedicated credential controls. Removing saved credentials locally does not revoke them with the issuing service. Removing the app alone may leave preferences and Keychain items behind.
- **History.** Off on a new installation. Upgrades retain existing behavior. When enabled, the newest 100 successful cross-app Agent/workflow operations can include source and result, time, application and bundle ID, Agent or workflow, provider, language, automatic write-back status and notes. New follow-up notes omit the instruction. Older records may contain part of it. Pause or delete records in History. Pausing does not erase earlier entries.
- **Drafts and clipboard.** Workbench drafts and the last reversible replacement stay in memory for the window session. Closing the window discards the draft. The review selection, test inputs, sample responses and fetched model list are transient. Saving a workflow or choosing a model saves the chosen configuration, including any field names or model ID. Keep secrets out of these names. Copying a result or shell command replaces the system clipboard. A shell command copied from the workbench contains tool names only. Reopening a saved result in the workbench leaves the history record intact.
- **Language detection.** A saved history record or a workflow that includes language metadata uses Apple's on-device recognizer on the first 768 characters of processed text.

## macOS permissions

The CLI and library require none of these permissions. Standard macOS Services can import selected text from a participating app without granting Accessibility. Opening the menu does not read a selection. A cross-app action uses Accessibility to read the selection and optionally expand a caret to a line or paragraph. The focused value may be read for that expansion, an unavailable range lookup, verification or an explicit `selection.fullText` / `selection.fullJSON` template. The general `selection` placeholder alone does not request the document. Write-back rechecks the target and selected text. Secure input and unsupported editors can prevent this.

A copy/paste fallback may briefly put source or generated text on the system clipboard. The app attempts to restore the former clipboard without overwriting newer copies. Clipboard managers and other processes may still retain temporary data. Prefer the local workbench for sensitive text. Single-Fn rules can require Input Monitoring. The Fn listener uses key transitions to distinguish single presses and chords and does not log keystrokes.

---

# 中文说明

OneclickAI 在本机运行，项目没有自营账号、分析、遥测或请求中转服务。由你配置的供应商、网关和工作流服务器适用各自的数据保留政策。

## 哪些操作会发送数据

| 操作 | 接收方与内容 |
| --- | --- |
| 本地工具、逐处审阅、命令行和 Swift 库 | 在内存中处理，不联网，不写历史。外部程序或 Shell 自行决定文件与日志的处理方式 |
| 服务 → 用 OneclickAI 打开选中文本 | macOS 将选区带入本地工作台，导入动作不会发送或回写内容 |
| 本机 AI | 支持的 Mac 使用 Apple 系统语言模型，每次创建独立会话，传入提示词和准备好的输入。没有远程回退。模型的下载和可用性由系统管理 |
| 查询模型 | 主动点击后向同协议、主机、有效端口的模型列表地址发出一次 GET，保留查询参数及已保存的鉴权，不发送草稿或提示词 |
| 测试供应商连接 | 仅向当前地址发送一次固定的 `ping`、固定指令、模型名及已保存的鉴权信息，可能计费 |
| 工作台 → 供应商 AI | 手动运行后，只向当前选中的一个服务发送处理后的输入、Agent 提示词、实际模型参数和鉴权信息 |
| 跨应用 Agent | 顺序回退可能联系多个供应商。并发比较会调度全部符合条件的不同配置，同时最多 2 到 4 个。重试或兼容性降级可能再次发送同一内容 |
| 浮窗追问 | 再次发送处理后的原文、当前结果和新指令 |
| HTTP 工作流 | 指定地址收到所选方法、请求头和渲染后的请求体。模板可引用原文、处理后文本、语言、分段、应用名称、Bundle ID、工作流信息以及明确引用的全文或字段 |
| 工作流示例、本地预览、复用响应 | 测试文本代替选区和全文，使用虚构的应用身份。预览本身不访问钥匙串、不联网。在已保存的工作流中选择字段会保存路径 |
| 实际请求 | 使用测试文本、示例应用身份和已保存的请求头发送一次请求。服务端可能产生费用、修改或删除数据。复用响应前请确认内容可安全显示 |

新 Agent 默认包含所有已启用的供应商。“仅保留此供应商”会锁定所选配置，以后新启用的供应商仍默认排除。升级后请复核原有的排除规则。Agent 配置读取异常时暂停调用。工作台仅按所选方式运行。

取消无法收回服务器已收到的请求。网络会话禁用共享 URL 缓存、自动 Cookie、已存 URL 凭据及 HTTP 重定向。HTTP 失败时仅显示状态和提示，不展示错误页。即使字段映射失败，成功的 HTTP 响应也可能含有敏感信息。建议使用 HTTPS。普通 HTTP 不加密传输，开启不安全 TLS 会接受不受信任的服务器证书。

## 哪些数据保存在本机

- **钥匙串**。通过专用控件保存的 API Key 和工作流请求头值，分别保存在登录钥匙串的两个不参与同步的通用密码项目中。应用保存凭据引用，发送前会核对协议、主机及实际端口。改变这些信息后需重新保存凭据。路径、查询参数、请求头和网关仍需自行核对。
- **旧配置迁移**。启动时尝试迁移旧版明文凭据，写入并回读验证成功后才会更新偏好设置。失败时旧数据仍含原有明文，相关配置暂停编辑和执行，可在设置中重试。旧备份不受影响。临时签名的应用重新构建后，系统可能再次询问钥匙串访问权限。
- **偏好设置**。界面语言、收藏的工具组合（仅含工具名称）、URL、鉴权前缀、模型参数、Agent 提示词和图标、工作流请求头名称、模板和映射、权限相关偏好、快捷键、应用规则及受管理应用路径均保存在 `UserDefaults`。这些字段没有应用层加密，请勿放入密钥。本机移除凭据不会使服务端密钥失效。仅删除应用也可能留下偏好设置和钥匙串项目。
- **历史记录**。新安装默认关闭，旧配置沿用已有行为。开启后最多保存最近 100 次跨应用 Agent 或工作流成功记录，可能包含原文、结果、时间、应用和 Bundle ID、Agent 或工作流、供应商、语言、自动写回状态和备注。新版追问备注不再保存指令片段，旧记录可能含有。可在历史页暂停、删除或清空。暂停后旧数据仍保留。
- **草稿与复制**。工作台草稿和最近一次可撤销的替换仅在窗口会话中保留。关闭窗口会丢弃草稿。审阅选择、测试文本、示例响应和查询到的模型列表仅临时保留。保存的工作流路径和选中的模型 ID 会写入设置，请勿把敏感信息作为字段名。复制会替换系统剪贴板，复制命令行指令只包含工具名称。从历史打开结果不会删除历史原记录。
- **语言识别**。保存历史或工作流引用语言信息时，用 Apple 本机识别器分析处理后文本的前 768 个字符。

## 权限和剪贴板

命令行和 Swift 库无需以下权限。支持 macOS 服务的应用可以把选区导入工作台，无需授予辅助功能权限。仅打开菜单不会读取选区。跨应用操作通过辅助功能读取选中文字，按需扩展当前行或段落。扩展选区、按范围读取失败、写回校验或明确引用 `selection.fullText` / `selection.fullJSON` 时可能读取焦点输入框全文。仅引用 `selection` 不请求全文。写回前重新核对目标和原选区。安全输入和部分编辑器会阻止这些操作。

复制或粘贴回退可能将原文或生成结果短暂放入系统剪贴板。程序会尝试恢复原内容，避免覆盖期间新复制的内容。其他程序或剪贴板历史工具仍可能保留临时文本。敏感内容建议使用工作台本地工具。Fn 单键规则可能需要输入监控权限，监听器仅根据按键状态区分单键和组合键，不记录键入内容。
