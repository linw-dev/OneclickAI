<p align="center"><img src="docs/images/app-icon.png" width="78" alt="OneclickAI 图标"></p>
<h1 align="center">OneclickAI</h1>
<p align="center"><strong>离线对比两份草稿，接受新的措辞，保留核对过的细节。</strong></p>
<p align="center">
  <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-macOS-universal-adhoc.dmg"><img src="docs/images/zh/download-macos.svg" width="226" alt="下载 macOS 版 OneclickAI（DMG）"></a><br>
  Apple Silicon 与 Intel · <strong>未公证预览版</strong><br>
  <a href="#mac-应用">首次打开指南</a> · <a href="https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-macOS-universal-adhoc.dmg.sha256">SHA-256</a>
</p>
<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong> ·
  <a href="https://github.com/linw-dev/OneclickAI/releases/tag/v1.6.3">v1.6.3 发布说明</a> ·
  <a href="#离线审阅页">浏览器离线版</a> · <a href="#命令行与-swift">命令行与 Swift</a> ·
  <a href="https://linw-dev.github.io/OneclickAI/benchmarks/#zh">性能实测</a> · <a href="PRIVACY.md#中文说明">隐私说明</a>
</p>

会议通知润色后，“发送”改成了“分享”，开会时间却从 **15:00** 变成了 **16:00**。取消勾选时间那一处，定稿就能用上“分享”，会议仍定在 **15:00**。

