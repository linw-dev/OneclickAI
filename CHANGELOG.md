# Changelog

## [1.1.0](https://github.com/linw-dev/OneclickAI/releases/tag/v1.1.0) · Source preview · 源码预览版 · 2026-12-23

This release adds an offline workbench, Keychain storage for credentials, and a reproducible source archive. On new installations, history, automatic write-back and all providers start disabled. [Build from source](README.md#start-here) or [read the upgrade notes](PRIVACY.md).

### Added

- 离线工作台支持修复断行、逐行去重、整理空格、格式化 JSON 和单供应商 Agent 试用。
- 供应商连接测试、工作流全文提示、钥匙串凭据存储和旧版迁移。
- 离线网络模拟、快捷键与选区安全测试、历史统计基准、文档视图渲染和可复现的源码归档。
- 可选的 `make universal` 构建，分别校验 Apple Silicon 和 Intel 两个架构。

### Changed

- 新安装时供应商、历史记录和自动写回默认关闭。旧用户保留已有偏好。
- 菜单栏可直接运行 Agent 与工作流，按日统计和排行共用缓存。流式界面更新按 33 毫秒合并。
- 工作台长结果按需排版，超长 Agent 输入会在发送前提示。仅在记录历史或工作流需要时识别语言，采样前 768 个字符。
- 请求复用短期网络会话，禁用自动重定向和共享 Cookie。并发比较保留每个供应商的结果。
- 首次请求与追问共享供应商调度逻辑，追问会重新读取 Agent 和供应商选择。
- 随仓库提供已锁定版本的 KeyboardShortcuts 源码和许可证，命令行可离线构建。

### Fixed

- 修复手动增添动作可能替换选区、显示字段覆盖写回字段、未完成响应写回和失效选区写回问题。
- 保留代码缩进与段落。修复流式文本中的 data: 字样丢失和跨片段转义显示异常。
- 修复重排后的配置编辑、未匹配时吞掉 Fn、第二次启动时默认行为变化及应用包资源定位问题。
- 浮窗可切换未绑定快捷键的 Agent。工作流切换到纯文本全文模式后，旧的错误字段不再影响结果。

## 1.0.0 · 2026-04-13

### Added

- 初始版本。
- 纯菜单栏 macOS 应用架构。
- Agent、供应商、应用级规则、历史记录、结果浮窗与菜单栏面板。
- 全局快捷键与 `Fn` 单键触发支持。
- AI 结果回填替换、增添到原文后、仅浮窗显示三种完成动作。
- 权限引导、结果窗口、并发查询、多服务分组展示等核心能力。
