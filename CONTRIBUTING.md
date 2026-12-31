# Contributing to OneclickAI · 参与贡献

English and Chinese are both welcome. A small reproducible example often makes a good first contribution. Use invented data and follow the [community guidelines](CODE_OF_CONDUCT.md). Report [security issues privately](SECURITY.md).

欢迎使用中英文。可以从一个虚构的复现样例、一处译文修正或一个有测试的改动开始。请遵守[社区行为准则](CODE_OF_CONDUCT.md)，漏洞通过[私密入口](SECURITY.md)报告。

## Pick a starting point · 从哪里开始

| Task | Source | A useful check |
| --- | --- | --- |
| Fix CLI and Swift text filters · 命令行与 Swift 文本处理 | [OneclickCore](Sources/OneclickCore) | [Core tests](Tests/OneclickCoreTests), `make check-cli` |
| Change how edits are grouped · 草稿分组 | [OneclickReview](Sources/OneclickReview) | [Review tests](Tests/OneclickReviewTests), `make check-replays` |
| Try the browser demos · 网页演示 | [Demo](Demo/README.md) | `make demo`, then try the Mac menu and the five separate HTML reviewer samples in both languages |
| Review files locally in a browser · 单文件离线版 | [Portable](Portable/README.md), [worker](Portable/engine.js), [editor](Portable/edit.js) | `make test-portable` and the [native comparison](Portable/README.md#verify-from-source--从源码验证) |
| Review a fixed pair in HTML · 命令行生成的审阅页 | [Page](Sources/OneclickCLI/ReviewPage.swift), [script](Sources/OneclickCLI/ReviewScript.swift), [style](Sources/OneclickCLI/ReviewStyle.swift) | `make check-cli`, then try the [two fictional notices](docs/CLI.md#offline-review--离线审阅) |
| Improve a shell pipe · 命令行 | [oneclick](Sources/OneclickCLI) | [CLI integration](Scripts/check_cli.py) |
| Improve the result panel · 结果浮窗与快捷键 | [Panel](Sources/OneclickAI/View/Floating) | [Docking](Tests/OneclickAITests/ResultActionDockTests.swift), [keyboard](Tests/OneclickAITests/ResultKeyboardTests.swift), [write-back](Tests/OneclickAITests/PanelDeliveryTests.swift) |
| Handle a provider response · 供应商 | [AI services](Sources/OneclickAI/Service/AI) | [Mock transport](Tests/OneclickAITests/MockTransport.swift), `make integration` |
| Add a workflow fixture · 工作流 | [Workflow](Sources/OneclickAI/Service/Workflow) | [Mapping tests](Tests/OneclickAITests/WorkflowTestModelTests.swift) |
| Improve a translation · 翻译 | [Settings](Sources/OneclickAI/View/Settings) and [resources](Sources/OneclickAI/Resources) | `make screenshots` in both languages |
| Trace cross-app actions · 选区读写 | [App](Sources/OneclickAI/App) and [Accessibility](Sources/OneclickAI/Service/Accessibility) | [Destination checks](Tests/OneclickAITests/SelectionPlanTests.swift), [selection tests](Tests/OneclickAITests/SelectionTests.swift) |

## Build locally · 本地开发

Use Swift 6, Python 3, Git and Make. Both libraries and the CLI support macOS and Linux. The GUI targets macOS 13+. Use macOS 14+ with Swift Testing to run the app tests. The bundled [KeyboardShortcuts](Vendor/KeyboardShortcuts/README.md) sources are used only by the Mac app.

For a change, start a branch in a Git checkout of `main` with `git switch -c my-change`. Already editing at a release tag? Run that command **where you are** to keep the current work on a branch. Use an unused branch name. If you started from the ZIP, keep your edits and copy the changed files into a clone before committing.

准备贡献时，请在 Git 仓库的 `main` 上用 `git switch -c my-change` 新建分支。若已经在发布标签上改过代码，请**直接在当前位置**运行这条命令，把当前工作留在分支上。分支名选一个未使用的名字。若使用的是源码 ZIP，请保留修改，另行克隆仓库并将改过的文件复制进新分支再提交。

**macOS and Linux · 两个平台通用**

```sh
swift run --package-path Examples OfflineDemo
make test check-cli check-package check-replays
```

**Mac app · 仅限 Mac**

```sh
make verify integration
./script/build_and_run.sh --verify
```

The standard `make build` works offline and omits the updater. The release target `make update-release` embeds [Sparkle 2.11.2](ACKNOWLEDGEMENTS.md). For updater changes, follow the [release checklist](docs/RELEASE_CHECKLIST.md). Test with isolated builds and a separate test feed. Keep signing keys out of the repository and build logs.

默认的 `make build` 可离线构建，不含更新器。发行版通过 `make update-release` 集成 [Sparkle 2.11.2](ACKNOWLEDGEMENTS.md)。修改更新功能时，请按[发布检查清单](docs/RELEASE_CHECKLIST.md)使用独立构建和测试更新源，避免签名私钥进入仓库或构建日志。

Launch the interactive preview with separate settings. This restarts the previous preview. 使用独立设置启动交互预览。此命令会重启上一次的预览。

```sh
./script/build_and_run.sh --preview
```

- `make test` uses synthetic inputs, mock HTTP transports, isolated preferences and in-memory credentials. Keep the general clipboard, real Keychain, remote services and other users' windows out of automated tests.
- `make test-release` runs the same tests in Release. On macOS, `make verify` runs both configurations and checks the packaged app, resource bundles and CLI.
- The page created by `oneclick review --html` and the downloaded reviewer share review controls. Run `make check-cli` after changing its styles or script. Check the page policy in `ReviewPage.swift` against the hashes printed by the test. On a Mac, `make screenshots-review` also checks keyboard navigation, undo, redo and the accessible names of invisible edits in WebKit. Keep the policy restrictive and render all draft text as text nodes. Never commit a generated review. 修改离线审阅页后请核对样式和脚本的哈希值，保留页面的内容安全策略。Mac 上可用 `make screenshots-review` 验证键盘定位、撤销、重做和不可见字符的无障碍标签。仅使用虚构样例，切勿提交生成的 HTML。
- Run `make check-demo` on a recent Mac. Open `#en` and `#zh` to check the action list, floating result, simulated copy, replace, append and undo. Open `#en/meeting` and `#zh/meeting` for the five HTML reviewer samples. Keep both demos limited to fictional text and preset actions. Avoid clipboard access, file input and network requests. Personal files belong in the [downloaded reviewer](Portable/README.md).
- `make check-replays` runs 210 edits through OneclickCore and 210 draft pairs through OneclickReview in optimized builds. For changes to grouping, check the exact UTF-8 of both extremes and a mixed preview. Include the UTF-16 ranges and a case where two neighboring values must stay together.
- `make integration` starts a short-lived HTTP server bound to `127.0.0.1`. It checks the production transport, including cancellation and response limits. No third-party endpoint is used.
- `make check-package` builds the browser demo and a deterministic source ZIP. It checks the embedded styles, script, content security policy, sample links and download URLs against the archived files and `VERSION`. It also rebuilds the ZIP with an extra, private test file present and checks that the bytes stay identical. All checks run offline.
- Add new public files to [the sorted source list](Scripts/source-files.txt), one path per line. Unlisted files stay out of the ZIP. `make source-archive` includes local edits to listed files. For a release, commit the reviewed changes and run `make verify-source`. It checks a staged ZIP and checksum against HEAD before replacing the previous pair.
- The package check tags the extracted copy in a disposable local Git repository, runs a SwiftPM [client](Examples/OfflineDemo.swift) with the [documented manifest](docs/CLI.md) and compares its output with the local example. It also runs the [CSV summary commands](docs/PERFORMANCE.md#reproduce--复现) in the extracted copy.
- On a Mac with a desktop session, `--verify` launches a temporary menu bar process in the background, checks that it stays up for two seconds and stops it. This checks startup only. It leaves the ordinary app and the interactive preview in place.
- Use **General → Result panel → Try a sample** to test shortcuts without a provider, Accessibility or Input Monitoring. For permission UI changes, check the separate guide for shortcuts that use Fn alone. Standard combinations should not request Input Monitoring. The preview has its own persistent preferences and credentials. Shortcuts remain system-wide. Avoid assigning the same shortcut in both apps. Use synthetic text and keep live requests disabled.
- `make clean` removes generated build products and caches. Existing source release archives stay in `Build`.

本地开发请使用 Swift 6、Python 3、Git 和 Make。两个库和命令行均可在 macOS 和 Linux 上开发。示例最后一行应为 `Share the draft at 15:00.`。调整审阅分组时，请检查全部采用、全部保留和部分采用的 UTF-8 字节与 UTF-16 高亮范围。可用 `make check-replays` 复核两套固定样例。`make check-package` 会离线核对演示页样式、脚本、内容安全策略、双语示例和下载链接，再从解压副本运行 Swift 示例与性能数据汇总。

改动网页时，请在 Mac 上运行 `make check-demo`。在 `#zh` 和 `#en` 检查动作列表、浮窗、模拟复制、回填替换、增添和撤销。从 `#zh/meeting` 和 `#en/meeting` 检查独立 HTML 审阅器的五组示例。两种演示都只使用虚构文本和预设操作，不访问剪贴板、不接收文件、不发起网络请求。读取个人文件的入口只放在[下载的审阅页](Portable/README.md)中。

应用测试建议使用 macOS 14+。`make verify` 会运行 Debug 和 Release 两套测试，单独复测 Release 可以用 `make test-release`。`make integration` 只连接临时本机服务。`--verify` 在 Mac 桌面会话中启动一个临时菜单栏进程，运行两秒后退出。`--preview` 会重启当前目录的交互预览，独立保存偏好和凭据。在**通用 → 结果窗口 → 用示例试一试**中检查快捷键，无需授权或供应商。修改权限引导时，请单独检查 Fn 单键的引导浮窗，确认普通组合键不会请求输入监控权限。全局快捷键可能冲突，请使用虚构数据和不同的按键组合。新增公开文件时请在[源码清单](Scripts/source-files.txt)按路径排序，每行一项。清单外的文件不会进入 ZIP。`make source-archive` 会打包清单内的本地修改。发布前请提交经过检查的改动，再用 `make verify-source` 核对临时生成的 ZIP 和校验文件。与 HEAD 不一致时会保留原来的版本包。

### If the compiler cannot start · 编译器无法启动

The demo and package checks run short-lived programs from the temporary directory. If you set a custom `TMPDIR` on macOS and even `swiftc --version` fails, try `env -u TMPDIR swiftc --version`. If it succeeds, use `env -u TMPDIR make check-package` to run the check with the system default. On Linux, point `TMPDIR` at a private directory where you can run your own builds.

演示和源码包检查会在临时目录中运行小程序。实测 Apple Swift 6.4.4 可以在中文项目目录中构建，但将 `TMPDIR` 指向中文目录时，连版本查询也可能失败。上述 `env -u TMPDIR` 只对当前命令使用系统默认临时目录。Linux 上请选用允许执行本地构建的私有临时目录。

### Test the downloaded reviewer · 检查单文件离线版

```sh
make test-portable
make check-portable PORTABLE_HTML="$HOME/Downloads/OneclickAI-1.9.2-offline.html"
```

The first command needs Python 3 and a recent Node.js. It tests the release verifier and the native comparison harness without a built file. The second also needs Swift 6, the matching HTML and its SHA-256 file. Use a trusted checkout of the release tag. It checks the interface and pinned module before comparing results. On a Mac, `make screenshots-portable` uses the same `PORTABLE_HTML` setting and runs the sample in offscreen WebKit. See [build and verification](Portable/README.md#build-the-reviewer--构建离线版) if changing the Swift engine. Check the runtime licenses when updating the SDK.

首条命令只需 Python 3 和新版 Node.js，检查发布验证工具及对照测试。第二条还要准备 Swift 6、对应发布标签的可信源码、HTML 和校验文件，会先核对页面及模块，再对比原生结果。Mac 上可为 `make screenshots-portable` 指定相同的 `PORTABLE_HTML`，在离屏 WebKit 中运行示例。修改引擎后请参考[构建说明](Portable/README.md#build-the-reviewer--构建离线版)。更新 SDK 时同步检查运行库许可。

## Before a pull request · 提交前

1. Reproduce the behavior with a short example. Add a test for the edge case and describe how to run it. For performance work include the input size, machine, reference, checks for identical output and [measurement method](docs/PERFORMANCE.md).
2. Keep changes focused. Call out effects on the public Swift API, CLI exit status, persistent preferences, request routing, permissions and cancellation. Consider an issue first for large changes to those areas.
3. For app text, follow the existing `tr(...)` convention and add an English entry in [Localizable.strings](Sources/OneclickAI/Resources/en.lproj/Localizable.strings). Keep format arguments intact. Check light and dark modes, narrow windows and keyboard navigation. Use only reviewed sample renders from `.build/screenshots/en` and `.build/screenshots/zh-Hans` in public materials.
4. Review `git diff --check` and the files to be committed. Keep credentials, real examples, local paths and generated products out of Git. Describe any checks you could not run.
5. Keep licensing and attribution current in [the Mac notices](Sources/OneclickAI/Resources/ThirdPartyNotices.txt) and [the reviewer notices](Portable/NOTICE.txt). Contributions are distributed under the project's [MIT license](LICENSE).

请尽量让每个 PR 解决一个明确的问题，说明复现步骤、修复效果和测试结果。性能改动请附可复现数据。涉及接口、命令行退出码、存储、网络接收方及权限时请说明影响。界面改动同步维护中英文，检查窄窗、深浅色和键盘操作。截图只用虚构数据。请注明未能运行的检查，保留第三方授权和署名。

## Open a pull request · 创建拉取请求

If you cloned this repository and cannot push to it, [fork OneclickAI](https://github.com/linw-dev/OneclickAI/fork) under your GitHub account. Keep your existing clone. After committing, run `git status --short --branch` and `git remote -v` locally to check the branch and remotes. Remote URLs can contain private information.

如果你克隆了本仓库但没有推送权限，请先在 GitHub 上[创建自己的 Fork](https://github.com/linw-dev/OneclickAI/fork)。可以继续用当前目录。提交后在本机用 `git status --short --branch` 和 `git remote -v` 确认分支和远端地址，地址可能含私密信息，请勿公开。

Replace `YOUR-ACCOUNT` and `my-change` below. Add the remote only once. If your fork is already a remote, use its name in the push command. 将下方账号和分支名换成你自己的。只需添加一次远端，若已添加，请直接用已有名称推送。

```sh
git remote add my-fork https://github.com/YOUR-ACCOUNT/OneclickAI.git &&
git push -u my-fork my-change
```

On GitHub, compare your fork’s branch with `linw-dev/OneclickAI` → `main`. Check **Files changed** and open the pull request. 在 GitHub 将自己 Fork 的分支与上游 `linw-dev/OneclickAI` 的 `main` 分支比较，核对文件变更后创建拉取请求。

[Open an issue · 提交反馈](https://github.com/linw-dev/OneclickAI/issues/new/choose) · [Release checklist · 发布检查](docs/RELEASE_CHECKLIST.md)
