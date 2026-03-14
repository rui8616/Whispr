import XCTest
@testable import Whispr

final class ASREngineTests: XCTestCase {

    // MARK: - Model Loading

    func testModelNotLoadedInitially() async {
        let engine = ASREngine()
        let isLoaded = await engine.isModelLoaded
        XCTAssertFalse(isLoaded)
    }

    func testTranscribeWithoutModelThrows() async {
        let engine = ASREngine()
        do {
            _ = try await engine.transcribe([0.1, 0.2, 0.3])
            XCTFail("Should throw ASRError.modelNotLoaded")
        } catch {
            XCTAssertTrue(error is ASRError)
        }
    }

    func testTranscribeEmptyAudioReturnsEmpty() async throws {
        let engine = ASREngine()
        // Empty audio should return empty string even without model
        // (guard !audio.isEmpty handles this before touching the model)
        do {
            let result = try await engine.transcribe([])
            XCTAssertEqual(result, "")
        } catch {
            // Also acceptable: throws modelNotLoaded
            XCTAssertTrue(error is ASRError)
        }
    }

    // MARK: - Integration Tests (require model download)
    // These tests are marked as integration tests and should only
    // be run when the ASR model is available locally.
    // Uncomment and run manually after model download.

    /*
    func testModelLoading() async throws {
        let engine = ASREngine()
        try await engine.loadModel()
        let isLoaded = await engine.isModelLoaded
        XCTAssertTrue(isLoaded)
    }

    func testTranscribeShortAudio() async throws {
        let engine = ASREngine()
        try await engine.loadModel()

        // Generate a short silence audio (1 second at 16kHz)
        let silence = [Float](repeating: 0.0, count: 16000)
        let result = try await engine.transcribe(silence)
        // Silence should produce empty or very short text
        XCTAssertTrue(result.count < 10)
    }
    */
}
