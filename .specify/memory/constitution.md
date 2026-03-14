# Whispr Constitution

## Core Principles

### I. 离线优先 (Offline-First)

所有语音识别处理 MUST 在本地完成，不得将音频数据发送到任何远程服务器。网络仅用于首次模型下载。

### II. 隐私保护 (Privacy by Design)

音频数据 MUST 在每次语音会话结束后立即从内存中丢弃，不得写入磁盘。应用不得收集、存储或传输任何用户语音数据。剪贴板写入 MUST 使用 TransientType 标记并在注入后恢复原始内容。

### III. 极简设计 (Minimalism)

应用 MUST 保持极简——菜单栏常驻、不占 Dock、设置项不超过必要范围（当前：快捷键 + 开机自启）。新功能需证明其必要性，避免功能膨胀。

### IV. 非侵入性 (Non-Intrusive)

应用 MUST 不干扰用户当前工作流——浮动窗口不得抢夺焦点，快捷键不得与系统/常用应用冲突，后台资源占用 MUST 保持最低（空闲 CPU < 1%）。

### V. 单一职责 (Single Responsibility)

应用只做一件事：将语音转为文字并注入光标位置。不做翻译、摘要、AI 对话等衍生功能。

## Quality Gates

- 所有 Services 层代码 MUST 有对应单元测试
- 状态机转换 MUST 覆盖所有路径（含 failed 路径）
- 每个用户故事完成后 MUST 通过对应检查点验证
- 发布前 MUST 通过 SC-001 至 SC-007 全部成功标准验证

## Governance

Constitution 优先级高于所有其他实践文档。修改 constitution 需在独立的更新流程中进行，不得在功能实现过程中隐式变更。

**Version**: 1.0.0 | **Ratified**: 2026-03-07 | **Last Amended**: 2026-03-07
