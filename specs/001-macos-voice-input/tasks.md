# 任务清单: Whispr — macOS 极简语音输入 App

**输入**: 设计文档来自 `/specs/001-macos-voice-input/`
**前置文档**: plan.md, spec.md, research.md, data-model.md, contracts/ui-contracts.md, quickstart.md

**测试**: 各 Story 的检查点即为手动验收测试。单元测试（VoiceSessionTests, TextInjectorTests, ASREngineTests）在第八阶段统一编写。

**组织方式**: 按用户故事分组，支持各 Story 独立实现与测试。

## 格式: `[ID] [P?] [Story] 描述`

- **[P]**: 可并行执行（不同文件、无依赖）
- **[Story]**: 所属用户故事 (US1–US5)

## 路径约定

- **源码**: 仓库根目录下 `Whispr/`（macOS app target）
- **测试**: 仓库根目录下 `Tests/`

---

## 第一阶段: 项目初始化

**目标**: 创建 Xcode 项目结构，配置依赖和构建设置

- [x] T001 创建项目目录结构，包含: `Whispr/Views/`, `Whispr/Panel/`, `Whispr/Services/`, `Whispr/Models/`, `Whispr/Resources/`, `Tests/`
- [x] T002 创建 Xcode 项目 (macOS App, SwiftUI, Swift 5.9+, 禁用 App Sandbox)，添加 SPM 依赖: `qwen3-asr-swift` (branch: main), `KeyboardShortcuts` (latest)，配置 Package.swift
- [x] T003 配置 Info.plist (`LSUIElement=YES`, `NSMicrophoneUsageDescription`, `NSAccessibilityUsageDescription`) 和 Entitlements (`com.apple.security.device.audio-input`)，文件位于 Whispr/Resources/Info.plist

---

## 第二阶段: 基础设施（阻塞性前置条件）

**目标**: 核心数据模型、权限检查和最小应用壳，所有用户故事均依赖此阶段

**关键**: 此阶段完成前，任何用户故事均不可开始

- [x] T004 [P] 实现 VoiceSession 模型：包含 SessionState 枚举 (`idle`, `recording`, `transcribing`, `injecting`, `cancelled`, `failed`)、DownloadState 枚举、状态转换逻辑（含 `transcribing→failed`、`injecting→failed` 错误路径）和 5 分钟超时规则，文件 Whispr/Models/VoiceSession.swift
- [x] T005 [P] 实现 AppState (@Observable 类)：发布属性 `currentSession`, `modelInfo`, `isPermissionGranted`, `audioLevel`，文件 Whispr/Models/AppState.swift
- [x] T006 [P] 实现 PermissionManager：`checkMicrophonePermission()`, `requestMicrophonePermission()`, `checkAccessibilityPermission()` (通过 `AXIsProcessTrustedWithOptions`), `openAccessibilitySettings()`，文件 Whispr/Services/PermissionManager.swift
- [x] T007 实现最小化 WhisprApp 入口：`@main`、`MenuBarExtra` 壳 (mic.fill 图标)、`Settings` 场景占位，文件 Whispr/WhisprApp.swift

**检查点**: App 以菜单栏应用启动，图标可见，核心模型和权限检查可用

---

## 第三阶段: 用户故事 1 — 快捷键触发语音输入并实时转录 (优先级: P1) MVP

**目标**: 用户通过全局快捷键在任意输入框触发语音输入，文字通过 ASR 转录后注入光标位置

**独立验证**: 打开任意文本编辑器，按下快捷键说一句中文，验证文字出现在光标位置；再次按下快捷键停止录音

### 用户故事 1 实现

