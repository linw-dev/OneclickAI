# Security · 安全说明

## Report privately

Use the repository's **Security → Report a vulnerability** option when private reporting is enabled. If it is unavailable, ask a maintainer for a private channel without posting the technical details. Include the affected version, macOS version, expected behavior and a minimal reproduction using synthetic data. Never include a working key, private document, raw preference file, private URL, clipboard dump or unredacted log in a public issue.

如仓库已启用私密漏洞报告，请从 **Security → Report a vulnerability** 提交。若入口不可用，请先联系维护者确认私密渠道。公开 Issue 中请勿附上复现细节、有效密钥、个人文档、偏好配置、私有地址、剪贴板内容或未脱敏日志。建议使用虚构数据说明受影响版本、系统版本、预期行为与最小复现步骤。

## Safe operation

- Start with the offline workbench. Grant Accessibility only for cross-app features and Input Monitoring only when needed for single-Fn handling.
- Review every enabled provider and workflow endpoint. Sequential fallback and parallel comparison can contact more than one service. Test requests may have cost or side effects.
- Prefer HTTPS and keep certificate verification enabled. Store credentials with the dedicated Keychain buttons. Avoid putting tokens in URLs, model parameters or templates.
- Use a narrowly scoped provider credential. If a value was exposed, revoke or rotate it at the issuer. Removing it from the app does not invalidate it remotely.
- Review output before applying it. Clipboard managers and endpoint logs may retain text. History is optional and stored in preferences.
- Local builds are ad-hoc signed. Build from a reviewed checkout. Do not turn off Gatekeeper or bypass system security controls.

优先从本地工作台开始。跨应用使用时再授予辅助功能权限，单键 Fn 按需授权。核对实际接收内容的各服务并启用 HTTPS 验证。密钥请用专用控件保存到钥匙串，发生泄露时到服务端吊销或轮换。写回前检查结果，留意剪贴板工具及服务器日志。请从可信源码构建，保留系统安全保护。

[Privacy and migration](PRIVACY.md) · [Release checklist](docs/RELEASE_CHECKLIST.md)
