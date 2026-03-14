import XCTest
@testable import Whispr

final class VoiceSessionTests: XCTestCase {

    // MARK: - State Transition: Happy Path

    func testIdleToRecording() {
        let session = VoiceSession()
        XCTAssertTrue(session.canTransition(to: .recording))
        XCTAssertTrue(session.transition(to: .recording))
        XCTAssertEqual(session.state, .recording)
        XCTAssertNotNil(session.startTime)
    }

    func testRecordingToTranscribing() {
        let session = VoiceSession()
        session.transition(to: .recording)
        XCTAssertTrue(session.transition(to: .transcribing))
        XCTAssertEqual(session.state, .transcribing)
    }

    func testTranscribingToInjecting() {
        let session = VoiceSession()
        session.transition(to: .recording)
        session.transition(to: .transcribing)
        XCTAssertTrue(session.transition(to: .injecting))
        XCTAssertEqual(session.state, .injecting)
    }

    func testInjectingToIdle() {
        let session = VoiceSession()
        session.transition(to: .recording)
        session.transition(to: .transcribing)
        session.transition(to: .injecting)
        XCTAssertTrue(session.transition(to: .idle))
        XCTAssertEqual(session.state, .idle)
        XCTAssertNil(session.startTime)
    }

    func testFullHappyPath() {
        let session = VoiceSession()
        XCTAssertTrue(session.transition(to: .recording))
        XCTAssertTrue(session.transition(to: .transcribing))
        XCTAssertTrue(session.transition(to: .injecting))
        XCTAssertTrue(session.transition(to: .idle))
        XCTAssertEqual(session.state, .idle)
    }

    // MARK: - State Transition: Error Paths

    func testTranscribingToFailed() {
        let session = VoiceSession()
        session.transition(to: .recording)
        session.transition(to: .transcribing)
        XCTAssertTrue(session.transition(to: .failed))
        XCTAssertEqual(session.state, .failed)
    }

    func testInjectingToFailed() {
        let session = VoiceSession()
        session.transition(to: .recording)
        session.transition(to: .transcribing)
        session.transition(to: .injecting)
        XCTAssertTrue(session.transition(to: .failed))
        XCTAssertEqual(session.state, .failed)
    }

    func testFailedToIdle() {
        let session = VoiceSession()
        session.transition(to: .recording)
        session.transition(to: .transcribing)
        session.transition(to: .failed)
        XCTAssertTrue(session.transition(to: .idle))
        XCTAssertEqual(session.state, .idle)
    }

    func testRecordingToCancelled() {
        let session = VoiceSession()
        session.transition(to: .recording)
        XCTAssertTrue(session.transition(to: .cancelled))
        XCTAssertEqual(session.state, .cancelled)
    }

    func testCancelledToIdle() {
        let session = VoiceSession()
        session.transition(to: .recording)
        session.transition(to: .cancelled)
        XCTAssertTrue(session.transition(to: .idle))
        XCTAssertEqual(session.state, .idle)
    }

    // MARK: - Invalid Transitions

    func testIdleToTranscribingInvalid() {
        let session = VoiceSession()
        XCTAssertFalse(session.canTransition(to: .transcribing))
        XCTAssertFalse(session.transition(to: .transcribing))
        XCTAssertEqual(session.state, .idle)
    }

    func testIdleToInjectingInvalid() {
        let session = VoiceSession()
        XCTAssertFalse(session.transition(to: .injecting))
    }

    func testRecordingToIdleInvalid() {
        let session = VoiceSession()
        session.transition(to: .recording)
        XCTAssertFalse(session.transition(to: .idle))
        XCTAssertEqual(session.state, .recording)
    }

    func testTranscribingToRecordingInvalid() {
        let session = VoiceSession()
        session.transition(to: .recording)
        session.transition(to: .transcribing)
        XCTAssertFalse(session.transition(to: .recording))
    }

    // MARK: - Properties

    func testRecordingResetsFields() {
        let session = VoiceSession()
        session.partialText = "old"
        session.finalText = "old"
        session.errorMessage = "old error"
        let oldId = session.id

        session.transition(to: .recording)

        XCTAssertEqual(session.partialText, "")
        XCTAssertEqual(session.finalText, "")
        XCTAssertNil(session.errorMessage)
        XCTAssertNotEqual(session.id, oldId)
    }

    func testIsActiveProperty() {
        let session = VoiceSession()
        XCTAssertFalse(session.isActive)

        session.transition(to: .recording)
        XCTAssertTrue(session.isActive)

        session.transition(to: .transcribing)
        XCTAssertTrue(session.isActive)
    }

    func testMaxDuration() {
        let session = VoiceSession()
        XCTAssertEqual(VoiceSession.maxDuration, 300)
    }

    func testHasExceededMaxDuration() {
        let session = VoiceSession()
        session.transition(to: .recording)
        // Just started — should not have exceeded
        XCTAssertFalse(session.hasExceededMaxDuration)

        // Manually set start time to 6 minutes ago
        session.startTime = Date().addingTimeInterval(-360)
        XCTAssertTrue(session.hasExceededMaxDuration)
    }

    func testReset() {
        let session = VoiceSession()
        session.transition(to: .recording)
        session.partialText = "hello"
        session.finalText = "world"

        session.reset()

        XCTAssertEqual(session.state, .idle)
        XCTAssertEqual(session.partialText, "")
        XCTAssertEqual(session.finalText, "")
        XCTAssertNil(session.startTime)
        XCTAssertEqual(session.audioLevel, 0)
    }
}
