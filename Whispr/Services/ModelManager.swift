import Foundation

/// Checks local model cache status.
/// Actual download is handled by StreamingASR.fromPretrained() in ASREngine.
final class ModelManager {
    private let cacheDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/qwen3-speech")

    var isModelReady: Bool {
        guard FileManager.default.fileExists(atPath: cacheDir.path) else { return false }
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: cacheDir.path)) ?? []
        return !contents.isEmpty
    }
}
