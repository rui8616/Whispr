# Implementation Plan: Whispr — macOS 极简语音输入 App

**Branch**: `001-macos-voice-input` | **Date**: 2026-03-06 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `/specs/001-macos-voice-input/spec.md`

## Summary

构建一款 macOS 菜单栏常驻的极简语音输入应用。用户通过全局快捷键触发录音，使用 Qwen3-ASR-0.6B（通过 qwen3-asr-swift + MLX）进行本地离线语音识别，流式部分结果在光标附近的浮动小窗中实时显示，最终文本通过 Accessibility API（回退到剪贴板）注入到当前焦点输入框。

## Technical Context

**Language/Version**: Swift 5.9+
**Primary Dependencies**: qwen3-asr-swift (ASR+VAD), KeyboardShortcuts (全局快捷键), mlx-swift (间接, ML 推理)
**Storage**: UserDefaults (设置), FileSystem (模型缓存 ~/Library/Caches/qwen3-speech/)
**Testing**: XCTest
**Target Platform**: macOS 14+ (Apple Silicon only)
**Project Type**: desktop-app (menu bar app)
**Performance Goals**: TTFT < 1s, RTF ~0.06 (10s 音频 ~0.6s 处理), 模型加载后空闲 CPU ~0%
**Constraints**: 离线推理, ~400MB 模型, ~1.2GB 运行内存, 非沙盒 (不可上 App Store), MLX 单线程约束
**Scale/Scope**: 单用户, 2 项设置, 1 个浮动面板, 1 个菜单栏入口

## Constitution Check

已验证 constitution (v1.0.0) 五项核心原则的对齐情况：
- **离线优先**: ASR 模型本地推理，网络仅用于首次下载 ✅
- **隐私保护**: FR-017 音频数据会话后丢弃，剪贴板 TransientType 标记 ✅
- **极简设计**: 2 项设置、1 个浮动面板、菜单栏入口 ✅
- **非侵入性**: NSPanel nonactivatingPanel、KeyboardShortcuts 冲突检测 ✅
- **单一职责**: 仅语音→文字→注入，无衍生功能 ✅

## Project Structure

### Documentation (this feature)

```text
specs/001-macos-voice-input/
├── plan.md              # This file
├── research.md          # Phase 0 output - 技术调研
├── data-model.md        # Phase 1 output - 数据模型
├── quickstart.md        # Phase 1 output - 开发快速入门
├── contracts/           # Phase 1 output - UI 契约
│   └── ui-contracts.md
└── tasks.md             # Phase 2 output (/speckit.tasks)
```

### Source Code (repository root)

```text
Whispr/
├── Package.swift                # SPM 依赖配置 (qwen3-asr-swift, KeyboardShortcuts)
├── WhisprApp.swift              # @main, MenuBarExtra, App lifecycle
├── Views/
│   ├── MenuBarView.swift        # 菜单栏下拉内容
│   ├── SettingsView.swift       # 设置窗口 (快捷键 Recorder + 开机自启)
│   ├── FloatingPanelView.swift  # 浮动小窗 SwiftUI 内容
│   ├── OnboardingView.swift     # 权限引导 UI
│   └── ModelDownloadView.swift  # 模型下载进度 UI
├── Panel/
│   └── FloatingPanel.swift      # NSPanel 子类 (非激活浮动窗口)
├── Services/
│   ├── AudioEngine.swift        # AVAudioEngine 麦克风采集 + 音量计算
│   ├── ASREngine.swift          # qwen3-asr-swift 封装 (模型加载/流式转录)
│   ├── TextInjector.swift       # AXUIElement + NSPasteboard 文字注入
│   ├── HotkeyManager.swift      # KeyboardShortcuts 封装
│   ├── PermissionManager.swift  # 权限检查与引导
│   └── ModelManager.swift       # 模型下载状态管理
├── Models/
│   ├── VoiceSession.swift       # 语音会话状态机
│   └── AppState.swift           # 全局应用状态 (@Observable)
└── Resources/
    └── Info.plist

Tests/
├── VoiceSessionTests.swift      # 状态机单元测试
├── TextInjectorTests.swift      # 文字注入逻辑测试
└── ASREngineTests.swift         # ASR 引擎集成测试
```

**Structure Decision**: 单项目结构，所有代码在一个 Xcode target 中。Services 层封装各个子系统，Views 层负责 UI，Models 层管理状态。这是 macOS 菜单栏小工具的标准架构。

## Phases & Dependencies

### 阶段概览

| 阶段 | 目标 | 依赖 | 关键产出 |
|------|------|------|---------|
| 1. 项目初始化 | Xcode 项目、SPM 依赖、Info.plist | 无 | 可编译的空壳项目 |
| 2. 基础设施 | 数据模型、权限检查、最小 App 入口 | 阶段 1 | VoiceSession、AppState、PermissionManager |
| 3. US1 (P1) | 快捷键触发 + 流式转录 + 文字注入 | 阶段 2 | **MVP**: 端到端语音输入可用 |
| 4. US2 (P2) | 浮动小窗视觉反馈 | US1 | FloatingPanel + 实时音量/转录显示 |
| 5. US3 (P2) | 菜单栏 + 设置 + 开机自启 | 阶段 2 | 完整菜单栏体验 |
| 6. US4 (P3) | 权限引导 | 阶段 2 | 首次用户权限 onboarding |
| 7. US5 (P3) | 模型自动下载 | 阶段 2 | 模型下载 + 进度 UI |
| 8. 打磨 | 边界情况、隐私、测试、验证 | US1（最低），理想全部 | 生产就绪 |

### 依赖图

```
阶段 1 (初始化) → 阶段 2 (基础设施)
                          ↓
              ┌───────────┼───────────┬──────────┐
              ↓           ↓           ↓          ↓
         US1 (P1)    US3 (P2)    US4 (P3)   US5 (P3)
         [MVP]       [独立]      [独立]      [独立]
              ↓
         US2 (P2)
         [依赖US1]
              ↓
         阶段 8 (打磨)
```

### 实施策略

- **MVP 优先**: 阶段 1→2→3 后暂停验证端到端语音输入
- **增量交付**: 每个 Story 完成后可独立验证
- **推荐单人顺序**: 阶段 1 → 2 → US1 → US2 → US3 → US4 → US5 → 打磨
- US3/US4/US5 与 US1 独立，阶段 2 后可任意顺序