**[试试会议通知](https://linw-dev.github.io/OneclickAI/#zh)** · [找回漏掉的任务](https://linw-dev.github.io/OneclickAI/#zh/tasks) · **[下载离线审阅页](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-offline.html)** · [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-offline.html.sha256)

网页演示只使用虚构内容。想对比**自己的草稿**，下载 HTML 后在电脑上打开即可。它把 Mac 应用的 Swift 对比引擎编译成了 WebAssembly，无需安装、账号、服务器、模型或密钥。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/review-dark.png">
  <img src="docs/images/zh/review.png" width="100%" alt="Mac 应用采用了“分享给团队”的新措辞，划掉修订稿的 16:00，右侧仍显示原定的 15:00。">
</picture>

## 快速开始

### 离线审阅页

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

### Mac 应用

**[下载 macOS 版 v1.6.3](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-macOS-universal-adhoc.dmg)** · DMG，7.1 MB · Apple Silicon 和 Intel · 面向 macOS 13 及以上版本。无需编译或安装 Xcode。

**v1.6.2 打开后立即闪退？** 请用 v1.6.3 替换旧版。此版本修复了在 Apple Silicon Mac（macOS 27.2.1）上报告的启动闪退。无需授予辅助功能权限即可打开工作台。

**这是未公证的预览版。** 应用使用临时签名，没有 Developer ID 签名，macOS 可能会阻止首次打开。若从旧版升级，请先保存草稿、退出应用并阅读[迁移说明](PRIVACY.md#哪些数据保存在本机)。此版本会沿用常规源码构建版的设置。

1. 确认下载来源可信并核对文件，打开 DMG，把 **OneclickAI** 拖到 **Applications（应用程序）**。
2. 推出磁盘映像，在「应用程序」中打开 **OneclickAI**。如果没看到窗口，点菜单栏里的 OneclickAI 图标，打开工作台。
3. 如果 macOS 仅提示无法验证开发者或无法检查恶意软件，请先关闭提示。确认信任这份应用且设备允许时，前往**系统设置 → 隐私与安全性**，找到 OneclickAI，点**仍要打开**并按提示确认。[Apple 说明](https://support.apple.com/zh-cn/102445)

如提示文件损坏、含恶意软件、会损害电脑，或设备策略禁止打开，请停止安装。保持 Gatekeeper 开启。也可以使用[离线审阅页](#离线审阅页)。

**辅助功能权限可选。** 首次启动且尚未授权时，工作台上方会显示引导。点**暂时跳过**或按 **Esc**，就能直接对比草稿、使用本地工具。以后可在**通用 → 权限与状态**中开启。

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

**开关已开，仍显示未授权？** 升级临时签名版后，macOS 可能仍保留旧副本的[授权记录](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)。先保存草稿，从菜单栏的星光图标点「退出应用」，再从「应用程序」启动。若仍未授权，再次退出，推出安装磁盘映像。在「辅助功能」列表中选中 **OneclickAI**，点 **−** 移除该条目。点 **＋**，按 **⇧⌘G**，输入 `/Applications/OneclickAI.app`，添加并打开开关。重新打开应用，查看「通用 → 权限与状态」。无需重置其他应用的权限。

请在系统中确认授权。返回 OneclickAI 会自动检查，也可点**重新检查**。本地工具不需要授权。仅使用单键 Fn 时才可能需要输入监控。

</details>

<details>
<summary><strong>核对 DMG 的 SHA-256</strong></summary>

把 [校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-macOS-universal-adhoc.dmg.sha256) 与 DMG 放在同一文件夹。若保留了原文件名，在这个文件夹的终端中运行下列命令。应看到文件名和 `OK`。如果结果不匹配，请勿打开。校验值只能核对内容是否一致，请另外确认发布来源。

```sh
shasum -a 256 -c OneclickAI-1.6.3-macOS-universal-adhoc.dmg.sha256
```

v1.6.3 DMG 的 SHA-256 为 `4eaa0e02adf57d6fb788f68e860264dac3ae85ad96f8a693d237491ac6fcb300`。

</details>

<details>
<summary><strong>可选 · 从源码构建</strong></summary>

请使用新版 Apple Command Line Tools 或 Xcode 提供的 Swift 6 和 Make。已随附 [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) 源码，构建时无需下载第三方依赖。如需用独立设置试用，把下面的 `make run` 换成 `./script/build_and_run.sh --preview`。

```sh
git clone https://github.com/linw-dev/OneclickAI.git &&
cd OneclickAI &&
git switch --detach v1.6.3 &&
make run
```

也可以下载[源码 ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip) 和 [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip.sha256)。[校验下载文件](docs/CLI.md#get-the-source--获取源码)后解压，进入含 `Package.swift` 的目录运行 `make run`。命令会构建并打开使用本机临时签名的 `Build/OneclickAI.app`。

</details>

#### 试试两份会议通知

在菜单栏可对比不同模型的回复、[整理从 PDF 粘贴的文字](#整理粘贴的文字)，或把选区交给[工作流](docs/WORKFLOWS.md)。工作台的**对比**和**本地工具**无需配置供应商或授予辅助功能权限，不联网，不写入历史记录。

1. 在工作台点**对比**，或按 **⌘2**。未编辑时首次打开会看到两份会议通知示例。如果看到自己的文字，请先保存，再点**载入示例**并确认替换。
2. 按 **⇧⌘D** 审阅，取消勾选时间改动，或选择**1 处标记 → 标记处保留原文**。
3. 按 **⇧⌘E** 微调成稿。在右侧副本按 **⌘↓** 移到文末，再按回车，补上“请带上最新的草图。”左侧可随时切换原稿和修订稿，边写边核对。
4. 按 **⌘S** 将微调后的成稿保存到新的 UTF-8 文件，请选择私有目录和未使用的文件名。也可以按 **⇧⌘C** 复制完整成稿，或按 **⌥⌘↩** 带回本地工具。工作台已有文字时，按钮会显示**替换工作台原文**。替换后可立即按 **⌥⌘Z** 撤销。

<details>
<summary><strong>回去核对勾选时，刚写的几句话会丢吗？</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/final-dark.png">
  <img src="docs/images/zh/final.png" width="100%" alt="左边的修订稿显示 16:00，右边的成稿保留 15:00，并补上了提醒大家带草图的一句话。">
</picture>

按 **Esc** 返回，手动修改会保留到本次审阅结束。再按 **⇧⌘E** 就能继续微调。如果中途改了勾选，可以恢复原勾选接着写，也可以放弃手动修改，从当前预览重新开始。

**⌘S 和 ⇧⌘C 都以当前界面为准。** 在审阅页保存或复制的是勾选结果。想保留自己写的内容，请在关闭审阅前回到微调界面保存副本、复制成稿或用作原文。关闭窗口后，保存的副本仍以未加密的纯文本留在磁盘上。超过 128 KiB 仍可完整保存，再次对比前请分段。

按 **⌘Z** 在审阅时撤销勾选，在微调时撤销输入。继续微调后，按 **Esc** 时保留的手动修改合为一步，可整组撤销或重做。此前已撤销的内容不会带回来。

**退出审阅后想再看一眼？** 点**继续审阅**或按 **⇧⌘D**，就能回到上次查看的改动，勾选和撤销记录也在。点**采用全部**可重置勾选，按 **⌘Z** 可撤销。修改或重新导入稿件、再次运行、切换模式或关闭工作台都会清空这部分进度。

切换模式会保留两份草稿。从浮窗或历史记录发起对比会替换两稿，此时立即在对比页按 **⌥⌘Z** 可恢复上一对。关闭工作台窗口会清空草稿。已打开的文件保持原样。
</details>

<details>
<summary><strong>打开自己的文件，用键盘完成审阅</strong></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/drafts-dark.png">
  <img src="docs/images/zh/drafts.png" width="100%" alt="原稿与修订稿分别提供编辑、粘贴、字节统计和打开文件操作。">
</picture>

可直接粘贴，也可以分别打开两份非空的 UTF-8 纯文本文件。打开文件时保留开头的字节顺序标记（BOM）与原换行，不改写源文件。选择云端文件时，系统文件提供商可能先下载文件。Mac 应用将含有空字节（NUL）的文件视为二进制文件，无法打开，手动写入 NUL 后保存的副本也一样。

打开文件和开始审阅时，**每侧上限为 128 KiB**。粘贴后超出上限时，请分段对比。一次最多可选择 **256 处改动**。

**标记怎么用？** 本地规则会提示部分数值、时刻和 HTTP(S) 链接的变化。数字没变时也可能提示，例如 [20°C 变成 20°F](https://linw-dev.github.io/OneclickAI/#zh/units)，或“2.5 公斤荔枝”变成“2.5 磅荔枝”。“上午八点二十分”改成“下午两点五十分”时，可以一次保留原时段、小时和分钟。菜单显示标记总数，保留其中几处后，批量操作会显示剩余数量。

标记可能遗漏。按 **⌘I** 查看整处内容，保留原文可能一并恢复表格的相邻列或数值前后的文字。若想只保留其中一部分，可按 **⇧⌘E** 直接修改成稿副本。

**任务少了一项？** 打开[调序示例](https://linw-dev.github.io/OneclickAI/#zh/tasks)取消勾选 09:00，「灯光」会出现两次，「座位」却不见了。Mac 应用可以定位相关改动，勾选由你决定。提醒适用于部分编号或时刻不变、任务名唯一的短清单和日程。复制前仍请通读成稿。[识别范围和 Swift 示例](docs/CLI.md#check-moved-tasks--核对调序任务)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/tasks-dark.png">
  <img src="docs/images/zh/tasks.png" width="100%" alt="保留原定的 09:00 灯光后，预览中 10:00 也安排了灯光。选中的 11:00 改动提示座位任务去了哪一行。">
</picture>

| 工作台快捷键 | 操作 |
| --- | --- |
| **⌘1** / **⌘2** / **⌘,** | 回到工作台并保留当前模式 / 对比草稿 / 设置 |
| **⌘O** / **⇧⌘O** | 在对比中打开原稿 / 修订稿 |
| **⌥⌘←** / **⌥⌘→** | 在对比中聚焦原稿 / 修订稿 |
| **⌥⌘Z** | 出现“撤销”时，恢复上一次草稿操作前的内容 |
| **⇧⌘D** | 审阅内容不同的两份草稿，或与输入有差异的完整结果 |
| **⌥⌘↑** / **⌥⌘↓** | 上一处 / 下一处改动 |
| **⌘K** / **⌘I** | 切换当前选择 / 查看完整改动 |
| **⌥⌘J** / **⌥⌘L** / **⌥⌘B** | 下一项缺失或重复的任务 / 在修订稿中的位置 / 返回上次定位 |
| **⌘S** | 将当前勾选结果或微调稿保存为新文件 |
| **⇧⌘E** / **Esc** | 开始或继续微调成稿 / 返回审阅 |
| **⌘Z** / **⇧⌘Z** | 撤销 / 重做一次审阅选择或原生文本编辑 |
| **⇧⌘C** / **⌥⌘↩** | 在审阅或微调中复制当前内容 / 用作原文 |

返回内容未变的草稿时，编辑器会恢复选区，让之前阅读的位置重新可见。进出对比模式会重建编辑器，原生撤销历史会清空。符合恢复条件的上一次草稿操作仍可按 **⌥⌘Z** 撤销。

连续整篇替换至少 128 KiB 的大稿件、累计估算超过 16 MiB 时，应用会限制原生撤销深度，至少保留八组，以降低内存占用。普通键入不会触发此限制。
</details>

<details>
<summary><strong>找回工作台、切换语言或使用独立设置试用</strong></summary>

<img align="right" src="docs/images/zh/menu-empty.png" width="235" alt="历史关闭、未配置供应商时，菜单中仍可使用本地工具和对比草稿。">

在 Mac 菜单栏找到星光图标。点**对比草稿**可以直接进入工作台，不读取其他应用的选区。未授予辅助功能权限或菜单未识别到外部应用时，四个本地工具也会在工作台打开。如果编辑器不支持读取选区，可以打开工作台手动粘贴。

在**通用 → 外观与菜单栏 → 界面语言**选择简体中文或英语，重启后生效。在支持查找的设置列表中可按 **⌘F** 搜索。

运行 `./script/build_and_run.sh --preview` 可使用独立的应用标识和偏好设置。再次运行会重启该预览应用，请先保存草稿。独立预览版不注册 macOS“服务”，请直接粘贴到预览窗口。要试用系统服务，请用 `make run` 构建标准版。

<br clear="right">
</details>

### 命令行与 Swift

在 macOS 或 Linux 上准备好 Swift 6 和 Make。还没有源码时，可下载 [v1.6.3 源码 ZIP](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip) 和 [SHA-256 校验文件](https://github.com/linw-dev/OneclickAI/releases/download/v1.6.3/OneclickAI-1.6.3-source.zip.sha256)。[确认校验通过](docs/CLI.md#get-the-source--获取源码)后解压，在终端进入含 `Makefile` 的目录，先对比随附的[原稿](Demo/original.txt)和[修订稿](Demo/revision.txt)。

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

## 整理粘贴的文字

**修复断行**可以把从 PDF 粘贴的文字接成完整段落。打开**组合**，依次执行**整理空格 → 逐行去重**，还可以收藏这组步骤或复制等效的命令行指令。每次预览都从原文重新计算。想保留某个换行，按 **⇧⌘D** 逐处选择。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/zh/workbench-dark.png">
  <img src="docs/images/zh/workbench.png" width="100%" alt="六行中英文内容修复为三行，段落之间的空行保留下来。">
</picture>

<details>
<summary><strong>查看组合示例，修复 JSON 末尾多余的逗号</strong></summary>

<img src="docs/images/zh/pipeline.png" width="100%" alt="整理空格后逐行去重，把五行内容整理成三行。">

**格式化 JSON** 单独运行，保留键序、重复键、转义写法和 `1e9000` 这样的数字原文。输入 `{"items":[1,2,]}`，点**定位到原文**选中多余的逗号，点**移除多余逗号**只删除这一处。按 **⌘Z** 可以撤销。

在 `["茶","茶"]` 中选中第二个 `"茶"`，点击格式化结果旁的**用作原文**。排版变化后，选中的仍是第二个值。按 **⌥⌘Z** 可以恢复之前的文本和选区。

<img src="docs/images/zh/json-error.png" width="100%" alt="格式错误的 JSON 可以定位到原文，也可以移除多余的逗号。">
</details>

## 文字会发到哪里

| 使用方式 | 如何操作 | 数据去向 |
| --- | --- | --- |
| 本地工具 | 输入、粘贴，或在支持的应用中点**服务 → 用 OneclickAI 打开选中文本** | 在本机处理。系统服务只导入选区副本，不会发出请求或改动原文 |
| 本机 AI | 选择 Agent 后按 **⌘↩** | Apple 本机 Foundation Models 会话。模型不可用时禁止运行，不会转发给供应商 |
| 供应商 AI | 在工作台选定一个供应商，按 **⌘↩** | 仅该配置收到处理后的文字、提示词和模型参数 |
| HTTP 工作流 | 先试[离线示例](docs/WORKFLOWS.md)，再配置请求和响应字段 | 本地预览不联网。实际请求会把请求头和渲染后的请求体发送到指定 URL |

本机 AI 需要兼容的 Apple Silicon Mac、macOS 26 或更高版本、包含 Foundation Models SDK 的构建，以及可用的 Apple 智能模型。两种 AI 模式的输入上限为 12,000 个字符，模型本身的上下文可能更短。流式回复中断时，工作台会保留可选取的预览，禁用需要完整结果的操作。工作台不写历史。

### 在原来的编辑器里使用

在其他应用中选中文字，点菜单栏的星光图标，再选择操作。跨应用读取和写回需要辅助功能权限。本地工具会先预览，新安装时 Agent 和工作流也默认先展示浮窗。升级后仍沿用已保存的设置，请先核对菜单中的**选中应用**、**AI 完成后动作**与历史开关。在已完成的浮窗结果上点**对比**，可在工作台并排查看原选区和拟写回的文本，对比本身不会修改原文。浮窗也可直接复制、增添或回填替换。接收方、目标编辑器或选区变化时，操作可能被阻止。

**未发起写回**表示本次操作在向编辑器写入前已停止。**上次写回未确认**表示原文可能已经变更。重试前请先回原应用核对，尤其要避免重复增添。

工作流的两个字段不同时，**复制**取当前可见的内容，**对比回填内容**、**增添**和**回填替换**均使用实际写回的字段。[查看两个字段的示例](docs/WORKFLOWS.md)

<p align="center"><img src="docs/images/zh/comparison.png" width="566" alt="浮窗里的两份示例译文，可选择采用哪份结果，再追问、复制、增添或回填"></p>

在**通用 → 工作流与处理**中勾选**并发比较供应商结果**，完成动作设为**仅浮窗显示**时生效。可用配置去重后排队，并发上限可设为 2 至 4 个请求，先显示第一份成功返回的结果。多个服务可能收到同一段文字。关闭此选项或启用自动写回时，按优先级逐个尝试。追问会再次发送处理后的原文、当前结果和新指令。

<details>
<summary><strong>连接供应商、限制 Agent 的发送范围和设置快捷键</strong></summary>

<img src="docs/images/zh/provider.png" width="100%" alt="供应商配置中有模型查询、钥匙串保存、连接测试和明文 HTTP 提醒">

1. 打开**供应商**，核对 Base URL 和模型 ID。需要鉴权时使用**保存到钥匙串**。新安装时 33 个可编辑的预置配置全部关闭。
2. **查询模型**会使用已保存的凭据向同源地址发出一次 GET，不发送草稿。列表会略过规范等价但编码不同的同名选项，可以手动填写精确的模型 ID。**测试连接**只发送一次固定的 `ping`，可能计费。
3. 打开**启用此供应商**。新 Agent 默认包含所有已启用的供应商。
4. 如需限制发送范围，打开 **Agent** 页选择目标 Agent。在**供应商与参数覆盖**中选中供应商，点**仅保留此供应商**。以后新启用的供应商不会自动加入。使用快捷键前请核对发送范围。

**用 OpenAI 翻译文本**时，Base URL 填 `https://api.openai.com/v1`，Model 填 `gpt-5.4-mini`。`gpt-transcribe` 需要音频输入。遇到 404 时，检查模型 ID、聊天接口支持和项目访问权限。

**升级后**通过「新增供应商」单独添加预置，无需恢复默认。旧代理配置会作为自定义兼容接口保留。选择与密钥匹配的地区，阿里云请替换工作空间 ID，Azure 请替换资源名并填写部署名称，LM Studio 请查询或填写已加载的模型 ID。

客户端使用 OpenAI 兼容的 Chat Completions 协议。预置包括 Ollama、vLLM、LM Studio、OpenAI、Azure OpenAI、Claude、Gemini、DeepSeek、OpenRouter、Groq、Qwen、百度千帆、腾讯混元等。请核对实际地址、模型、协议和功能支持，部分服务需要兼容网关。瞬时错误时每个供应商最多重试两次。HTTP 400 后的兼容性尝试可能再次发送原文。

可以调整提示词、供应商参数覆盖、快捷键和按应用区分的完成动作。单按 Fn 可能需要输入监控权限。不配置全局快捷键也能通过菜单操作。
</details>

## 历史记录与隐私

<img align="right" src="docs/images/zh/menu.png" width="196" alt="开启历史后的菜单栏示例，包含本地工具与七日趋势。">

新安装时历史记录默认关闭。开启后最多保留最近 100 条跨应用 Agent 或工作流成功记录，包括原文和结果。可以搜索，也可将一条记录的原文和结果放回工作台对比。暂停会保留已有记录。暂停或清空后，在途请求也不会补写历史。

较大的历史记录会在后台保存。正常退出时应用会补写，强制退出可能丢失最近尚未保存的记录。

供应商密钥和工作流请求头值保存在钥匙串。URL、提示词、模板和已开启的历史保存在偏好设置中，请勿在这些字段放入密钥。全文变量可能发送选区之外的内容，剪贴板工具可能保留临时副本。[数据流与权限说明](PRIVACY.md#哪些操作会发送数据) · [私密报告漏洞](SECURITY.md)

<br clear="right">

## Apple Silicon 实测

| 本机操作 | v1.5.0（毫秒） | v1.6.0（毫秒） | 耗时比（旧 / 新） |
| --- | ---: | ---: | ---: |
| 超长网址的路径以中文开头，仅对比 | 16.118 | 2.202 | 7.37× |
| 同一对草稿经命令行管道读写，保留原链接 | 20.595 | 6.483 | 3.17× |
| 短链接，命令行管道读写 | 2.824 | 2.797 | 1.01× |
| 对比金额和百分比，新版可分别取舍 | 0.00796 | 0.01313 | 0.62× |
| Swift 库保留 45,000 条混合数字编号的列表项 | 7.781 | 5.481 | 1.41× |
| 本地解码 16,384 段消息，同时保留两份旧预览 | 102.70 | 36.35 | 2.83× |
| 修改 256 KiB JSON 开头附近的字母，等到结果首屏排版完成 | 429.53 | 363.59 | 1.18× |

首行的 120,045 字节压力样本把「讲义」放在很长的链接路径开头。单测 Swift 对比函数，耗时比为 **7.37 倍**。计入进程启动和读写后为 **3.17 倍**。日常短链接的整条命令两版都约 2.8 毫秒。金额与百分比能分开勾选后，对比多用约 5 微秒。流式测试的进程峰值内存从 16.4 增至 17.1 MiB。

测试使用一台 Apple M6 Mac 和合成输入，不含网络、模型与屏幕绘制耗时。最后一行包含 80 毫秒等待，比较两组各 18 次的中位数。其余每轮计时 21 次，耗时和逐轮耗时比分别取五轮中位数。[查看全部 208 项](https://linw-dev.github.io/OneclickAI/benchmarks/#zh) · [原始数据与复现方法](docs/PERFORMANCE.md)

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