- [x] T008 [P] [US1] 实现 AudioEngine：使用 `AVAudioEngine.inputNode.installTap()` 进行 16kHz 单声道 PCM 采集、RMS 音量计算、`start()`/`stop()` 方法、`[Float]` 缓冲区累积，文件 Whispr/Services/AudioEngine.swift
- [x] T009 [P] [US1] 实现 ASREngine：封装 qwen3-asr-swift，`loadModel()` 通过 `Qwen3ASRModel.fromPretrained()`，`transcribeStream()` 通过 `StreamingASR` 并启用 `emitPartialResults: true`，确保 MLX 单线程约束，暴露 `AsyncStream<TranscriptionSegment>`。**标点符号处理（FR-016）**：首先验证 qwen3-asr-swift 输出是否自带标点；若自带则直接使用；若不自带则在 ASREngine 内部实现 `addPunctuation(_ text: String) -> String` 后处理方法，使用基于规则的中文断句（句末语气词+句号、逗号间隔等）和英文基础标点插入，文件 Whispr/Services/ASREngine.swift
- [x] T010 [P] [US1] 实现 TextInjector：`injectText(_ text: String)` 方法，主路径通过 `AXUIElementCreateSystemWide()` + `kAXSelectedTextAttribute` 在光标位置插入文本，回退路径通过 `NSPasteboard` + 模拟 `Cmd+V`，添加 `org.nspasteboard.TransientType` 标记并保存/恢复原始剪贴板内容，文件 Whispr/Services/TextInjector.swift
- [x] T011 [P] [US1] 实现 HotkeyManager：使用 `KeyboardShortcuts` 库注册 `.toggleRecording` 快捷键名称，默认 `Option+Space`，`onKeyDown` 回调通过 AppState 切换录音状态，文件 Whispr/Services/HotkeyManager.swift
- [x] T012 [US1] 在 AppState 中串联语音输入流水线：`toggleRecording()` 方法协调 AudioEngine 启动 → ASREngine 流式转录 → 部分文本更新 → AudioEngine 停止 → 最终转录 → TextInjector 注入 → 会话清理，文件 Whispr/Models/AppState.swift
- [x] T013 [US1] 将 HotkeyManager 的切换回调连接到 AppState.toggleRecording()，在应用启动时注册快捷键，文件 Whispr/WhisprApp.swift

**检查点**: 用户故事 1 完整可用——按下快捷键、说话、文字出现在光标位置。MVP 完成。

---

## 第四阶段: 用户故事 2 — 语音输入状态的视觉反馈 (优先级: P2)

**目标**: 录音时在光标附近显示浮动小窗，含麦克风图标、音量指示和部分转录文本

**独立验证**: 按下快捷键观察浮动小窗出现，说话时音量指示实时响应，再次按下小窗消失

### 用户故事 2 实现

- [x] T014 [P] [US2] 实现 FloatingPanel (NSPanel 子类)：`.nonactivatingPanel` styleMask、`isFloatingPanel = true`、`.floating` 窗口层级、通过 `NSHostingView` 桥接 SwiftUI 内容、`show(near: CGPoint)` 和 `dismiss()` 方法，文件 Whispr/Panel/FloatingPanel.swift
- [x] T015 [P] [US2] 实现 FloatingPanelView：麦克风图标 (SF Symbol)、绑定 `audioLevel` 的音量条动画、状态文本("录音中")、部分转录文本显示（单行截断），文件 Whispr/Views/FloatingPanelView.swift
- [x] T016 [US2] 实现光标位置检测：`AXUIElementCreateSystemWide()` → `kAXFocusedUIElementAttribute` → `kAXSelectedTextRangeAttribute` → `kAXBoundsForRangeParameterizedAttribute`，坐标系转换（Accessibility 左上角原点 → AppKit 左下角原点），降级使用 `NSEvent.mouseLocation`，文件 Whispr/Panel/FloatingPanel.swift
- [x] T017 [US2] 将 FloatingPanel 集成到 AppState：录音开始时显示面板（使用光标位置）、录音期间更新 audioLevel 和 partialText 绑定、文字注入后短暂淡出消失，文件 Whispr/Models/AppState.swift

**检查点**: 用户故事 2 完成——录音时光标附近显示浮动面板，实时音频反馈

---

## 第五阶段: 用户故事 3 — 应用常驻与快速访问 (优先级: P2)

**目标**: 菜单栏常驻运行，下拉菜单显示状态/设置/退出，支持开机自启

**独立验证**: 启动 App 确认菜单栏图标出现、Dock 无图标，点击菜单栏查看下拉菜单，验证退出功能

### 用户故事 3 实现

- [x] T018 [P] [US3] 实现 MenuBarView：状态行 (就绪/录音中/模型下载中/需要权限)、"设置..." 按钮 (`⌘,` 快捷键)、分隔线、"退出" 按钮 (`⌘Q` 快捷键)，按 ui-contracts.md 规范，文件 Whispr/Views/MenuBarView.swift
- [x] T019 [P] [US3] 实现 SettingsView (约 400x200pt)：包含 `KeyboardShortcuts.Recorder(for: .toggleRecording)` 快捷键录制器和 `Toggle` 开机自启开关（绑定 `SMAppService.mainApp.register()`/`.unregister()`），文件 Whispr/Views/SettingsView.swift
- [x] T020 [US3] 更新 WhisprApp：使用完整 `MenuBarExtra("Whispr", systemImage:)` 配合动态图标状态、`MenuBarView` 内容和 `Settings { SettingsView() }` 场景，文件 Whispr/WhisprApp.swift
- [x] T021 [US3] 实现菜单栏图标动态状态：`mic.fill`（空闲/就绪）、`mic.fill` 红色（录音中）、`arrow.down.circle`（下载中）、`mic.slash`（错误/无权限），基于 AppState 状态，文件 Whispr/WhisprApp.swift

