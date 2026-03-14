# Research: macOS 极简语音输入 App

**Date**: 2026-03-06
**Branch**: `001-macos-voice-input`

## Decision 1: 语音识别与流式策略

### Decision
使用 qwen3-asr-swift 的 `StreamingASR` 类，启用 `emitPartialResults` 进行 VAD 引导的分段转录。流式部分结果在浮动小窗中实时展示，最终确认文本一次性注入到目标输入框。

### Rationale
- qwen3-asr-swift **不支持真正的 token 级流式识别**。`StreamingASR` 使用 Silero VAD 检测语音段，然后对完整段做转录
- `emitPartialResults: true` 可按 `partialResultInterval`（默认 1s）间隔重新转录当前累积音频，产出中间结果
- 将部分结果显示在悬浮窗中（而非直接注入目标应用），避免了流式文字注入的复杂性（Backspace 同步、闪烁、跨应用兼容性）
- 用户体验：用户看到文字在悬浮窗中实时变化，停止录音后最终文本注入到光标位置，类似 macOS 原生听写行为

### Alternatives Considered
1. **直接逐 chunk 注入目标应用**：需要 Backspace 删除+重新输入来修正部分结果，闪烁严重，CJK Backspace 行为不一致，跨应用兼容性差
2. **InputMethodKit marked text**：理论上最优（利用输入法组合文本机制），但实现复杂度极高，InputMethodKit 文档稀少、年久失修，用户需作为输入法安装
3. **Python 版 mlx-qwen3-asr**：实现了更成熟的 KV-cache 流式（前缀回滚、稳定文本单调性），但需要 Python 桥接，违背纯 Swift 架构

### Key API Details
```
核心类: Qwen3ASRModel, StreamingASR, SileroVADModel
初始化: let model = try await Qwen3ASRModel.fromPretrained()
流式:   let streaming = try await StreamingASR.fromPretrained()
        let stream = streaming.transcribeStream(audio:, sampleRate:, config:)
        for try await segment in stream { ... }
模型ID: aufklarer/Qwen3-ASR-0.6B-MLX-4bit (~400MB)
缓存:   ~/Library/Caches/qwen3-speech/models/
```

**重要约束**：所有 MLX 操作必须在同一线程执行，模型类非线程安全。

---

## Decision 2: 文字注入方案

### Decision
采用分层策略：优先使用 Accessibility API (`kAXSelectedTextAttribute`) 注入文本，失败时回退到剪贴板方案 (`NSPasteboard` + 模拟 `Cmd+V`)。

### Rationale
- Accessibility API 直接操作文本内容，不模拟键盘，天然支持 Unicode/CJK，无 20 字符限制（上限约 2040 字符），对原生 Cocoa 应用兼容性最佳
- Electron 应用默认禁用 Accessibility，Google Docs 自行管理渲染，这些场景 Accessibility API 可能失败
- 剪贴板方案（`Cmd+V`）兼容性最广，几乎在所有应用中有效
- 写入剪贴板时添加 `org.nspasteboard.TransientType` 标记，避免剪贴板管理器记录临时数据
- 注入前保存原始剪贴板内容，注入后恢复

### Alternatives Considered
1. **纯 CGEvent 键盘模拟**：每次最多处理 20 个 Unicode 字符，Secure Input 模式下被屏蔽，macOS Tahoe 可能阻断 CGEvent 键盘合成
2. **纯剪贴板方案**：侵入用户剪贴板，保存/恢复有时序竞争风险
3. **纯 Accessibility API**：Electron 和 web 应用兼容性差

### Permission Requirements
- **Accessibility（辅助功能）**：必须。用于 CGEventPost、AXUIElement 读写文本框、获取光标位置
- **Microphone（麦克风）**：必须。录制语音
- 应用**不能沙盒化**（Accessibility API 不支持沙盒），因此**不能上架 Mac App Store**
- 检查权限：`AXIsProcessTrusted()` / `AXIsProcessTrustedWithOptions`

---

## Decision 3: 全局快捷键方案

### Decision
使用 [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) 库（sindresorhus），基于 Carbon `RegisterEventHotKey`。

### Rationale
- 提供完整的 SwiftUI `Recorder` 组件，用户点击后按下组合键即可录制自定义快捷键
- 自动持久化到 `UserDefaults`
- 内置冲突检测（检查系统快捷键和应用菜单快捷键）
- 支持 `onKeyDown` / `onKeyUp` 回调，适合 Toggle 模式
- 2400+ stars，维护活跃，沙盒兼容
- 不需要 Accessibility 或 Input Monitoring 权限（Carbon API 自带全局热键能力）

