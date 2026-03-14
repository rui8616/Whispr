import Foundation
import Observation

// MARK: - Enumerations

enum SessionState: Equatable {
    case idle
    case recording
    case transcribing
    case injecting
    case cancelled
    case failed
}

enum DownloadState: Equatable {
    case notDownloaded
    case downloading
    case ready
    case failed
}

// MARK: - VoiceSession

@Observable
final class VoiceSession {
    var id = UUID()
    var state: SessionState = .idle
    var partialText: String = ""
    var finalText: String = ""
    var startTime: Date?
    var audioLevel: Float = 0
    var errorMessage: String?

    static let maxDuration: TimeInterval = 300 // 5 minutes

    var isActive: Bool { state != .idle }
    var isRecording: Bool { state == .recording }

    func canTransition(to newState: SessionState) -> Bool {
        switch (state, newState) {
        case (.idle, .recording): return true
        case (.recording, .transcribing): return true
        case (.recording, .cancelled): return true
        case (.transcribing, .injecting): return true
        case (.transcribing, .failed): return true
        case (.injecting, .idle): return true
        case (.injecting, .failed): return true
        case (.failed, .idle): return true
        case (.cancelled, .idle): return true
        default: return false
        }
    }

    @discardableResult
    func transition(to newState: SessionState) -> Bool {
        guard canTransition(to: newState) else { return false }
        state = newState
        if newState == .recording {
            id = UUID()
            startTime = Date()
            partialText = ""
            finalText = ""
            errorMessage = nil
        }
        if newState == .idle || newState == .cancelled {
            startTime = nil
            audioLevel = 0
        }
        return true
    }

    var hasExceededMaxDuration: Bool {
        guard let start = startTime else { return false }
        return Date().timeIntervalSince(start) >= Self.maxDuration
    }

    func reset() {
        state = .idle
        id = UUID()
        partialText = ""
        finalText = ""
        startTime = nil
        audioLevel = 0
        errorMessage = nil
    }
}