**检查点**: 用户故事 3 完成——完整菜单栏体验，含设置和开机自启功能

---

## 第六阶段: 用户故事 4 — 首次使用的权限引导 (优先级: P3)

**目标**: 首次启动时引导用户授予麦克风和辅助功能权限

**独立验证**: 在全新用户账户下启动 App，验证权限引导流程完整且清晰

### 用户故事 4 实现

- [x] T022 [P] [US4] 实现 OnboardingView：分步权限引导——麦克风权限请求触发、辅助功能权限说明及"打开系统设置"按钮、权限状态指示器（已授权/待授权），文件 Whispr/Views/OnboardingView.swift
- [x] T023 [US4] 在 AppState 中集成权限检查流程：启动时通过 PermissionManager 检查权限，缺失则显示 OnboardingView，应用激活时重新检查，更新 `isPermissionGranted` 状态，文件 Whispr/Models/AppState.swift
- [x] T024 [US4] 将权限状态连接到 MenuBarView：权限缺失时显示"需要权限"状态，未授权时禁用录音功能，文件 Whispr/Views/MenuBarView.swift

**检查点**: 用户故事 4 完成——首次用户通过引导完成权限设置

---

## 第七阶段: 用户故事 5 — 语音模型的自动管理 (优先级: P3)

**目标**: 自动下载 ASR 模型，显示下载进度，下载完成后即可使用

**独立验证**: 删除模型缓存后启动 App，验证自动下载流程和进度显示

### 用户故事 5 实现

- [x] T025 [P] [US5] 实现 ModelManager：检查 `~/Library/Caches/qwen3-speech/models/` 下模型是否存在，通过 qwen3-asr-swift `fromPretrained()` 触发下载，跟踪 `DownloadState` 和 `downloadProgress`，向 AppState 发布状态变更。**处理网络不可用场景：检测下载失败/超时，提示用户需要网络连接来下载模型（EC-03）**，文件 Whispr/Services/ModelManager.swift
- [x] T026 [P] [US5] 实现 ModelDownloadView：进度条、百分比文本、模型大小信息 (~400MB)、"请保持网络连接" 提示，按 ui-contracts.md 规范，文件 Whispr/Views/ModelDownloadView.swift
- [x] T027 [US5] 集成模型下载流程：启动时触发 ModelManager 检查，下载中在 MenuBarExtra 中显示 ModelDownloadView，模型就绪前阻止录音，下载完成后更新 ASREngine 模型引用，文件 Whispr/Models/AppState.swift

**检查点**: 用户故事 5 完成——首次启动时无缝的模型下载体验

---

## 第八阶段: 打磨与跨功能关注点

**目标**: 边界情况处理、隐私保护、全局健壮性提升

- [x] T028 [P] 实现录音超时：5 分钟后自动停止并通知用户，文件 Whispr/Models/VoiceSession.swift
- [x] T029 [P] 处理边界情况：快捷键快速连按防抖、麦克风被其他应用占用检测、无焦点元素时优雅处理、睡眠/唤醒恢复、安全输入框（密码字段）检测——通过 `IsSecureEventInputEnabled()` 检测 Secure Input 状态并在浮动小窗中提示用户，文件 Whispr/Models/AppState.swift
- [x] T030 [P] 实现音频数据隐私清理 (FR-017)：会话结束后立即清空 audioBuffer，确保音频数据不写入磁盘，文件 Whispr/Services/AudioEngine.swift
- [x] T031 按 quickstart.md 执行端到端冒烟测试：验证完整流程——快捷键 → 录音 → 转录 → 文字注入到目标应用
- [x] T032 [P] 编写单元测试：VoiceSessionTests（状态机转换含 failed 路径）、TextInjectorTests（注入逻辑）、ASREngineTests（模型加载与转录集成），文件 Tests/VoiceSessionTests.swift, Tests/TextInjectorTests.swift, Tests/ASREngineTests.swift
- [x] T033 [P] 验证成功标准：SC-001 首字延迟<1s（计时测试）、SC-002 中文准确率≥90%（准备 10 段标准普通话测试音频，计算 CER）、SC-003 英文准确率≥85%（准备 10 段标准英文测试音频，计算 WER）、SC-004 总操作耗时≤说话时长+2s（端到端计时）、SC-005 空闲资源占用（CPU<1%、内存<150MB 未加载模型 / <800MB 加载后，通过 Instruments 采样）、SC-006 首次使用≤3分钟（模拟新用户完成权限授予到首次语音输入的操作流程计时，不含模型下载）、SC-007 连续运行 8h 稳定性（长时间运行冒烟测试），记录结果到测试报告

