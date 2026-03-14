import Foundation
import Observation
import AppKit
import Carbon

@MainActor
@Observable
final class AppState {
    // MARK: - State

    var currentSession = VoiceSession()
    var modelDownloadState: DownloadState = .notDownloaded
    var modelDownloadProgress: Double = 0
    var isMicrophonePermissionGranted = false
    var isAccessibilityPermissionGranted = false
    var showOnboarding = false
    var showSetupWindow = false
    var audioLevel: Float = 0

    static let hasCompletedSetupKey = "hasCompletedSetup"

    var hasCompletedSetup: Bool {
        get { UserDefaults.standard.bool(forKey: Self.hasCompletedSetupKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.hasCompletedSetupKey) }
    }

    // MARK: - Computed

    var isPermissionGranted: Bool {
        isMicrophonePermissionGranted && isAccessibilityPermissionGranted
    }

    var isModelReady: Bool {
        modelDownloadState == .ready
    }

    var canRecord: Bool {
        isPermissionGranted && isModelReady && !currentSession.isActive
    }

    var statusText: String {
        if !isPermissionGranted { return "需要权限" }
        switch modelDownloadState {
        case .notDownloaded: return "模型未下载"
        case .downloading: return "模型下载中 (\(Int(modelDownloadProgress * 100))%)"
        case .ready: return currentSession.isRecording ? "录音中..." : "就绪"
        case .failed: return "模型下载失败"
        }
    }

    var menuBarIcon: String {
        if !isPermissionGranted { return "mic.slash" }
        switch modelDownloadState {
        case .downloading: return "arrow.down.circle"
        case .failed, .notDownloaded: return "mic.slash"
        case .ready: return "mic.fill"
        }
    }

    var isRecordingActive: Bool {
        currentSession.isRecording
    }

    // MARK: - Services

    let audioEngine = AudioEngine()
    let asrEngine = ASREngine()
    let textInjector = TextInjector()
    let permissionManager = PermissionManager()
    let modelManager = ModelManager()
    let hotkeyManager = HotkeyManager()

    // MARK: - Private

    private var floatingPanel: FloatingPanel?
    private var partialTimer: Timer?
    private var timeoutTimer: Timer?
    private var isLoadingModel = false
    private var isPartialTranscribing = false
    private var lastToggleTime: Date?
    private let debounceInterval: TimeInterval = 0.3

    // MARK: - Setup

