# Data Model: macOS 极简语音输入 App

**Date**: 2026-03-06
**Branch**: `001-macos-voice-input`

## Entities

### VoiceSession

一次从按下快捷键到停止录音的完整语音输入过程。

| Field | Type | Description |
|-------|------|-------------|
| id | UUID | 会话唯一标识 |
| state | SessionState | 当前状态 |
| audioBuffer | [Float] | 累积的 PCM 音频采样（内存中，不持久化） |
| partialText | String | 当前部分识别结果（显示在浮动窗口中） |
| finalText | String | 最终确认文本（注入到目标应用） |
| startTime | Date | 会话开始时间 |
| audioLevel | Float | 当前音频电平 RMS 值 (0.0-1.0) |

**State Transitions**:

```
idle → recording → transcribing → injecting → idle
                 ↘ cancelled → idle
                    transcribing → failed → idle
                                   injecting → failed → idle
```

| From | To | Trigger |
|------|----|---------|
| idle | recording | 用户按下快捷键 |
| recording | transcribing | 用户再次按下快捷键 / 超时(5min) / VAD 检测到长静音 |
| recording | cancelled | 录音错误（麦克风不可用等） |
| transcribing | injecting | 最终转录完成 |
| transcribing | failed | ASR 转录失败（模型错误等） |
| injecting | idle | 文字注入完成 |
| injecting | failed | 文字注入失败（目标应用不支持等） |
| failed | idle | 显示错误提示后自动恢复 |
| cancelled | idle | 即时 |

**注意**: `recording` 期间 `partialText` 会被 StreamingASR 的 `emitPartialResults` 持续更新——即实时转录在 `recording` 阶段已经发生。`transcribing` 状态仅表示"用户已停止录音，等待最终转录结果确认"，而非转录的唯一阶段。

### ASRModelInfo

语音识别模型的本地状态。持久化到 UserDefaults。

| Field | Type | Description |
|-------|------|-------------|
| modelId | String | HuggingFace 模型 ID (e.g. "aufklarer/Qwen3-ASR-0.6B-MLX-4bit") |
| downloadState | DownloadState | 下载状态 |
| downloadProgress | Double | 下载进度 (0.0-1.0) |
| localPath | String? | 本地缓存路径 |
| lastUsed | Date? | 最后一次使用时间 |

**State Transitions**:

```
notDownloaded → downloading → ready
                            ↘ failed → notDownloaded
```

### HotkeyConfig (框架隐式管理)

快捷键配置。由 KeyboardShortcuts 库自动持久化到 UserDefaults，**无需显式实现模型文件**。

| Field | Type | Description |
|-------|------|-------------|
| name | KeyboardShortcuts.Name | 快捷键标识 (e.g. ".toggleRecording") |
| shortcut | KeyboardShortcuts.Shortcut? | 用户设置的快捷键组合 |

> 实现说明：通过 `KeyboardShortcuts.Name` 扩展定义快捷键名称，库自动处理持久化和冲突检测。

### AppSettings (框架隐式管理)

应用设置。**无需显式实现模型文件**——`launchAtLogin` 通过 `SMAppService.mainApp.register()`/`.unregister()` 直接管理。

| Field | Type | Description |
|-------|------|-------------|
| launchAtLogin | Bool | 是否开机自启，默认 false（通过 SMAppService 管理） |

## Relationships

```
AppSettings 1──1 HotkeyConfig    (应用包含一个快捷键配置)
AppSettings 1──1 ASRModelInfo    (应用管理一个 ASR 模型)
App         1──* VoiceSession    (运行期间可有多次语音会话，但同时只有一个活跃会话)
```

## Validation Rules

- VoiceSession: 同一时间只能有一个活跃会话（state != idle）
- VoiceSession: 录音时长不超过 5 分钟，超时自动停止
- HotkeyConfig: 快捷键不能与已知系统快捷键冲突（KeyboardShortcuts 库内置检测）
- ASRModelInfo: 模型必须处于 `ready` 状态才能开始语音会话
- audioBuffer: 仅存在于内存中，会话结束后立即清空（隐私要求 FR-017）

## Enumerations

### SessionState
```
idle          - 空闲，等待用户触发
recording     - 录音中，麦克风采集音频
transcribing  - 录音结束，等待最终转录完成
injecting     - 正在将文字注入目标应用
cancelled     - 会话被取消（用户中断）
failed        - 转录或注入失败（ASR 错误、目标应用不支持等），显示错误提示后恢复 idle
```

### DownloadState
```
notDownloaded - 模型未下载
downloading   - 正在下载
ready         - 模型可用
failed        - 下载失败
```