---

## 依赖关系与执行顺序

### 阶段依赖

- **第一阶段 (初始化)**: 无依赖——立即开始
- **第二阶段 (基础设施)**: 依赖第一阶段——**阻塞**所有用户故事
- **用户故事 (第三至七阶段)**: 均依赖第二阶段完成
  - US1 (P1): 不依赖其他 Story——**作为 MVP 首先实现**
  - US2 (P2): 依赖 US1（需要 AudioEngine 和 ASR 部分结果）
  - US3 (P2): 与 US1/US2 独立（菜单栏/设置是独立 UI）
  - US4 (P3): 独立（权限引导流程自包含）
  - US5 (P3): 独立（模型下载流程自包含）
- **第八阶段 (打磨)**: 至少依赖 US1 完成，理想情况下所有 Story 完成

### 用户故事依赖图

```
第一阶段 (初始化) → 第二阶段 (基础设施)
                          ↓
              ┌───────────┼───────────┬──────────┐
              ↓           ↓           ↓          ↓
         US1 (P1)    US3 (P2)    US4 (P3)   US5 (P3)
         [MVP]       [独立]      [独立]      [独立]
              ↓
         US2 (P2)
         [依赖US1]
              ↓
         第八阶段 (打磨)
```

### 各 Story 内部顺序

- 模型/枚举 先于 服务
- 服务 先于 集成/串联
- 核心实现 先于 UI 连接
- 标记 [P] 的任务可在阶段内并行执行

### 并行机会

- **第二阶段**: T004, T005, T006 可并行（不同文件）
- **US1**: T008, T009, T010, T011 可全部并行（4 个独立 Service）
- **US2**: T014, T015 可并行（NSPanel 与 SwiftUI 内容）
- **US3**: T018, T019 可并行（MenuBarView 与 SettingsView）
- **US5**: T025, T026 可并行（ModelManager 与 ModelDownloadView）
- **打磨**: T028, T029, T030, T032, T033 可全部并行（不同文件/不同关注点）

---

## 并行示例: 用户故事 1

```
# 并行启动 US1 全部 Service (T008–T011):
任务: "实现 AudioEngine，文件 Whispr/Services/AudioEngine.swift"
任务: "实现 ASREngine，文件 Whispr/Services/ASREngine.swift"
任务: "实现 TextInjector，文件 Whispr/Services/TextInjector.swift"
任务: "实现 HotkeyManager，文件 Whispr/Services/HotkeyManager.swift"

# 然后顺序执行:
任务: "在 AppState 中串联流水线" (依赖 T008–T011)
任务: "在 WhisprApp 中连接快捷键到 AppState" (依赖 T012)
```

---

## 实施策略

### MVP 优先（仅用户故事 1）

1. 完成第一阶段: 项目初始化
2. 完成第二阶段: 基础设施（关键——阻塞所有 Story）
3. 完成第三阶段: 用户故事 1（核心语音输入）
4. **暂停并验证**: 端到端测试语音输入
5. 演示: 快捷键 → 说话 → 文字出现在光标位置

### 增量交付

1. 初始化 + 基础设施 → 应用壳运行
2. US1 → 核心语音输入可用 → **MVP!**
3. US2 → 浮动面板与视觉反馈
4. US3 → 完整菜单栏 + 设置体验
5. US4 → 新用户权限引导
6. US5 → 首次启动模型自动下载
7. 打磨 → 边界情况与健壮性

### 推荐执行顺序（单人开发）

```
第一阶段 → 第二阶段 → US1 → US2 → US3 → US4 → US5 → 打磨
```

US3（菜单栏/设置）可在 US2 之前完成——第二阶段完成后两者互相独立。US4 和 US5 可以任意顺序执行。

---

## 备注

- 所有 MLX/ASR 操作必须在同一线程执行（非线程安全）
- 应用为非沙盒化（Accessibility API 要求）——不可上架 Mac App Store
- 模型缓存路径 `~/Library/Caches/qwen3-speech/models/`（约 400MB）
- 目标平台: macOS 14+，仅支持 Apple Silicon
- 每个任务或逻辑分组完成后提交 commit
- 可在任意检查点暂停，独立验证对应 Story
