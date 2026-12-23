# Contributing to OneclickAI

感谢你对 OneclickAI 的关注。

Start with `make verify`. Use synthetic fixtures and the isolated preview app for UI checks. Open a focused PR with reproduction steps and tests. For sensitive reports see [SECURITY.md](SECURITY.md).

## 项目结构

| 路径 | 职责 |
| --- | --- |
| [App](Sources/OneclickAI/App) | 启动、请求调度、取消、结果处理与追问 |
| [Model](Sources/OneclickAI/Model) | 数据模型、预置、历史统计 |
| [Agent](Sources/OneclickAI/Agent) | Agent 配置与迁移 |
| [Service](Sources/OneclickAI/Service) | 网络、凭据、选区、快捷键、工作流和原生窗口 |
| [View](Sources/OneclickAI/View) | 工作台、菜单栏、设置与浮窗 |
| [Tests](Tests/OneclickAITests) | 功能回归、模拟服务、性能基准与示例图 |
| [Vendor](Vendor/KeyboardShortcuts) | 附带的第三方依赖及适配说明 |

## 开发环境

- 应用目标为 macOS 13+，运行测试建议 macOS 14+
- Xcode 16+ 或兼容 Swift 6 工具链
- 已安装 `make`

## 本地开发

先在源码根目录运行 `make verify`。测试使用独立偏好域、内存凭据、命名剪贴板和模拟 HTTP 响应。请勿在自动测试中使用系统通用剪贴板、真实密钥或实际服务。`make benchmark` 和 `make screenshots` 分别运行可选的性能基准和视图渲染测试。

运行 `./script/build_and_run.sh --preview` 可打开独立标识的预览应用。涉及发布的步骤见[检查表](docs/RELEASE_CHECKLIST.md)。

### 构建

```bash
make build
```

### 运行

```bash
make run
```

### 安装到系统应用目录

```bash
make install
```

### 清理

```bash
make clean
```

## 提交前检查

请在提交前尽量完成以下检查：

1. 确认项目可以通过 `make verify` 和 `make source-archive`。
2. 如果改动涉及权限、快捷键、选中文本捕获、结果窗或菜单栏交互，请至少手动回归一次核心流程。
3. 新增文案请尽量保持简体中文一致性。
4. 新增或修改文件请统一保存为 UTF-8。
5. 如引入第三方依赖、资源、字体、图标或媒体，请同步更新 `Sources/OneclickAI/Resources/ThirdPartyNotices.txt`。

## 代码风格

本项目倾向于以下原则：

- KISS：优先简单直接的实现。
- YAGNI：不要为尚未明确需要的能力提前加复杂抽象。
- DRY：避免复制逻辑，尽量抽取可复用的最小单元。
- SOLID：保持单一职责与清晰边界。

实践上建议：

- 优先在现有模块边界内演进，不要轻易引入“大而全”的 manager。
- UI 变更尽量保持和当前设计语言一致。
- 对菜单栏、浮窗、权限和焦点相关逻辑，优先做小步、可验证的修改。
- 对取消、并发、事件监听等流程，优先考虑状态一致性和退出路径。

## Issue 指南

提 Bug 时，建议提供：

- macOS 版本
- 芯片类型
- 使用方式
  - 菜单栏触发
  - 全局快捷键触发
  - `Fn` 单键触发
- 当前应用名称
- 当前 Agent / 供应商配置
- 复现步骤
- 期望结果
- 实际结果
- 截图或录屏

提功能建议时，建议说明：

- 使用场景
- 当前痛点
- 希望的交互方式
- 是否影响现有行为

## Pull Request 指南

请尽量让每个 PR 聚焦单一主题，例如：

- 修复一个具体 Bug
- 优化一个设置页
- 调整一个浮窗交互
- 增加一个供应商能力

建议在 PR 描述中包含：

- 改了什么
- 为什么这样改
- 风险点
- 如何验证
- 截图或录屏

## 大改动建议

如果你准备做以下类型的改动，建议先开 Issue 讨论：

- 新增底层 AI 协议或大量服务适配
- 重构快捷键 / 事件监听主链路
- 重构 Accessibility 捕获与写回逻辑
- 大范围重做结果窗口或 BarMenu 交互
- 新增会影响数据模型兼容性的持久化字段

## License

向本仓库提交代码，即表示你同意你的贡献将在本项目当前许可证下分发。
