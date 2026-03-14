# Quickstart: macOS 极简语音输入 App

**Date**: 2026-03-06
**Branch**: `001-macos-voice-input`

## Prerequisites

- macOS 14+ (Sonoma or later)
- Apple Silicon Mac (M1/M2/M3/M4)
- Xcode 15+ with Metal Toolchain
- ~400MB 磁盘空间（ASR 模型）
- ~1.5GB 可用内存（模型运行时）

## Project Setup

### 1. 创建 Xcode 项目

- Template: macOS App
- Interface: SwiftUI
- Language: Swift
- **取消勾选** App Sandbox（Accessibility API 不兼容沙盒）
- 在 Info.plist 中设置 `LSUIElement = YES`（隐藏 Dock 图标）

### 2. 添加 SPM 依赖

在 Xcode: File > Add Package Dependencies

| Package URL | Version |
|-------------|---------|
| `https://github.com/ivan-digital/qwen3-asr-swift` | branch: `main` |
| `https://github.com/sindresorhus/KeyboardShortcuts` | latest |

### 3. 编译 MLX Metal Shader Library

qwen3-asr-swift 依赖 MLX 的 Metal shader library。首次构建前需要：

```bash
# 安装 Metal Toolchain（如果还没有）
xcodebuild -downloadComponent MetalToolchain

# 在 qwen3-asr-swift 包目录下（SPM checkout）
# 或参考 qwen3-asr-swift README 的构建说明
```

### 4. 配置 Entitlements

```xml
<!-- VoiceInput.entitlements -->
<key>com.apple.security.device.audio-input</key>
<true/>
```

### 5. 配置 Info.plist

```xml
<key>LSUIElement</key>
<true/>
<key>NSMicrophoneUsageDescription</key>
<string>语音输入需要使用麦克风来采集您的语音。</string>
<key>NSAccessibilityUsageDescription</key>
<string>语音输入需要辅助功能权限来将文字输入到其他应用。</string>
```

## Architecture Overview

```
┌─────────────────────────────────────────────────┐
│                   WhisprApp                      │
│  (@main, SwiftUI App lifecycle)                  │
├─────────────────────────────────────────────────┤
│  MenuBarExtra          │  Settings Window        │
│  - 状态显示             │  - 快捷键 Recorder      │
│  - 设置入口             │  - 开机自启开关          │
│  - 退出按钮             │                         │
├─────────────────────────────────────────────────┤
│                FloatingPanel (NSPanel)            │
│  - 麦克风图标 + 音量动画                           │
│  - 部分转录文本实时显示                             │
├─────────────────────────────────────────────────┤
│  AudioEngine       │  ASREngine        │ TextInjector    │
│  AVAudioEngine     │  StreamingASR     │ AXUIElement     │
│  麦克风采集         │  Qwen3ASR + VAD   │ → NSPasteboard  │
│  音量电平计算       │  流式转录          │   fallback      │
├─────────────────────────────────────────────────┤
│  HotkeyManager     │  PermissionManager │ ModelManager    │
│  KeyboardShortcuts │  AXIsProcessTrusted│ HF Download     │
│  Toggle 快捷键     │  麦克风权限检查     │ 模型下载/缓存    │
└─────────────────────────────────────────────────┘
```

## Key Technical Constraints

1. **非沙盒应用** — Accessibility API 要求，不能上架 Mac App Store
2. **单线程 MLX** — 所有 ASR 推理必须在同一线程执行，模型非线程安全
3. **音频格式** — qwen3-asr-swift 接受 `[Float]` PCM 采样 + sampleRate，内部自动重采样到 16kHz
4. **Metal Shader** — 首次运行有 Metal 内核编译预热时间
5. **模型缓存** — 默认 `~/Library/Caches/qwen3-speech/models/`，约 400MB

## Development Workflow

1. 先实现 MenuBarExtra 壳子 + 权限检查
2. 集成 AVAudioEngine 音频采集
3. 集成 qwen3-asr-swift 模型加载和转录
4. 实现 FloatingPanel 浮动窗口
5. 实现 TextInjector 文字注入
6. 集成 KeyboardShortcuts 全局快捷键
7. 实现设置页面
8. 串联完整流程
