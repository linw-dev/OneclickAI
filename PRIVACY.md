# Privacy · 隐私说明

OneclickAI runs on your device. This source tree contains no project-operated accounts, analytics, telemetry or request relay. A provider, gateway or HTTP server that you configure has its own retention practices.

## When data leaves your device

**[Action palette](docs/ACTIONS.md)** — Opening and searching the palette does not read the selection or send text. Running an action sends its input and any temporary instruction to the configured destination. Manual input supplies the entire text for workflow variables and skips history and editor write-back. An action can override an app rule, including automatic copy to the system clipboard. Exported JSON files contain unencrypted instructions or request bodies and mappings. Check those fields before sharing. Dedicated URL, header, provider binding and shortcut settings are excluded.

| Action | Data and recipient |
| --- | --- |
| In-app updates in the Mac DMG | When you check manually or enable scheduled checks, Sparkle requests the [signed feed](https://linw-dev.github.io/OneclickAI/appcast.xml) from GitHub Pages. With your approval, it downloads the update from GitHub Releases and its file hosts. These services receive normal request metadata such as your IP address and user agent. Update requests exclude selected text, drafts, history, app rules and API keys. |
| [Mac menu demo](https://linw-dev.github.io/OneclickAI/#en) | GitHub Pages receives a normal web request when you open the site. The action list, HTTP lookup and write-back use only fictional examples in the browser. The page accepts no real selections, calls no external model, writes nothing to the system clipboard and makes no changes to other apps. There is no analytics script. Documentation and download links contact GitHub and its file hosts. |
| [Draft comparison examples](Demo/README.md) | The separate meeting and task examples use fictional drafts. Review choices and the optional preset sentence stay in page memory. Reloading resets them. The locally built demo works offline. |
| [Benchmark explorer](https://linw-dev.github.io/OneclickAI/benchmarks/#en) | GitHub Pages serves one page of published measurements. Filtering runs locally. The page has no analytics and puts only the language and a public case ID in task links. It does not send or store the search text. Report, source and CSV links open GitHub. |
| [Downloaded reviewer](Portable/README.md) | Open the release HTML directly from disk. It contains the program and fictional examples. It makes no network requests. A local worker can prepare the Swift engine in advance and receives your two drafts only when you compare. Decisions and hand edits stay in the tab. Saving requests a separate unencrypted text download. The page never writes to the source files. |
| CLI and Swift libraries | In-memory text processing. No external request or history entry. Number and link flags use local rules. Links are never opened by the scanner. A shell or app using a library controls its own files and logs. |
| `oneclick review` | Reads a pair from stdin or opens two regular files read-only with `--files`. File paths can appear in process listings or shell history. The OS may resolve links or download cloud files. The default report includes line numbers, offsets, lengths and flags. `--check review` and `--check review --flagged` omit the report. Their exit status reveals a difference or the presence of a flag, respectively. `review --keep-flagged` writes the full result to stdout unless you add `--output NEW.txt`. This writes a new, unencrypted file, requesting mode `0600`. An interrupted write can leave partial text on disk. Shell history, logs and redirected files can expose private text. |
| [Private review file](docs/CLI.md#offline-review--离线审阅) | `review --html NEW.html` writes both drafts and their review data to a new local file. The contents are **unencrypted**. The page makes no requests, keeps choices in memory and requests a separate text download only when you save. Reloading resets choices. The HTML still contains both drafts. The browser, extensions, downloads, backups or cloud sync may retain copies or paths. Never share the page or attach it to an issue. |
| Find models | One explicit GET for a model list on the same scheme, host and effective port, with the configured query and saved authentication. No selected text or Agent instruction is included. |
| Provider connection test | A single request with a fixed `ping` and fixed instruction, model and saved authentication goes to the configured endpoint. A call may be billable. |
| Embedded previews in General and Apps | The action list, trends and result panel use local samples. They do not read the selection, contact a provider, update the clipboard or write to the editor. Changes to your app rules and button layout are saved immediately. |
| Result panel sample | The sample runs locally with fictional results. Follow-ups and write-back are simulated. Copy updates the system clipboard. |
| Cross-app Agent | Eligible providers receive the processed input, Agent instructions, model parameters and configured authentication. Sequential fallback may contact multiple providers. Parallel review schedules all distinct configurations, with 2–4 requests in flight. Retries and compatibility attempts may send the input again. |
| Floating result | Changing the Agent requests a new result for the original input and leaves the app’s preferred Agent unchanged. A follow-up sends the processed original, chosen output and new instruction to eligible providers. After a failed follow-up, retry uses the last successful output and your new instruction. |
| HTTP workflow | The selected method, configured headers and rendered body go to the specified URL. Templates can include raw or processed text, language, segments, app name and bundle ID, workflow metadata and explicit full-text references. |
| Workflow example, offline preview and response replay | Use the test input for both selection and full text and a fictional app identity. No Keychain lookup or network request by the preview. In a saved workflow, choosing a field stores its path in preferences. |
| Live workflow test | Sends one request with test input, the sample identity and saved headers. A remote action can incur charges, modify data or delete it. Only reuse responses you can safely display. |

New Agents allow all enabled providers by default. **Only this provider** restricts an Agent to the selected configuration, including after more providers are enabled. Check saved settings when upgrading, especially if you previously excluded individual providers. Unreadable Agent settings pause Agent calls.

Provider parameters use dot-separated paths such as `options.size`. OneclickAI trims each field and skips empty segments. It omits empty paths, paths over 12 fields and paths starting with `model`, `messages`, `stream` or `response_format` in any letter case. The last enabled value wins for the same exact path. A conflict such as `options` and `options.size`, or two canonically equivalent Unicode spellings of a field at the same level, blocks that provider before a credential lookup. Other eligible providers can still receive the input. Rename or disable the conflicting parameter and check any Agent overrides.

Cross-app actions check for a usable destination before attempting to read your selection. If the chosen workflow, eligible providers, selection mode or write-back mode changes during activation or capture, start again. These checks use local settings. A valid address does not guarantee a working credential or a trustworthy server. Once started, a request uses the settings captured for it.

Closing the panel or choosing another answer before a follow-up or Agent change starts discards the queued request. Cancellation stops pending work where possible. It cannot recall a request already received by a server. Provider and workflow sessions disable shared URL caches, automatic cookies, stored URL credentials and HTTP redirects. A remote server can still log a request. Unsuccessful HTTP responses are reported by status without showing the error page. A successful response can still contain sensitive information, even when a mapping fails. Use HTTPS. Plain HTTP lacks transport encryption. A workflow with insecure TLS enabled accepts untrusted server certificates.

## What is stored

- **Offline reviewer.** This page keeps the open pair and can hold the previous pair while you change the inputs. A successful new comparison replaces the previous review. Clear, reload or close to end the session. It writes no draft history. A download URL can live for another 30 seconds. Clearing the page cannot erase files, browser data or copies kept by extensions, input methods, clipboard tools, backups or synced folders. Check that your downloads completed before closing.
- **Keychain.** Provider API keys and all workflow header values saved through their dedicated controls use non-synchronizing generic password items in the login Keychain. The app keeps separate provider and workflow collections. It records a credential reference and verifies the saved scheme, host and effective port before sending. Check changes to paths, queries, headers and trusted gateways yourself. Changing the origin requires saving the value again.
- **Migration.** On launch the app tries to move legacy plain-text credentials to the Keychain. It reads the saved values back and checks their UTF-8 bytes before replacing the old preferences. If the write or verification fails, the old preferences still contain plain text. Unlock the Keychain or allow access, then choose **Retry migration** in the affected settings tab. Editing and execution for that category pause until migration succeeds. Previous copies and backups remain unchanged. Ad-hoc rebuilds can prompt macOS to ask for access again.
- **Unreadable settings.** A broken provider or workflow archive stays on disk. Duplicate credential owners or a legacy value alongside a saved reference can also cause this pause. The app leaves the affected category read-only and keeps the other category available. Check your app version and restore the affected settings from a trusted backup before reopening. Never post preferences, Keychain data or personal text in an issue.
- **Preferences.** Interface language, app configuration, provider URLs and header prefixes, parameters, Agent prompts/icons, workflow URLs, header names, templates, mappings, accessibility-related choices, shortcut rules and managed app paths use `UserDefaults`. These fields have no application-level encryption. Keep secrets in the dedicated credential controls. Removing saved credentials locally does not revoke them with the issuing service. Removing the app alone may leave preferences and Keychain items behind.
- **Update settings.** Sparkle stores your check preference and last check time locally. You can turn off scheduled checks in **General → Updates** and still check manually. Standard source builds omit Sparkle.
- **App rules.** New installations start with an empty list. On upgrade, the app hides the original eight presets only if the full list is untouched and has no custom rules. **Apps → More → Clear all app rules** asks before removing the list, preferred Agents for individual apps, app-specific shortcuts and exceptions, automatic selection overrides and result handling overrides. Global settings, Agents, workflows and history are retained.
- **Upgrading.** Before using an Agent or workflow in another app, right-click the menu bar sparkle to open the details panel. Check **App**, **After AI runs** and **History on** or **History off**. Starting with 1.5.0, a missing history setting defaults to off. If there is no saved global action or legacy auto-replace choice, the default is **Preview only**. App rules can override the global default. An explicit choice under Actions takes priority over both. Saved history and result preferences stay in effect. Existing history is retained.
- **History** starts off on a new installation. When enabled, the latest 100 successful cross-app Agent or workflow operations can include source and result, time, application and bundle ID, Agent or workflow, provider, language, automatic write-back status and notes. New follow-up notes omit the instruction. Older records may contain part of it.
- **Automatic write confirmed** describes only the automatic action at completion. A “No” can also mean preview or an unconfirmed edit. New records distinguish blocked and unconfirmed automatic writes in Notes. Manual edits leave the record unchanged.
- **Recording starts with the action.** Turning on history during a request leaves that request out. Pausing or clearing history prevents pending requests from adding records, even after recording resumes. Pausing retains existing records.
- **Saving history.** At 1 MiB of text across the archive, new entries appear immediately while the app encodes the latest history in the background. A crash or force quit can lose pending changes. Pausing, deleting and quitting normally submit the latest changes to preferences before returning. Clearing removes the preference immediately. Earlier background work may briefly hold a copy in memory but cannot restore it. If encoding fails, the previous archive remains. Open History and choose **Retry save**.
- **Temporary data.** Test inputs, sample responses and the fetched model list are transient. Saving a workflow or choosing a model saves the configuration, including any field names or model ID. Keep secrets out of these names.
- **Copy** replaces the system clipboard. In a workflow result it copies the visible field. Automatic copy, Replace and Append use the mapped write-back field, which can differ. Automatic copy falls back to a preview if the clipboard changed while waiting for a response.
- **Language detection.** A saved history record or a workflow that includes language metadata uses Apple's on-device recognizer on the first 768 characters of processed text.

## macOS permissions

On a fresh installation, OneclickAI checks Accessibility access silently and shows an optional guide if access is missing. Choose **Request Accessibility** in the guide to ask macOS for access, or use **Request access** under **General → Permissions & status → Accessibility** later. **Skip for now**, Esc and the close button leave access unchanged. OneclickAI saves the first-open flag in local preferences and checks access again when you return to the app. Manage access in Privacy & Security under Accessibility or, on macOS 27.3 and later, System & App Protection Override. OneclickAI checks access to the editor before reading or writing. A grant for one editor does not imply access to others.

During setup, the guide checks permission for up to two minutes, including after you switch apps. The floating panel appears only while System Settings is in front. It uses local window metadata to position the panel and does not capture screen images. Dragging shares the app file URL with the drop destination. **Copy App Path** replaces the clipboard with the path, which may include your account name.

Opening the menu does not read a selection. Agents and workflows need Accessibility to read or change selected text in another app. The result panel sample, offline workflow preview, offline reviewer, CLI and Swift libraries need neither Accessibility nor Input Monitoring.

A cross-app action uses Accessibility to read the selection and optionally expand a caret to a line or paragraph. The focused value may be read for that expansion, an unavailable range lookup, verification or an explicit `selection.fullText` / `selection.fullJSON` template. The general `selection` placeholder alone does not request the document. Write-back rechecks the focused editor and original text. Secure input or unsupported editors may prevent it.

**No edit sent** means the current attempt stopped before issuing an editor command. **Last edit unconfirmed** means a command was issued and the change may already be present. A blocked retry keeps this warning. Check the editor before retrying. Direct writes rely on an Accessibility success response. For a paste, confirmation also requires clipboard restoration and an exact match when reading back the inserted text. These messages describe the editor action only. A provider or workflow may already have received a request.

Copy/paste fallback can briefly put text on the system clipboard. The app skips fallback if it cannot snapshot the previous clipboard, including concealed or transient items and snapshots larger than 16 MiB. Its own temporary paste and restoration use the current Mac only. The source app controls what a simulated Copy puts on the clipboard. A changed or ambiguous clipboard can prevent restoration. Clipboard managers may retain copies. Avoid using clipboard fallback with sensitive data.

Only shortcuts that use **Fn alone** may need Input Monitoring. Standard keyboard combinations work without it. When you open Input Monitoring settings through OneclickAI, the floating guide helps you enable the app and refreshes the status after permission is granted. The Fn listener uses key transitions to distinguish single presses and chords and does not log keystrokes.

---

# 中文说明

OneclickAI 在本机运行，项目没有自营账号、分析、遥测或请求中转服务。由你配置的供应商、网关和工作流服务器适用各自的数据保留政策。

## 哪些操作会发送数据

**[动作面板](docs/ACTIONS.md)**　打开面板、搜索动作都不会读取选区或发送文本。运行时才会把输入和临时指令发送到配置的目标。手动输入仅使用填写的内容作为工作流选区和全文，不记录历史，也不写回原应用。单个动作可以覆盖应用规则，包括自动复制到系统剪贴板。导出的 JSON 模板会明文保存指令或请求体与字段映射，分享前请检查内容。单独设置的地址、请求头、供应商绑定和快捷键不会导出。

| 操作 | 接收方与内容 |
| --- | --- |
| Mac 发行版的应用内更新 | 手动检查或允许定期检查后，Sparkle 会向 GitHub Pages 请求[已签名的更新源](https://linw-dev.github.io/OneclickAI/appcast.xml)。经你同意后，才从 GitHub Releases 及其文件服务下载更新。服务方会收到 IP 地址、用户代理等常规请求信息。更新请求不含选区、草稿、历史、应用规则或 API Key。 |
| [Mac 菜单操作演示](https://linw-dev.github.io/OneclickAI/#zh) | 打开网站时，GitHub Pages 会收到常规网页请求。动作列表、HTTP 示例和回填操作都在本机模拟，仅使用虚构数据。网页不接收真实选文、不调用外部模型、不写系统剪贴板，也不改动其他应用。页面没有统计脚本。打开文档或下载文件时会访问 GitHub 及其文件服务 |
| [草稿对比示例](Demo/README.md) | 独立的会议通知、任务等示例只用虚构草稿。审阅选择与可选的预设示例句留在页面内存中，刷新后重置。本地构建的演示页可离线使用 |
| [性能实测](https://linw-dev.github.io/OneclickAI/benchmarks/#zh) | GitHub Pages 提供内含公开测量数据的单个页面，筛选在本机进行。页面没有统计脚本，不发送或存储搜索词。单项链接只带语言和公开指标编号。查看报告、源码或 CSV 时会访问 GitHub |
| [下载的单文件离线版](Portable/README.md) | 从本机直接打开。发布的 HTML 只含程序和虚构示例，不请求网络。后台线程可提前准备 Swift 引擎，开始对比时才会收到两份稿件。勾选和手动修改留在标签页内，保存时另行请求下载未加密的纯文本，不改写原文件 |
| 命令行和 Swift 库 | 在内存中处理，不发送请求，不写历史。数字和链接由本地规则标记，扫描时不会打开链接。外部程序或 Shell 自行决定文件与日志的处理方式 |
| `oneclick review` | 从标准输入读取两稿，或用 `--files` 以只读方式打开两份普通文件。路径可能留在进程列表和命令历史中。系统可能解析符号链接或下载云端文件。默认报告含行号、偏移、长度和标记。`--check review` 和 `--check review --flagged` 均不输出报告，退出码分别反映两稿有无差异或是否检测到标记。`review --keep-flagged` 默认将整篇成稿写到标准输出。加 `--output 新文件.txt` 时改为写入新文件，申请权限 `0600`。文件未经加密，写入中断时可能留下部分内容。请留意 Shell 命令历史、日志和重定向文件对隐私的影响 |
| [命令行生成的私用审阅页](docs/CLI.md#offline-review--离线审阅) | `review --html 新文件.html` 将两份完整草稿和审阅数据写入新文件，**内容未经加密**。页面本身不发起网络请求，选择保存在内存中，点击保存时才请求另行下载定稿。刷新后勾选重置，HTML 仍含有两稿。浏览器、扩展、下载记录、备份或云同步可能保留文件或路径。请勿分享审阅页或上传到公开反馈 |
| 查询模型 | 主动点击后向同协议、主机、有效端口的模型列表地址发出一次 GET，保留查询参数及已保存的鉴权，不发送选区或提示词 |
| 测试供应商连接 | 仅向当前地址发送一次固定的 `ping`、固定指令、模型名及已保存的鉴权信息，可能计费 |
| 「通用」和「应用」内嵌预览 | 动作列表、趋势图和结果窗口使用本地示例，不读取选区、不调用供应商、不改剪贴板，也不写入编辑器。对应用规则和按钮布局的修改会立即保存 |
| 结果窗口 → 用示例试一试 | 使用虚构内容在本机练习。追问、回填替换和增添仅模拟，复制会更新系统剪贴板 |
| 跨应用 Agent | 符合条件的供应商会收到处理后的输入、Agent 提示词、实际模型参数和配置的鉴权信息。顺序回退可能联系多个供应商。并发比较会调度全部符合条件的不同配置，同时最多 2 到 4 个。重试或兼容性降级可能再次发送同一内容 |
| 浮窗结果 | 切换 Agent 会用原文重新请求，保留该应用的首选 Agent。追问会向符合条件的供应商发送处理后的原文、已采用的结果和新指令。追问失败后重试时，会沿用上次成功的结果和新输入的要求 |
| HTTP 工作流 | 指定地址收到所选方法、请求头和渲染后的请求体。模板可引用原文、处理后文本、语言、分段、应用名称、Bundle ID、工作流信息以及明确引用的全文或字段 |
| 工作流示例、本地预览、复用响应 | 测试文本代替选区和全文，使用虚构的应用身份。预览本身不访问钥匙串、不联网。在已保存的工作流中选择字段会保存路径 |
| 实际请求 | 使用测试文本、示例应用身份和已保存的请求头发送一次请求。服务端可能产生费用、修改或删除数据。复用响应前请确认内容可安全显示 |

新 Agent 默认包含所有已启用的供应商。“仅保留此供应商”会锁定所选配置，以后新启用的供应商仍默认排除。升级后请复核原有的排除规则。Agent 配置读取异常时暂停调用。

模型参数可用 `options.size` 这样的点分路径。应用会去掉每段两端的空白，跳过空段。空路径、超过 12 层的路径、首层为 `model`、`messages`、`stream` 或 `response_format` 的路径（不区分大小写）不会写入请求。路径完全相同时，最后一个启用的值生效。若同时使用 `options` 和 `options.size`，或同一层的字段名存在规范等价但编码不同的 Unicode 写法，该供应商会在读取凭据前停止。其他可用供应商仍可能收到输入。请重命名或停用冲突参数，并检查 Agent 的覆盖设置。

跨应用处理会先检查目标配置，再尝试读取选区。恢复焦点或读取选区时，如果工作流、可用供应商、选区方式或写回方式发生变化，本次操作会停止，需要重新触发。检查只用本地配置，地址有效并不代表凭据可用或服务可信。请求开始后使用本次确定的配置。

追问或切换 Agent 的请求开始前，关闭浮窗或选用另一份结果都会丢弃排队中的请求。取消无法收回服务器已收到的请求。供应商和工作流的网络会话禁用共享 URL 缓存、自动 Cookie、已存 URL 凭据及 HTTP 重定向。HTTP 失败时仅显示状态和提示，不展示错误页。即使字段映射失败，成功的 HTTP 响应也可能含有敏感信息。建议使用 HTTPS。普通 HTTP 不加密传输，开启不安全 TLS 会接受不受信任的服务器证书。

## 哪些数据保存在本机

- **单文件离线版**会在本次会话中保留两份稿件。修改输入时仍可恢复上次审阅的两稿，新的对比成功后才会替换之前的审阅。清空、刷新或关闭会结束本次会话。页面不写入草稿历史，下载用的临时链接可再保留约 30 秒。清空页面无法清除已下载的文件、浏览器数据或扩展、输入法、剪贴板工具、备份及同步目录保留的副本。关闭前请核对下载已完成。
- **钥匙串**。通过专用控件保存的 API Key 和工作流请求头值，分别保存在登录钥匙串的两个不参与同步的通用密码项目中。应用保存凭据引用，发送前会核对协议、主机及实际端口。改变这些信息后需重新保存凭据。路径、查询参数、请求头和网关仍需自行核对。
- **旧配置迁移**。启动时尝试将旧版明文凭据移入钥匙串，写入并回读核对 UTF-8 字节后才会更新偏好设置。写入或校验失败时，旧数据仍含明文，该类配置暂停编辑和执行。请解锁钥匙串或允许访问，再到对应设置页点击**重新迁移**。旧副本和备份不受影响。临时签名的应用重新构建后，系统可能再次询问钥匙串访问权限。
- **配置读取失败**。供应商或工作流存档损坏、凭据归属重复、同一行同时有旧明文和已保存凭据引用时，应用会保留原存档，暂停使用和编辑受影响的那类配置。另一类配置仍可用。请核对应用版本，从可信备份恢复受影响的配置后重新打开。请勿在公开反馈中附上偏好设置、钥匙串数据或个人原文。
- **偏好设置**。界面语言、URL、鉴权前缀、模型参数、Agent 提示词和图标、工作流请求头名称、模板和映射、权限相关偏好、快捷键、应用规则及受管理应用路径均保存在 `UserDefaults`。这些字段没有应用层加密，请勿放入密钥。本机移除凭据不会使服务端密钥失效。仅删除应用也可能留下偏好设置和钥匙串项目。
- **更新设置**。Sparkle 在本机保存检查偏好和上次检查时间。可在**通用 → 软件更新**关闭自动检查，仍可手动检查。常规源码构建不含 Sparkle。
- **应用规则**。新安装的列表为空。升级时，仅当旧版预置的八个应用完整保留、没有改动且未配置专属规则时，才会隐藏这份预置列表。在**应用 → 更多 → 清空应用规则**中确认后，会移除列表、各应用的首选 Agent、专属快捷键、全局快捷键的应用例外，以及各应用的自动选中和结果处理设置。全局设置、Agent、工作流和历史记录都会保留。
- **旧版升级**。首次从其他应用调用 Agent 或工作流前，请右键点菜单栏的星光图标，在详情面板核对**选中应用**、**AI 完成后动作**和**记录已开**或**不记历史**。从 1.5.0 开始，没有历史开关记录时默认不记历史。没有保存全局完成动作、也没有旧版自动替换设置时，默认**仅浮窗显示**。应用规则可覆盖全局选项，动作库中单独指定的完成方式优先于两者。旧版保存的历史开关和完成方式会继续生效。已有历史不会被清空。
- **历史记录**在新安装时默认关闭。开启后最多保存最近 100 次跨应用 Agent 或工作流成功记录，可能包含原文、结果、时间、应用和 Bundle ID、Agent 或工作流、供应商、语言、自动写回状态和备注。新版追问备注不再保存指令片段，旧记录可能含有。
- **已确认自动写回**只说明完成时的自动操作。“否”也可能是仅预览或写回未确认。新记录会在备注中区分自动写回未发起和已发起但未确认。之后手动写回不会改动记录。
- **记录时机由触发操作时的开关决定。** 请求途中开启历史不会补记当前操作。暂停或清空会阻止已有请求再写入，即使随后恢复记录也一样。暂停后旧记录仍在。
- **历史保存**。历史文本总量达到 1 MiB 后，新增条目会先在界面显示，应用在后台编码最新的记录。崩溃或强制退出可能丢失尚未提交的更改。暂停、删除或正常退出时，应用会同步向偏好设置提交最新变更。清空会立即移除对应的偏好项。已启动的编码工作可能暂时持有内存副本，但无法恢复已清空的历史。编码失败时，旧记录仍在，可到历史页面点**重试保存**。
- **临时数据**。测试文本、示例响应和查询到的模型列表仅临时保留。保存的工作流路径和选中的模型 ID 会写入设置，请勿把敏感信息作为字段名。
- **复制**会替换系统剪贴板。工作流浮窗的复制按钮使用可见字段。自动复制、替换和增添使用写回字段，两者可能不同。等待响应期间剪贴板有变化时，自动复制改为显示浮窗。
- **语言识别**。保存历史或工作流引用语言信息时，用 Apple 本机识别器分析处理后文本的前 768 个字符。

## 权限和剪贴板

全新安装后，OneclickAI 会静默检查辅助功能权限，尚未授权时显示可跳过的引导。可在引导中点**请求辅助功能权限**向 macOS 申请，也可稍后到**通用 → 权限与状态 → 辅助功能**中点**请求权限**。点**暂时跳过**、按 Esc 或关闭引导都不会改变权限。应用会在本机偏好设置中记录已首次启动，切回应用时重新检查权限。在「隐私与安全性」的「辅助功能」或 macOS 27.3 起的「系统与App保护覆盖」中管理授权。读写前会检查目标应用的权限，允许访问某个编辑器不会被视为允许访问其他应用。

设置期间，引导会持续检查权限，切换应用后也会检查，最长两分钟。浮窗只在系统设置位于前台时显示，使用本机窗口信息定位，不截取屏幕图像。拖放会向接收方提供应用的文件地址。点「复制应用路径」会用路径替换剪贴板内容，路径可能包含账户名。

仅打开菜单不会读取选区。Agent 和工作流读取或修改其他应用的选区需要辅助功能权限。结果窗口示例、工作流本地预览、离线审阅页、命令行和 Swift 库都无需辅助功能或输入监控权限。

跨应用操作通过辅助功能读取选中文字，按需扩展当前行或段落。扩展选区、按范围读取失败、写回校验或明确引用 `selection.fullText` / `selection.fullJSON` 时可能读取焦点输入框全文。仅引用 `selection` 不请求全文。写回前会重新核对焦点输入框和原选区。安全输入和部分编辑器会阻止这些操作。

**未发起写回**表示本次没有向编辑器发出写入命令。**上次写回未确认**表示已经发出命令，原文可能已变更，请先核对再重试。重试被拦截时会保留该提示。直接写入以辅助功能返回成功为准。通过粘贴写入时，还须成功恢复剪贴板并读回完全匹配的文本才能确认。这些提示仅指编辑器操作，供应商或工作流可能已收到请求。

复制或粘贴回退可能将文本短暂放入系统剪贴板。原剪贴板无法完整备份、含隐藏或临时标记、备份超过 16 MiB 时，应用会跳过回退。应用写入的临时粘贴内容及恢复的备份只限本机，模拟复制时的行为由来源应用决定。剪贴板又被修改或复制来源无法判断时，原内容可能无法恢复。其他程序仍可能保留临时文本。处理敏感内容时请避免使用剪贴板回退。

只有**单按 Fn** 的快捷键才可能需要输入监控权限，普通组合键无需此权限。通过 OneclickAI 打开输入监控设置时，浮窗会引导你启用应用，授权后自动刷新状态。Fn 监听器仅根据按键状态区分单键和组合键，不记录键入内容。
