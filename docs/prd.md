# macOS 极简语音输入 App - 产品需求与技术调研

## 产品概述

一款 macOS 上的极简语音输入应用。当鼠标光标处于任意输入框时，用户通过快捷键开启语音输入，App 将语音内容流式转录为文字并实时输入到光标位置。

## 核心功能

- 全局快捷键触发语音输入
- 实时流式语音转文字
- 文字自动注入到当前光标所在的输入框
- 中文为主要语言，兼顾英文

---

## 技术调研

### 语音转文字方案对比

| 方案 | 中文 | 英文 | 中英混合 | 速度 | 流式 | 集成难度 |
|------|------|------|---------|------|------|---------|
| Apple 原生 (SFSpeechRecognizer) | ★★★ | ★★★★ | ★★ | ★★★★★ | 原生 | 低 |
| whisper.cpp small | ★★★★ | ★★★★★ | ★★★★ | ★★★★ | 伪流式 | 中 |
| Faster-Whisper | ★★★★ | ★★★★★ | ★★★★ | ★★★★ | 伪流式 | 中 |
| Moonshine | ★★ | ★★★★ | ★★ | ★★★★★ | 原生 | 中 |
| Sherpa-ONNX + Paraformer | ★★★★★ | ★★★ | ★★★ | ★★★★ | 原生 | 中 |
| **Qwen3-ASR-0.6B + MLX** | **★★★★★** | **★★★★★** | **★★★★** | **★★★★** | **原生** | **中** |

### 选定方案：Qwen3-ASR-0.6B + MLX

#### 选择理由

1. **中文准确率大幅领先**：WenetSpeech 基准上 WER 5.88，而 Paraformer 为 9.86~14.43，Whisper-large-v3 为 15.30
2. **多语言支持**：30 种语言 + 22 种中文方言，语言识别准确率 97.9%（Whisper-lv3 为 94.1%）
3. **原生流式推理**：动态 flash attention 窗口（1s~8s），支持流式和离线统一推理
4. **Apple Silicon 优化**：MLX 框架专为 Apple Silicon 设计，统一内存架构避免数据拷贝开销，RTF < 1.0（快于实时）
5. **Swift 生态成熟**：已有 [qwen3-asr-swift](https://github.com/ivan-digital/qwen3-asr-swift) 封装，可直接用于 macOS/iOS 开发
6. **TTFT 低延迟**：首个 token 平均延迟低至 92ms

#### Qwen3-ASR-0.6B vs Paraformer 关键对比

| 维度 | Qwen3-ASR-0.6B | Paraformer |
|------|---------------|------------|
| 架构 | LLM-based（Qwen3-0.6B + AuT 编码器） | 非自回归 Transformer |
| 参数量 | 0.6B（编码器 180M + LLM） | ~220M |
| 中文 WER (WenetSpeech) | 5.88 | 9.86~14.43 |
| 流式支持 | 原生（动态 1s-8s 窗口） | 需专门的 streaming 版本 |
| 推理框架 | MLX（Apple 原生） | Sherpa-ONNX / ONNX Runtime |
| 方言支持 | 22 种中文方言 | 有限 |
| 内存占用 | ~400-600MB（量化后） | ~200MB |

#### 关于 Sherpa-ONNX

Sherpa-ONNX 是推理运行时/中间件，负责模型加载、音频预处理、流式解码状态管理和统一接口封装。它本身引入的延迟开销 < 1ms，可忽略不计。但由于 Qwen3-ASR 在准确率上大幅领先，且 MLX 在 Apple Silicon 上有更好的性能优化，最终选择 Qwen3-ASR + MLX 方案。

### 延迟预期

| 环节 | 延迟 |
|------|------|
| 首个 token (TTFT) | ~92ms |
| 流式 chunk 处理 | ~30-80ms per chunk |
| 用户感知总延迟 | ~200-500ms |

---

## 技术架构（初步）

```
用户按下快捷键
    ↓
麦克风采集音频 (AVAudioEngine)
    ↓
Qwen3-ASR-0.6B 流式推理 (MLX / qwen3-asr-swift)
    ↓
文字输出 → 注入光标位置 (CGEvent / Accessibility API)
```

### 关键依赖

- **语音模型**: [Qwen3-ASR-0.6B](https://huggingface.co/Qwen/Qwen3-ASR-0.6B)
- **推理框架**: MLX (Apple)
- **Swift 封装**: [qwen3-asr-swift](https://github.com/ivan-digital/qwen3-asr-swift)
- **MLX Python 封装**: [mlx-qwen3-asr](https://github.com/moona3k/mlx-qwen3-asr)

### 参考资料

- [Qwen3-ASR Technical Report](https://arxiv.org/html/2601.21337v1)
- [Qwen3-ASR GitHub](https://github.com/QwenLM/Qwen3-ASR)
- [qwen3-asr-swift 架构与性能测试](https://blog.ivan.digital/qwen3-asr-swift-on-device-asr-tts-for-apple-silicon-architecture-and-benchmarks-27cbf1e4463f)
