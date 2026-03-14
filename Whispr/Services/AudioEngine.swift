import AVFoundation
import Foundation

final class AudioEngine {
    private let engine = AVAudioEngine()
    private var audioBuffer: [Float] = []
    private let bufferLock = NSLock()
    private(set) var isRunning = false

    func start(levelCallback: @escaping (Float) -> Void) throws {
        let inputNode = engine.inputNode
        let nativeFormat = inputNode.inputFormat(forBus: 0)

        // Target: 16kHz mono PCM
        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16000,
            channels: 1,
            interleaved: false
        ) else {
            throw AudioEngineError.formatError
        }

        // Install converter if needed
        let converter = AVAudioConverter(from: nativeFormat, to: targetFormat)

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: nativeFormat) {
            [weak self] buffer, _ in
            guard let self else { return }

            var samples: [Float]

            if let converter, nativeFormat != targetFormat {
                // Convert to 16kHz mono
                let frameCapacity = AVAudioFrameCount(
                    Double(buffer.frameLength) * 16000.0 / nativeFormat.sampleRate
                )
                guard let convertedBuffer = AVAudioPCMBuffer(
                    pcmFormat: targetFormat, frameCapacity: frameCapacity
                ) else { return }

                var error: NSError?
                let status = converter.convert(to: convertedBuffer, error: &error) { _, outStatus in
                    outStatus.pointee = .haveData
                    return buffer
                }
                guard status != .error, let channelData = convertedBuffer.floatChannelData else {
                    return
                }
                samples = Array(UnsafeBufferPointer(
                    start: channelData[0],
                    count: Int(convertedBuffer.frameLength)
                ))
            } else {
                guard let channelData = buffer.floatChannelData else { return }
                samples = Array(UnsafeBufferPointer(
                    start: channelData[0],
                    count: Int(buffer.frameLength)
                ))
            }

            // Calculate RMS audio level
            let rms = Self.calculateRMS(samples)
            DispatchQueue.main.async { levelCallback(rms) }

            // Accumulate samples
            self.bufferLock.lock()
            self.audioBuffer.append(contentsOf: samples)
            self.bufferLock.unlock()
        }

        engine.prepare()
        try engine.start()
        isRunning = true
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
    }

    func getBufferSnapshot() -> [Float] {
        bufferLock.lock()
        let snapshot = audioBuffer
        bufferLock.unlock()
        return snapshot
    }

    /// FR-017: Clear audio buffer immediately after session ends
    func clearBuffer() {
        bufferLock.lock()
        audioBuffer.removeAll()
        bufferLock.unlock()
    }

    private static func calculateRMS(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        let sumOfSquares = samples.reduce(Float(0)) { $0 + $1 * $1 }
        let rms = sqrt(sumOfSquares / Float(samples.count))
        // Normalize to 0.0-1.0 range (clamp)
        return min(max(rms * 5.0, 0.0), 1.0)
    }
}

enum AudioEngineError: Error, LocalizedError {
    case formatError

    var errorDescription: String? {
        switch self {
        case .formatError: return "无法创建音频格式"
        }
    }
}
