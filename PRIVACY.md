# Privacy · 隐私说明

OneclickAI processes drafts on your device. This source tree contains no project-operated accounts, analytics, telemetry or request relay. A provider, gateway or HTTP server that you configure has its own retention practices.

## When data leaves your device

| Action | Data and recipient |
| --- | --- |
| [Browser demo](Demo/README.md) | GitHub Pages receives a normal web request when you open the hosted page. The demo uses only fictional drafts, keeps choices in page memory and has no analytics or text input. Review and the preset final sentence work without further requests. Each sample keeps its choices and optional sentence in memory when you go back. Reload to reset them. Documentation and download links contact GitHub and its file hosts. The locally built demo works offline. |
| [Benchmark explorer](https://linw-dev.github.io/OneclickAI/benchmarks/#en) | GitHub Pages serves one page of published measurements. Filtering runs locally. The page has no analytics and puts only the language and a public case ID in task links. It does not send or store the search text. Report, source and CSV links open GitHub. |
| [Downloaded reviewer](Portable/README.md) | Open the release HTML directly from disk. It contains the program and fictional examples. It makes no network requests. A local worker can prepare the Swift engine in advance and receives your two drafts only when you compare. Decisions and hand edits stay in the tab. Saving requests a separate unencrypted text download. The page never writes to the source files. |
| Local tools, Compare drafts, review, CLI and Swift libraries | In-memory text processing. No external request or history entry. Number and link flags use local rules. Links are never opened by the scanner. A shell or app using a library controls its own files and logs. |
| `oneclick review` | Reads a pair from stdin or opens two regular files read-only with `--files`. File paths can appear in process listings or shell history. The OS may resolve links or download cloud files. The default report includes line numbers, offsets, lengths and flags. `--check review` and `--check review --flagged` omit the report. Their exit status reveals a difference or the presence of a flag, respectively. `review --keep-flagged` writes the full result to stdout unless you add `--output NEW.txt`. This writes a new, unencrypted file, requesting mode `0600`. An interrupted write can leave partial text on disk. Shell history, logs and redirected files can expose private text. |
| [Private review file](docs/CLI.md#offline-review--离线审阅) | `review --html NEW.html` writes both drafts and their review data to a new local file. The contents are **unencrypted**. The page makes no requests, keeps choices in memory and requests a separate text download only when you save. Reloading resets choices. The HTML still contains both drafts. The browser, extensions, downloads, backups or cloud sync may retain copies or paths. Never share the page or attach it to an issue. |
| Open original or revision | The app reads a copy of the chosen UTF-8 text file, up to 128 KiB per side. It keeps no bookmark and never writes to the source file. The system file picker or a cloud file provider may remember your choice or download a cloud file. |
| Save a copy on Mac | **⌘S** in review saves the current checked text. In the final editor it saves your edited copy. The app writes a new unencrypted UTF-8 file with mode `0600` in a local folder. It refuses existing paths. A crash could leave a hidden temporary file in that folder. macOS can remember recent locations. Local folders may sync to cloud services. |
| Services → Open in OneclickAI | macOS passes the selected text to the local workbench. Import does not submit it or write it back. |
| On-device AI | Uses Apple's system language model on eligible Macs. A new session receives the Agent instructions and prepared text for each run. There is no HTTP provider fallback. macOS manages model availability and downloads. |
| Find models | One explicit GET for a model list on the same scheme, host and effective port, with the configured query and saved authentication. No workbench text or Agent instruction is included. |
| Provider connection test | A single request with a fixed `ping` and fixed instruction, model and saved authentication goes to the configured endpoint. A call may be billable. |
| Workbench → Provider AI | Only the chosen provider receives the processed input, Agent prompt, effective model parameters and configured authentication. Run explicitly with the button or ⌘↩. Retries and compatibility attempts can resend the input to the same provider. |
| Cross-app Agent | The same fields go to the included providers. Sequential fallback may contact multiple providers. Parallel review schedules all distinct configurations, with 2–4 requests in flight. Retries and compatibility attempts may send the input again. |
| Floating result | **Compare** opens the original and proposed write-back in the local workbench without calling a service. Changing the Agent requests a new result for the original input and updates the preferred Agent for that app. A follow-up sends the processed original, chosen output and new instruction to eligible providers. After a failed follow-up, retry uses the last successful output and your new instruction. |
| HTTP workflow | The selected method, configured headers and rendered body go to the specified URL. Templates can include raw or processed text, language, segments, app name and bundle ID, workflow metadata and explicit full-text references. |
| Workflow example, offline preview and response replay | Use the test input for both selection and full text and a fictional app identity. No Keychain lookup or network request by the preview. In a saved workflow, choosing a field stores its path in preferences. |
| Live workflow test | Sends one request with test input, the sample identity and saved headers. A remote action can incur charges, modify data or delete it. Only reuse responses you can safely display. |

New Agents allow all enabled providers by default. **Only this provider** restricts an Agent to the selected configuration, including after more providers are enabled. Check saved settings when upgrading, especially if you previously excluded individual providers. Unreadable Agent settings pause Agent calls. Workbench runs use only the selected mode.

Provider parameters use dot-separated paths such as `options.size`. OneclickAI trims each field and skips empty segments. It omits empty paths, paths over 12 fields and paths starting with `model`, `messages`, `stream` or `response_format` in any letter case. The last enabled value wins for the same exact path. A conflict such as `options` and `options.size`, or two canonically equivalent Unicode spellings of a field at the same level, blocks that provider before a credential lookup. Other eligible providers can still receive the input. Rename or disable the conflicting parameter and check any Agent overrides.

Cross-app actions check for a usable destination before attempting to read your selection. If the chosen workflow, eligible providers, selection mode or write-back mode changes during activation or capture, start again. These checks use local settings. A valid address does not guarantee a working credential or a trustworthy server. Once started, a request uses the settings captured for it.

Closing the panel or choosing another answer before a follow-up or Agent change starts discards the queued request. Cancellation stops pending work where possible. It cannot recall a request already received by a server. Network sessions disable shared URL caches, automatic cookies, stored URL credentials and HTTP redirects. A remote server can still log a request. Unsuccessful HTTP responses are reported by status without showing the error page. A successful response can still contain sensitive information, even when a mapping fails. Use HTTPS. Plain HTTP lacks transport encryption. A workflow with insecure TLS enabled accepts untrusted server certificates.

## What is stored

- **Offline reviewer.** This page keeps the open pair and can hold the previous pair while you change the inputs. A successful new comparison replaces the previous review. Clear, reload or close to end the session. It writes no draft history. A download URL can live for another 30 seconds. Clearing the page cannot erase files, browser data or copies kept by extensions, input methods, clipboard tools, backups or synced folders. Check that your downloads completed before closing.
- **Keychain.** Provider API keys and all workflow header values saved through their dedicated controls use non-synchronizing generic password items in the login Keychain. The app keeps separate provider and workflow collections. It records a credential reference and verifies the saved scheme, host and effective port before sending. Check changes to paths, queries, headers and trusted gateways yourself. Changing the origin requires saving the value again.
- **Migration.** On launch the app tries to move legacy plain-text credentials to the Keychain. It reads the saved values back and checks their UTF-8 bytes before replacing the old preferences. If the write or verification fails, the old preferences still contain plain text. Unlock the Keychain or allow access, then choose **Retry migration** in the affected settings tab. Editing and execution for that category pause until migration succeeds. Previous copies and backups remain unchanged. Ad-hoc rebuilds can prompt macOS to ask for access again.
- **Unreadable settings.** A broken provider or workflow archive stays on disk. Duplicate credential owners or a legacy value alongside a saved reference can also cause this pause. The app leaves the affected category read-only and keeps local tools and the other category available. Check your app version and restore the affected settings from a trusted backup before reopening. Never post preferences, Keychain data or personal text in an issue.
- **Preferences.** Interface language, favorite tool sequence (tool names only), app configuration, provider URLs and header prefixes, parameters, Agent prompts/icons, workflow URLs, header names, templates, mappings, accessibility-related choices, shortcut rules and managed app paths use `UserDefaults`. These fields have no application-level encryption. Keep secrets in the dedicated credential controls. Removing saved credentials locally does not revoke them with the issuing service. Removing the app alone may leave preferences and Keychain items behind.
- **Upgrading.** Before using an Agent or workflow in another app, open the menu bar and check **App**, **After AI runs** and **History on** or **History off**. Starting with 1.5.0, a missing history setting defaults to off. If there is no saved global action or legacy auto-replace choice, the default is **Preview only**. An app-specific action can still override it. Settings saved by earlier versions, including their defaults, stay in effect. Existing history is retained.
- **History** starts off on a new installation. When enabled, the latest 100 successful cross-app Agent or workflow operations can include source and result, time, application and bundle ID, Agent or workflow, provider, language, automatic write-back status and notes. New follow-up notes omit the instruction. Older records may contain part of it.
- **Automatic write confirmed** describes only the automatic action at completion. A “No” can also mean preview or an unconfirmed edit. New records distinguish blocked and unconfirmed automatic writes in Notes. Manual edits leave the record unchanged.
- **Recording starts with the action.** Turning on history during a request leaves that request out. Pausing or clearing history prevents pending requests from adding records, even after recording resumes. Pausing retains existing records. Deleting a record does not remove a copy already opened in the workbench.
- **Saving history.** At 1 MiB of text across the archive, new entries appear immediately while the app encodes the latest history in the background. A crash or force quit can lose pending changes. Pausing, deleting and quitting normally submit the latest changes to preferences before returning. Clearing removes the preference immediately. Earlier background work may briefly hold a copy in memory but cannot restore it. If encoding fails, the previous archive remains. Open History and choose **Retry save**.
- **Drafts** stay in memory for the workbench window session, including the comparison pair and a previous state for restoring edits. Closing the window discards those drafts. Returning from manual editing keeps a changed copy in that review, together with the choices it came from. It stays in memory until you use it as input or discard it. Copying places the text on the system clipboard. Test inputs, sample responses and the fetched model list are transient. Saving a workflow or choosing a model saves the configuration, including any field names or model ID. Keep secrets out of these names.
- **Resume review on Mac.** The workbench remembers choices, the current edit, task navigation and up to 256 undo and redo steps in memory for the current pair. These records use edit numbers. Manual changes end with that review unless you save, copy or use them as input. Changing or importing a draft, running again, switching modes or closing the workbench clears the review progress.
- **Copy** replaces the system clipboard. In a workflow result it copies the visible field. Replace, Append and Compare use the mapped write-back, which can differ. A copied shell command contains tool names only.
- **Language detection.** A saved history record or a workflow that includes language metadata uses Apple's on-device recognizer on the first 768 characters of processed text.

## macOS permissions

On a fresh installation, OneclickAI checks Accessibility access silently and shows an optional guide if access is missing. Only **Request Accessibility** asks macOS for access. **Skip for now**, Esc and the close button leave access unchanged. OneclickAI saves the first-open flag in local preferences and checks access again when you return to the app. Manage access in Privacy & Security under Accessibility or, on macOS 27.3 and later, System & App Protection Override. OneclickAI checks access to the editor before reading or writing. A grant for one editor does not imply access to others.

During setup, the guide checks permission for up to two minutes, including after you switch apps. The floating panel appears only while System Settings is in front. It uses local window metadata to position the panel and does not capture screen images. Dragging shares the app file URL with the drop destination. **Copy App Path** replaces the clipboard with the path, which may include your account name.

The CLI and libraries require none of these permissions. Standard macOS Services can import selected text from a participating app without Accessibility. Opening the menu or choosing **Compare drafts** does not read a selection. The menu’s local tools open in the workbench when OneclickAI lacks Accessibility access or the menu cannot identify an external app. If a selection cannot be read, you can open the workbench and paste the text.

A cross-app action uses Accessibility to read the selection and optionally expand a caret to a line or paragraph. The focused value may be read for that expansion, an unavailable range lookup, verification or an explicit `selection.fullText` / `selection.fullJSON` template. The general `selection` placeholder alone does not request the document. Write-back rechecks the focused editor and original text. Secure input or unsupported editors may prevent it.

**No edit sent** means the current attempt stopped before issuing an editor command. **Last edit unconfirmed** means a command was issued and the change may already be present. A blocked retry keeps this warning. Check the editor before retrying. Direct writes rely on an Accessibility success response. For a paste, confirmation also requires clipboard restoration and an exact match when reading back the inserted text. These messages describe the editor action only. A provider or workflow may already have received a request.

Copy/paste fallback can briefly put text on the system clipboard. The app skips fallback if it cannot snapshot the previous clipboard, including concealed or transient items and snapshots larger than 16 MiB. Its own temporary paste and restoration use the current Mac only. The source app controls what a simulated Copy puts on the clipboard. A changed or ambiguous clipboard can prevent restoration. Clipboard managers may retain copies. Prefer the workbench for sensitive data.

Single-Fn rules can require Input Monitoring. The Fn listener uses key transitions to distinguish single presses and chords and does not log keystrokes.

---

# 中文说明

OneclickAI 在本机运行，项目没有自营账号、分析、遥测或请求中转服务。由你配置的供应商、网关和工作流服务器适用各自的数据保留政策。

## 哪些操作会发送数据

| 操作 | 接收方与内容 |
| --- | --- |
| [网页演示](Demo/README.md) | 打开在线页面时，GitHub Pages 会收到常规网页请求。演示只用虚构草稿，不接收用户文本，不做统计，选择仅保留在页面内存中。审阅和微调预设示例句都无需继续联网。返回审阅时保留示例句，各语言和示例的选择相互独立，刷新后重置。打开文档或下载文件时会访问 GitHub 及其文件服务。本地构建的演示页可离线使用 |
| [性能实测](https://linw-dev.github.io/OneclickAI/benchmarks/#zh) | GitHub Pages 提供内含公开测量数据的单个页面，筛选在本机进行。页面没有统计脚本，不发送或存储搜索词。单项链接只带语言和公开指标编号。查看报告、源码或 CSV 时会访问 GitHub |
| [下载的单文件离线版](Portable/README.md) | 从本机直接打开。发布的 HTML 只含程序和虚构示例，不请求网络。后台线程可提前准备 Swift 引擎，开始对比时才会收到两份稿件。勾选和手动修改留在标签页内，保存时另行请求下载未加密的纯文本，不改写原文件 |
| 本地工具、双稿对比、逐处审阅、命令行和 Swift 库 | 在内存中处理，不发送请求，不写历史。数字和链接由本地规则标记，扫描时不会打开链接。外部程序或 Shell 自行决定文件与日志的处理方式 |
| `oneclick review` | 从标准输入读取两稿，或用 `--files` 以只读方式打开两份普通文件。路径可能留在进程列表和命令历史中。系统可能解析符号链接或下载云端文件。默认报告含行号、偏移、长度和标记。`--check review` 和 `--check review --flagged` 均不输出报告，退出码分别反映两稿有无差异或是否检测到标记。`review --keep-flagged` 默认将整篇成稿写到标准输出。加 `--output 新文件.txt` 时改为写入新文件，申请权限 `0600`。文件未经加密，写入中断时可能留下部分内容。请留意 Shell 命令历史、日志和重定向文件对隐私的影响 |
| [命令行生成的私用审阅页](docs/CLI.md#offline-review--离线审阅) | `review --html 新文件.html` 将两份完整草稿和审阅数据写入新文件，**内容未经加密**。页面本身不发起网络请求，选择保存在内存中，点击保存时才请求另行下载定稿。刷新后勾选重置，HTML 仍含有两稿。浏览器、扩展、下载记录、备份或云同步可能保留文件或路径。请勿分享审阅页或上传到公开反馈 |
| 打开原稿或修订稿 | 每侧读取一份自选 UTF-8 纯文本副本，最多 128 KiB。应用不保留文件访问书签，不改源文件。系统文件选择器或云盘提供商可能记录选择或下载云端文件 |
| Mac 保存副本 | 审阅时按 **⌘S** 保存当前勾选结果，在微调界面则保存手动修改后的成稿。在本机目录新建权限为 `0600` 的 UTF-8 纯文本文件，不加密、不覆盖已有文件。意外退出时可能在该目录留下隐藏的临时文件。macOS 可能记住最近使用的路径，本机目录也可能与云端同步 |
| 服务 → 用 OneclickAI 打开选中文本 | macOS 将选区带入本地工作台，导入动作不会发送或回写内容 |
| 本机 AI | 支持的 Mac 使用 Apple 系统语言模型，每次创建独立会话，传入提示词和准备好的输入。没有远程回退。模型的下载和可用性由系统管理 |
| 查询模型 | 主动点击后向同协议、主机、有效端口的模型列表地址发出一次 GET，保留查询参数及已保存的鉴权，不发送草稿或提示词 |
| 测试供应商连接 | 仅向当前地址发送一次固定的 `ping`、固定指令、模型名及已保存的鉴权信息，可能计费 |
| 工作台 → 供应商 AI | 手动运行后，只向当前选中的一个服务发送处理后的输入、Agent 提示词、实际模型参数和鉴权信息。重试或兼容性尝试可能向同一供应商再次发送输入 |
| 跨应用 Agent | 顺序回退可能联系多个供应商。并发比较会调度全部符合条件的不同配置，同时最多 2 到 4 个。重试或兼容性降级可能再次发送同一内容 |
| 浮窗结果 | “对比”把原文和拟写回内容送到本地工作台，不发请求。切换 Agent 会用原文重新请求并更新该应用的首选 Agent。追问会向符合条件的供应商发送处理后的原文、已采用的结果和新指令。追问失败后重试时，会沿用上次成功的结果和新输入的要求 |
| HTTP 工作流 | 指定地址收到所选方法、请求头和渲染后的请求体。模板可引用原文、处理后文本、语言、分段、应用名称、Bundle ID、工作流信息以及明确引用的全文或字段 |
| 工作流示例、本地预览、复用响应 | 测试文本代替选区和全文，使用虚构的应用身份。预览本身不访问钥匙串、不联网。在已保存的工作流中选择字段会保存路径 |
| 实际请求 | 使用测试文本、示例应用身份和已保存的请求头发送一次请求。服务端可能产生费用、修改或删除数据。复用响应前请确认内容可安全显示 |

新 Agent 默认包含所有已启用的供应商。“仅保留此供应商”会锁定所选配置，以后新启用的供应商仍默认排除。升级后请复核原有的排除规则。Agent 配置读取异常时暂停调用。工作台仅按所选方式运行。

模型参数可用 `options.size` 这样的点分路径。应用会去掉每段两端的空白，跳过空段。空路径、超过 12 层的路径、首层为 `model`、`messages`、`stream` 或 `response_format` 的路径（不区分大小写）不会写入请求。路径完全相同时，最后一个启用的值生效。若同时使用 `options` 和 `options.size`，或同一层的字段名存在规范等价但编码不同的 Unicode 写法，该供应商会在读取凭据前停止。其他可用供应商仍可能收到输入。请重命名或停用冲突参数，并检查 Agent 的覆盖设置。

跨应用处理会先检查目标配置，再尝试读取选区。恢复焦点或读取选区时，如果工作流、可用供应商、选区方式或写回方式发生变化，本次操作会停止，需要重新触发。检查只用本地配置，地址有效并不代表凭据可用或服务可信。请求开始后使用本次确定的配置。

追问或切换 Agent 的请求开始前，关闭浮窗或选用另一份结果都会丢弃排队中的请求。取消无法收回服务器已收到的请求。网络会话禁用共享 URL 缓存、自动 Cookie、已存 URL 凭据及 HTTP 重定向。HTTP 失败时仅显示状态和提示，不展示错误页。即使字段映射失败，成功的 HTTP 响应也可能含有敏感信息。建议使用 HTTPS。普通 HTTP 不加密传输，开启不安全 TLS 会接受不受信任的服务器证书。

## 哪些数据保存在本机

- **单文件离线版**会在本次会话中保留两份稿件。修改输入时仍可恢复上次审阅的两稿，新的对比成功后才会替换之前的审阅。清空、刷新或关闭会结束本次会话。页面不写入草稿历史，下载用的临时链接可再保留约 30 秒。清空页面无法清除已下载的文件、浏览器数据或扩展、输入法、剪贴板工具、备份及同步目录保留的副本。关闭前请核对下载已完成。
- **钥匙串**。通过专用控件保存的 API Key 和工作流请求头值，分别保存在登录钥匙串的两个不参与同步的通用密码项目中。应用保存凭据引用，发送前会核对协议、主机及实际端口。改变这些信息后需重新保存凭据。路径、查询参数、请求头和网关仍需自行核对。
- **旧配置迁移**。启动时尝试将旧版明文凭据移入钥匙串，写入并回读核对 UTF-8 字节后才会更新偏好设置。写入或校验失败时，旧数据仍含明文，该类配置暂停编辑和执行。请解锁钥匙串或允许访问，再到对应设置页点击**重新迁移**。旧副本和备份不受影响。临时签名的应用重新构建后，系统可能再次询问钥匙串访问权限。
- **配置读取失败**。供应商或工作流存档损坏、凭据归属重复、同一行同时有旧明文和已保存凭据引用时，应用会保留原存档，暂停使用和编辑受影响的那类配置。本地工具和另一类配置仍可用。请核对应用版本，从可信备份恢复受影响的配置后重新打开。请勿在公开反馈中附上偏好设置、钥匙串数据或个人原文。
- **偏好设置**。界面语言、收藏的工具组合（仅含工具名称）、URL、鉴权前缀、模型参数、Agent 提示词和图标、工作流请求头名称、模板和映射、权限相关偏好、快捷键、应用规则及受管理应用路径均保存在 `UserDefaults`。这些字段没有应用层加密，请勿放入密钥。本机移除凭据不会使服务端密钥失效。仅删除应用也可能留下偏好设置和钥匙串项目。
- **旧版升级**。首次从其他应用调用 Agent 或工作流前，请在菜单栏核对**选中应用**、**AI 完成后动作**和**记录已开**或**不记历史**。从 1.5.0 开始，没有历史开关记录时默认不记历史。没有保存全局完成动作、也没有旧版自动替换设置时，默认**仅浮窗显示**。针对某个应用的规则仍可覆盖全局选项。旧版写入的设置会继续生效，包括旧版保存的默认值。已有历史不会被清空。
- **历史记录**在新安装时默认关闭。开启后最多保存最近 100 次跨应用 Agent 或工作流成功记录，可能包含原文、结果、时间、应用和 Bundle ID、Agent 或工作流、供应商、语言、自动写回状态和备注。新版追问备注不再保存指令片段，旧记录可能含有。
- **已确认自动写回**只说明完成时的自动操作。“否”也可能是仅预览或写回未确认。新记录会在备注中区分自动写回未发起和已发起但未确认。之后手动写回不会改动记录。
- **记录时机由触发操作时的开关决定。** 请求途中开启历史不会补记当前操作。暂停或清空会阻止已有请求再写入，即使随后恢复记录也一样。暂停后旧记录仍在，删除记录也不会清除已经打开到工作台的副本。
- **历史保存**。历史文本总量达到 1 MiB 后，新增条目会先在界面显示，应用在后台编码最新的记录。崩溃或强制退出可能丢失尚未提交的更改。暂停、删除或正常退出时，应用会同步向偏好设置提交最新变更。清空会立即移除对应的偏好项。已启动的编码工作可能暂时持有内存副本，但无法恢复已清空的历史。编码失败时，旧记录仍在，可到历史页面点**重试保存**。
- **草稿**包括工作台正文、对比中的两份稿件及可恢复的上一次状态，保存在本次窗口的内存中。关闭窗口会丢弃草稿。从微调返回时，修改过的副本和当时的勾选会留在本次审阅的内存中，直到用作工作台原文或放弃修改。复制后，成稿会进入系统剪贴板。测试文本、示例响应和查询到的模型列表仅临时保留。保存的工作流路径和选中的模型 ID 会写入设置，请勿把敏感信息作为字段名。
- **继续审阅**时，Mac 工作台会记得当前两稿的勾选、查看位置、任务跳转路径和最多 256 步撤销与重做记录。这些进度只在内存中按改动编号记录。关闭审阅会清除手动修改，请提前保存副本、复制或用作原文。修改或重新导入稿件、再次运行、切换模式或关闭工作台都会清空审阅进度。
- **复制**会替换系统剪贴板。工作流浮窗复制当前可见字段，替换、增添和对比始终使用映射的写回值，两者可能不同。复制命令行指令只包含工具名称。
- **语言识别**。保存历史或工作流引用语言信息时，用 Apple 本机识别器分析处理后文本的前 768 个字符。

## 权限和剪贴板

全新安装后，OneclickAI 会静默检查辅助功能权限，尚未授权时显示可跳过的引导。只有点**请求辅助功能权限**才会向 macOS 发起请求。点**暂时跳过**、按 Esc 或关闭引导都不会改变权限。应用会在本机偏好设置中记录已首次启动，切回应用时重新检查权限。在「隐私与安全性」的「辅助功能」或 macOS 27.3 起的「系统与App保护覆盖」中管理授权。读写前会检查目标应用的权限，允许访问某个编辑器不会被视为允许访问其他应用。

设置期间，引导会持续检查权限，切换应用后也会检查，最长两分钟。浮窗只在系统设置位于前台时显示，使用本机窗口信息定位，不截取屏幕图像。拖放会向接收方提供应用的文件地址。点「复制应用路径」会用路径替换剪贴板内容，路径可能包含账户名。

命令行和 Swift 库无需以下权限。支持 macOS 服务的应用可以把选区导入工作台，无需授予辅助功能权限。仅打开菜单或选择对比草稿不会读取选区。未授予辅助功能权限或菜单未识别到外部应用时，菜单中的本地工具直接打开工作台。无法读取选区时，可以打开工作台手动粘贴。

跨应用操作通过辅助功能读取选中文字，按需扩展当前行或段落。扩展选区、按范围读取失败、写回校验或明确引用 `selection.fullText` / `selection.fullJSON` 时可能读取焦点输入框全文。仅引用 `selection` 不请求全文。写回前会重新核对焦点输入框和原选区。安全输入和部分编辑器会阻止这些操作。

**未发起写回**表示本次没有向编辑器发出写入命令。**上次写回未确认**表示已经发出命令，原文可能已变更，请先核对再重试。重试被拦截时会保留该提示。直接写入以辅助功能返回成功为准。通过粘贴写入时，还须成功恢复剪贴板并读回完全匹配的文本才能确认。这些提示仅指编辑器操作，供应商或工作流可能已收到请求。

复制或粘贴回退可能将文本短暂放入系统剪贴板。原剪贴板无法完整备份、含隐藏或临时标记、备份超过 16 MiB 时，应用会跳过回退。应用写入的临时粘贴内容及恢复的备份只限本机，模拟复制时的行为由来源应用决定。剪贴板又被修改或复制来源无法判断时，原内容可能无法恢复。其他程序仍可能保留临时文本。敏感内容建议使用工作台本地工具。

Fn 单键规则可能需要输入监控权限，监听器仅根据按键状态区分单键和组合键，不记录键入内容。
