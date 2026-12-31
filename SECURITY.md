# Security · 安全说明

[**Report a vulnerability privately · 私密报告漏洞**](https://github.com/linw-dev/OneclickAI/security/advisories/new)

Include the affected version or commit, OS, how you triggered the issue and a minimal example using invented text. If the link is unavailable, ask for a private contact channel without describing the issue publicly. Do not attach keys, authorization headers, private URLs, raw preference files, real documents, clipboard data or unredacted logs.

请提供版本或提交号、系统、触发方式和使用虚构文本的最小示例。若私密入口不可用，请先询问安全的联系方式。不要在公开 Issue 或 PR 中披露漏洞细节、真实密钥、授权头、私有地址、偏好文件、剪贴板内容、文档或未脱敏日志。

## Safe operation · 使用建议

- **Release files.** Use a trusted tag and verify each download. A matching checksum detects corruption. Establish the source of the checksum separately. The [v1.9.2 Mac preview](README.md#mac-app) is ad hoc signed, without Developer ID or Apple notarization. Keep Gatekeeper enabled. Stop if macOS reports damage or malware, or if your device policy blocks installation.
- **In-app updates.** The Mac DMG includes Sparkle 2.11.2. Sparkle uses the app’s public key to verify the publisher’s EdDSA (Ed25519) signatures on the [update feed](https://linw-dev.github.io/OneclickAI/appcast.xml) and on the DMG before extraction. Apple notarization is separate. If verification fails, stop and report the version and error privately. Keep the current copy installed.
- **Offline reviewer.** The [release HTML](Portable/README.md) includes executable JavaScript and WebAssembly. Open a verified copy directly from disk in a current desktop browser. Keep your browser protections enabled. You can check the interface and embedded engine from a trusted checkout with [`make verify-portable`](Portable/README.md#verify-from-source--从源码验证) before opening the file.
- **Private input.** Start with the offline reviewer or CLI. The reviewer reads copies of the files you open. Your file provider can download a cloud file. The CLI reads UTF-8 from stdin by default. Explicit `review --files` paths may appear in shell history and process listings. Use trusted paths, keep private text out of commands and save to a private, unsynced folder. For the CLI, `--keep-flagged --output NEW.txt` creates a new file. Check the exit status and the result before using it.
- **Private HTML.** `review --html` includes both full drafts, even text you reject later. Keep the file out of shared or synced folders. Open only pages you created with a trusted build. Never attach a real review or downloaded draft to a report.
- **Permissions.** Try the result panel sample without granting access. Grant Accessibility to run Agents and workflows on text in other apps. Only a shortcut using Fn alone may need Input Monitoring. Standard key combinations work without it.
- **Routing.** Review each included provider and workflow destination. Fallback, comparison, retries and follow-ups can send input more than once. Prefer HTTPS and keep certificate verification enabled. Workflow live tests can have real side effects.
- **Credentials.** Use narrowly scoped keys in the dedicated Keychain controls. Keep secrets out of URLs, templates, Agent instructions and field names. If exposed, rotate the key at its issuer. Local removal alone leaves the remote credential valid.
- **Review before applying.** Check amounts, dates and destinations yourself. Flags highlight some changes and can miss others. A workflow can display a summary and write a different field. Inspect **Write-back** before applying. Clipboard tools, endpoint logs and optional local history can retain text.

[Mac 预览版](README_ZH.md#mac-应用)使用临时签名，没有 Developer ID 签名或 Apple 公证。请核对发布来源和文件摘要，保留 Gatekeeper。若系统报告损坏、恶意软件或设备策略不允许安装，请停止操作。

**应用内更新。** Mac 发行版内置 Sparkle 2.11.2，使用应用内的公钥核对[更新源](https://linw-dev.github.io/OneclickAI/appcast.xml)上的 EdDSA（Ed25519）签名，解包前再验证 DMG 签名。签名验证不能代替 Apple 公证。验证失败时，请保留现有应用，停止安装并私下反馈版本和错误信息。

[单文件离线版](Portable/README.md)含可执行的 JavaScript 和 WebAssembly。请确认发布来源可信，核对校验值，再用新版桌面浏览器从本机直接打开。也可在可信的对应版本源码目录运行 [`make verify-portable`](Portable/README.md#verify-from-source--从源码验证)，核对页面和引擎。请保留系统及浏览器的安全保护。

处理隐私内容时优先使用离线工具，避免把正文写进命令历史。`review --files` 的路径可能显示在进程列表和命令历史中，请使用私有、不同步的文件夹。命令行可用 `--keep-flagged --output 新文件.txt`。使用成稿前请检查退出状态和内容。`review --html` 生成的文件含有两份未经加密的完整草稿。请保存在非共享、非同步目录中，只打开自己用可信版本生成的审阅页，切勿将真实文件作为反馈附件。离线审阅页只读文件副本，云盘提供商可能下载所选文件。可以先用结果窗口示例练习，无需授权。跨应用处理选区时需要辅助功能权限。只有单按 Fn 的快捷键才可能需要输入监控，普通组合键无需此权限。核实每个接收方并保留 HTTPS 证书验证。使用范围受限的密钥，泄露后在服务端吊销或轮换。

请手动核对金额、日期与链接，标记可能漏掉改动。实际工作流可能修改远端数据。浮窗展示的摘要和要写回的内容可能不同，请先检查**写回内容**。剪贴板工具、服务器日志和已启用的历史记录都可能保留文本。

[Privacy and migration · 隐私与迁移](PRIVACY.md) · [Release checks · 发布检查](docs/RELEASE_CHECKLIST.md)