### Alternatives Considered
1. **HotKey (soffes)**：API 更简单但没有用户自定义录制 UI，没有冲突检测
2. **CGEventTap**：更强大但需要 Accessibility + Input Monitoring 权限
3. **NSEvent.addGlobalMonitorForEvents**：不能消费事件，前台应用仍会收到按键

---

## Decision 4: 浮动状态指示器

### Decision
使用 `NSPanel` 子类（`.nonactivatingPanel` 样式）+ SwiftUI 内容（通过 `NSHostingView` 桥接）。光标位置通过 Accessibility API 获取，降级到鼠标位置。

### Rationale
- `.nonactivatingPanel` 确保窗口不会从前台应用抢走焦点
- `isFloatingPanel = true` + `.floating` level 使窗口浮在其他窗口之上
- SwiftUI 适合实现音量动画和状态 UI
- 必须在 `NSPanel` 初始化时设置 `.nonactivatingPanel`，初始化后修改不生效

### 光标位置获取
1. `AXUIElementCreateSystemWide()` → `kAXFocusedUIElementAttribute` → 获取焦点元素
2. `kAXSelectedTextRangeAttribute` → 获取光标范围
3. `kAXBoundsForRangeParameterizedAttribute` → 获取屏幕坐标
4. 坐标系转换：Accessibility 原点左上角 → AppKit 原点左下角
5. 降级：部分应用返回错误坐标时，使用 `NSEvent.mouseLocation`

---

## Decision 5: 应用架构

### Decision
SwiftUI App lifecycle + `MenuBarExtra`（macOS 13+）+ `SMAppService` 登录项。最低支持 macOS 14+。

### Rationale
- `MenuBarExtra(.window)` 提供菜单栏图标和弹出窗口，适合设置页面
- `SMAppService.mainApp.register()` / `.unregister()` 管理开机自启
- `LSUIElement = YES` 隐藏 Dock 图标
- macOS 14+ 确保 `SettingsLink()` 正常工作，`MenuBarExtra` 稳定

### Key Components
```
App Entry:      @main struct WhisprApp: App
Menu Bar:       MenuBarExtra("Whispr", systemImage: "mic.fill")
Settings:       Settings { SettingsView() }  // macOS 14+
Floating Panel: FloatingPanel<Content>: NSPanel (custom subclass)
Audio Capture:  AVAudioEngine.inputNode.installTap()
ASR Engine:     Qwen3ASRModel + StreamingASR (single thread)
Text Injection: AXUIElement → NSPasteboard+Cmd+V fallback
Hotkey:         KeyboardShortcuts.onKeyDown(for: .toggleRecording)
Login Item:     SMAppService.mainApp
```

---

## Decision 6: 音频采集

### Decision
使用 `AVAudioEngine` 自行实现麦克风采集。qwen3-asr-swift 不提供音频采集功能。

### Rationale
- `AVAudioEngine.inputNode.installTap(onBus: 0, bufferSize: 1024, format:)` 获取实时 PCM 缓冲区
- 采样率 16kHz 单声道（qwen3-asr-swift 内部会自动重采样，但提供 16kHz 可避免额外开销）
- 从 `AVAudioPCMBuffer` 提取 `[Float]` 数组传入 ASR 模型
- 音频电平可同步计算 RMS 值用于浮动窗口的音量指示

---

## Decision 7: 性能预期

### Benchmarks (from qwen3-asr-swift on M2 Max)
| Metric | Value |
|--------|-------|
| Qwen3-ASR-0.6B RTF (4-bit) | ~0.06 (远快于实时) |
| 10s 音频处理时间 | ~0.6s |
| 模型大小 (4-bit) | ~400MB |
| 运行时内存 | ~1.2GB (fp16 参考), 4-bit 更低 |
| TTFT (论文数据) | ~92ms (服务器端) |
| VAD chunk 延迟 (Silero CoreML) | ~0.27ms/chunk |

### 对 spec SC-001 的影响
"用户感知延迟不超过 1 秒" — VAD 检测语音结束后的转录延迟约 0.3-0.6s（取决于段长度），加上 `emitPartialResults` 中间结果刷新间隔（可配置），总体可以满足 1 秒内首次文字出现的目标。

---

## Decision 8: 依赖清单

| 依赖 | 用途 | 集成方式 |
|------|------|---------|
| qwen3-asr-swift | ASR 模型 + VAD | SPM (branch: "main") |
| KeyboardShortcuts | 全局快捷键 | SPM |
| mlx-swift (间接) | ML 推理 | 通过 qwen3-asr-swift |
| swift-transformers (间接) | HuggingFace 下载 | 通过 qwen3-asr-swift |

系统框架：AVFoundation、ApplicationServices (Accessibility)、AppKit、SwiftUI、ServiceManagement