    func setup() async {
        checkPermissions()

        hotkeyManager.onToggle = { [weak self] in
            self?.toggleRecording()
        }
        hotkeyManager.register()

        if !hasCompletedSetup {
            showSetupWindow = true
        } else {
            NSApp.setActivationPolicy(.accessory)
            if isPermissionGranted {
                await checkAndDownloadModel()
            }
        }

        // Re-check permissions when app becomes active
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.recheckPermissions()
            }
        }
    }

    func completeSetup() {
        hasCompletedSetup = true
        showSetupWindow = false
        showOnboarding = false
        // Activation policy is handled by the caller after window dismissal
    }

    // MARK: - Permissions (T023)

    func checkPermissions() {
        isMicrophonePermissionGranted = permissionManager.checkMicrophonePermission()
        isAccessibilityPermissionGranted = permissionManager.checkAccessibilityPermission()
        showOnboarding = !isPermissionGranted
    }

    private func recheckPermissions() {
        let wasGranted = isPermissionGranted
        checkPermissions()
        if isPermissionGranted && !wasGranted {
            showOnboarding = false
            if hasCompletedSetup {
                Task { await checkAndDownloadModel() }
            }
        }
    }

    func requestMicrophonePermission() async {
        isMicrophonePermissionGranted = await permissionManager.requestMicrophonePermission()
        checkPermissions()
    }

    func openAccessibilitySettings() {
        permissionManager.openAccessibilitySettings()
    }

    // MARK: - Model Management (T027)

    func checkAndDownloadModel() async {
        guard !isLoadingModel else { return }
        isLoadingModel = true
        defer { isLoadingModel = false }

        // StreamingASR.fromPretrained() handles both download and loading.
        // If model is already cached, download is skipped.
        modelDownloadState = modelManager.isModelReady ? .ready : .downloading
        modelDownloadProgress = modelManager.isModelReady ? 1.0 : 0

        do {
            try await asrEngine.loadModel { [weak self] progress, status in
                Task { @MainActor in
                    self?.modelDownloadProgress = progress
                }
            }
            modelDownloadState = .ready
        } catch {
            modelDownloadState = .failed
            currentSession.errorMessage = "模型加载失败: \(error.localizedDescription)"
        }
    }

    // MARK: - Recording Pipeline (T012, T029)

    func toggleRecording() {
        // Debounce rapid key presses (T029)
        let now = Date()
        if let last = lastToggleTime, now.timeIntervalSince(last) < debounceInterval {
            return
        }
        lastToggleTime = now

        if currentSession.state == .idle {
            startRecording()
        } else if currentSession.isRecording {
            Task { await stopRecording() }
        }
    }

    private func startRecording() {
        guard canRecord else { return }

        // Check for Secure Input mode (password fields) — T029
        if IsSecureEventInputEnabled() {
            showSecureInputWarning()
            return
        }

        currentSession.transition(to: .recording)

        do {
            try audioEngine.start { [weak self] level in
                Task { @MainActor in
                    self?.audioLevel = level
                    self?.currentSession.audioLevel = level
                }
            }
        } catch {
            currentSession.transition(to: .cancelled)
            currentSession.errorMessage = "麦克风不可用: \(error.localizedDescription)"
            recoverFromError()
            return
        }

        // Show floating panel near cursor (T017)
        showPanel()

        // Start partial transcription timer
        startPartialTranscriptionTimer()

        // Start timeout timer — 5 minutes (T028)
        startTimeoutTimer()
    }

    private func stopRecording() async {
        guard currentSession.isRecording else { return }

        partialTimer?.invalidate()
        partialTimer = nil
        timeoutTimer?.invalidate()
        timeoutTimer = nil

        let audioBuffer = audioEngine.getBufferSnapshot()
        audioEngine.stop()

        currentSession.transition(to: .transcribing)

        guard !audioBuffer.isEmpty else {
            currentSession.reset()
            hidePanel()
            return
        }

        do {
            let finalText = try await asrEngine.transcribe(audioBuffer)
            currentSession.finalText = finalText
            currentSession.partialText = finalText

            currentSession.transition(to: .injecting)
            await textInjector.injectText(finalText)

            // Brief display of final text then dismiss
            try? await Task.sleep(for: .milliseconds(500))
            currentSession.transition(to: .idle)
        } catch {
            currentSession.transition(to: .failed)
            currentSession.errorMessage = "转录失败: \(error.localizedDescription)"
            recoverFromError()
        }

        // FR-017: Clear audio buffer immediately
        audioEngine.clearBuffer()
        hidePanel()
    }

    // MARK: - Partial Transcription

    private func startPartialTranscriptionTimer() {
        partialTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                await self.updatePartialResult()
            }
        }
    }

    private func updatePartialResult() async {
        guard currentSession.isRecording, !isPartialTranscribing else { return }

        isPartialTranscribing = true
        defer { isPartialTranscribing = false }

        let buffer = audioEngine.getBufferSnapshot()
        guard !buffer.isEmpty else { return }

        do {
            let partial = try await asrEngine.transcribe(buffer)
            if currentSession.isRecording {
                currentSession.partialText = partial
            }
        } catch {
            // Partial results are best-effort; ignore errors
        }
    }

    // MARK: - Timeout (T028)

    private func startTimeoutTimer() {
        timeoutTimer = Timer.scheduledTimer(
            withTimeInterval: VoiceSession.maxDuration,
            repeats: false
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                if self.currentSession.isRecording {
                    self.currentSession.errorMessage = "录音已超过 5 分钟，自动停止"
                    await self.stopRecording()
                }
            }
        }
    }

    // MARK: - Error Recovery

    private func recoverFromError() {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            if currentSession.state == .failed || currentSession.state == .cancelled {
                currentSession.transition(to: .idle)
            }
            hidePanel()
        }
    }

    // MARK: - Floating Panel (T017)

    private func showPanel() {
        let position = FloatingPanel.getCursorScreenPosition()

        if floatingPanel == nil {
            let view = FloatingPanelView(appState: self)
            floatingPanel = FloatingPanel(contentView: view)
        }

        floatingPanel?.show(near: position)
    }

    private func hidePanel() {
        floatingPanel?.dismiss()
        floatingPanel = nil
    }

    private func showSecureInputWarning() {
        currentSession.errorMessage = "当前输入框不支持语音输入"
        showPanel()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            hidePanel()
            currentSession.errorMessage = nil
        }
    }
}
