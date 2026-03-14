import Foundation
import Qwen3ASR

/// Wraps qwen3-asr-swift StreamingASR for speech-to-text transcription.
/// All access serialized via actor to ensure MLX thread safety.
actor ASREngine {
    private var streaming: StreamingASR?
    private(set) var isModelLoaded = false

    /// Load ASR + VAD models. Downloads on first run (~400MB).
    /// The progressHandler receives (progress: 0.0-1.0, statusMessage: String).
    func loadModel(progressHandler: ((Double, String) -> Void)? = nil) async throws {
        streaming = try await StreamingASR.fromPretrained(
            progressHandler: progressHandler
        )
        isModelLoaded = true
    }

    /// Transcribe audio samples to text.
    /// Uses VAD-guided segmentation internally — returns concatenated final segments.
    func transcribe(_ audio: [Float], sampleRate: Int = 16000) async throws -> String {
        guard let streaming else {
            throw ASRError.modelNotLoaded
        }
        guard !audio.isEmpty else { return "" }

        let config = StreamingASRConfig(emitPartialResults: false)
        var segments: [String] = []

        let stream = streaming.transcribeStream(
            audio: audio,
            sampleRate: sampleRate,
            config: config
        )

        for try await segment in stream {
            if segment.isFinal {
                let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    segments.append(text)
                }
            }
        }

        return segments.joined()
    }
}

// MARK: - Errors

enum ASRError: Error, LocalizedError {
    case modelNotLoaded
    case transcriptionFailed(String)

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded: return "语音识别模型未加载"
        case .transcriptionFailed(let msg): return "转录失败: \(msg)"
        }
    }
}
