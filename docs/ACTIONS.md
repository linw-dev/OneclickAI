# OneclickAI 动作面板 · Action Palette

动作面板已包含在 [v1.9.2 Mac 版](../README_ZH.md#mac-应用)中。安装后可从菜单栏或快捷键打开，无需编译。

## 菜单栏和动作库

- 单击菜单栏星光图标，先看当前应用和可用动作。输入名称或拼音缩写筛选，用方向键和回车执行。按 **⌘T** 切到手动输入。列表未输入内容时按 **Esc** 关闭，已有搜索词时按一次先清空。
- 按住图标拖动会出现扇形菜单，滑到目标上松开即可执行。松在空隙中会取消。也可以单击列表搜索框右侧的扇形菜单按钮。
- 右键查看当前应用、首选 Agent、快捷键和完成方式。未配置服务时，可先连接模型，或单独配置 HTTP 工作流。
- 在**动作库**按 **⌘F** 查找动作，用「全部 / AI / HTTP」筛选。点动作名称进入详情，点「添加」录制直达键，点「完成后」下的选项指定输出。**⌘K** 搜索整个设置。应用规则里的「菜单栏」页面只运行本地示例。

## 从选区开始

在支持辅助功能的 Mac 应用中选中文字，按 **⌃⇧空格**，输入动作名称或拼音缩写。用方向键选择，按回车运行。**⌘1–9** 对应当前列表中带编号的动作。动作已滚出视野时，先重新定位到该行。按 **Esc** 关闭面板。

- **⌘T** 切换手动输入。多行输入用回车换行，**⌘↩** 执行，**⌘F** 返回搜索。未获得可用选区时，面板可以重新打开供手动输入。未授权应用仍需完成辅助功能授权才能读取真实选区。
- **⌘I** 添加一次性的 AI 指令，临时替换当前 AI 动作的指令。移除指令后可重新选择 HTTP 工作流。临时指令及手动输入都先显示浮窗。
- 快捷键被系统、动作或结果键占用时，在**动作库 → 打开动作面板**重新录制。清除组合键可停用。也可以右键点菜单栏星光，在操作菜单中选择**打开动作面板**。
- 初次使用时，打开**供应商**连接一个模型，或独立创建一个 HTTP 工作流。没有可执行的动作时，面板提供配置入口。已有直达键仍可跳过面板。

## 配置处理结果

在**动作库**点动作名称编辑，点快捷键列设置直达键。**完成后**可选浮窗、替换、增添、复制，或跟随应用规则。优先级从高到低为动作单独设置、应用规则、全局默认。未设置时默认为浮窗。应用列表可以留空，全局快捷键照常可用。在**应用 → 添加应用**中选择需要单独设置的编辑器。点**清空全部**并确认后，专属规则和快捷键会被移除，全局设置、Agent 和工作流保留。

例如在同一编辑器里，翻译可只预览，润色可替换，代码解释可增添到原选区下方。追加只修改本次选区。自动复制使用写回字段，请求期间剪贴板发生变化时改由用户在浮窗中复制。手动输入不记录历史，不能覆盖原应用的选区。

## 连接自己的服务

1. 打开**动作库 → 新建动作 → HTTP 工作流**，填写名称与自己控制的 HTTPS 地址。向导默认发送 POST JSON，模板为 `{"text":{{selection.rawText}}}`。变量由渲染器完成引号与转义。
2. 粘贴虚构的样例响应，如 `{"data":{"title":"登录异常 · 已解决","url":"https://issues.example.com/DEV-2048"}}`。显示字段选 `data.title`，写回字段选 `data.url`。留空写回字段将沿用显示内容。向导的演示不会发请求。
3. 创建后在工作流详情里添加请求头、调整模板或继续[离线调试](WORKFLOWS.md)。运行时可能触发服务端操作，执行前请检查方法、接收方和请求体。浮窗内的复制按钮始终取当前可见内容。
4. 在编辑器选中 `DEV-2048` 并从动作面板运行。确认服务收到原始编号后，再决定要不要启用自动写回。旧工作流保留原模板，若需精确文本，可把 `selection.processed.text` 改为 `selection.rawText`。

## 分享与本地构建

每行动作末尾的 **… → 导出动作模板** 生成单个 JSON 文件。**新建动作 → 导入动作模板** 会创建一个新动作。分享前检查明文指令和请求模板中是否写入了敏感值。模板不带服务地址、独立请求头、凭据绑定、全局快捷键或自动写回规则。导入的 AI 动作需要重新选择供应商，HTTP 动作需要另填地址。文件上限为 256 KiB。

在仓库根目录运行 `./script/build_and_run.sh --actions`。独立预览版位于 `Build/Preview/Actions/OneclickAI.app`，使用单独的设置和钥匙串服务名。首次启动可能需要单独授权。预览版与正式版同开时请避免给它们设置相同的全局快捷键。

## English

The [v1.9.2 Mac app](../README.md#mac-app) includes the action palette. Install the DMG to use the menu or the global shortcut.

For development, run `./script/build_and_run.sh --actions` to build the isolated preview. It uses its own preferences and Keychain service and may need separate Accessibility permission. Avoid assigning the same global shortcut to two running builds.

Click the menu bar sparkle for a searchable list. Type to filter, then use the arrows and Return. Esc clears the query, then closes the list. Press and drag the sparkle for the fan, or use the fan button beside the search field. Right-click the sparkle for app rules and activity. In **Actions**, use **Command-F** to find an action, choose All, AI or HTTP, and click **Add** to record a direct shortcut. **Command-K** searches all settings. The menu under **Apps** is a local simulation.

1. Connect a model under **Providers** or create an independent HTTP action under **Actions → New Action**. Select text in a supported Mac app and press **Control-Shift-Space**. Choose an action with the arrow keys and Return, or use **Command-1–9** on visible rows. Press **Esc** to dismiss. Change or clear the shortcut under **Actions** if it conflicts with an existing binding.
2. **Command-T** switches to typed or pasted input. Return inserts a newline, **Command-Return** runs the action, and **Command-F** focuses search. **Command-I** supplies a one-time AI instruction. Both modes preview the result. Manual input skips history and cannot write to another app.
3. **When done** sets the action’s output. An explicit action choice overrides app rules, then global defaults. Append adds the write-back value below the selection. Automatic copy uses that same field and falls back to the panel if the clipboard changed. Manual copy in the panel copies the visible field.
4. The HTTP wizard previews sample JSON locally. New POST templates use `{{selection.rawText}}` to preserve identifiers such as `DEV-2048`. Set separate display and write-back fields, then open [workflow settings](WORKFLOWS.md) for headers and testing. Live calls can change server data.
5. App rules are optional. Global shortcuts work with an empty list. Use **Apps → Add app** for per-editor settings. Confirm **Clear all** to remove app-specific rules and shortcuts. Global settings, Agents and workflows stay in place.
6. Use the row menu to export a template. Check the unencrypted prompt and body for private content. Under **New Action**, import a JSON template up to 256 KiB. Imports create disconnected actions with preview-only output and no shortcuts. Choose a provider or enter a URL before use.
