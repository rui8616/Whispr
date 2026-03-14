import SwiftUI

struct SetupView: View {
    var appState: AppState
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var step: SetupStep = .welcome

    var body: some View {
        VStack(spacing: 0) {
            // Step indicator
            StepIndicator(current: step)
                .padding(.top, 24)
                .padding(.bottom, 16)

            Divider()

            // Step content
            Group {
                switch step {
                case .welcome:
                    welcomeStep
                case .microphone:
                    microphoneStep
                case .accessibility:
                    accessibilityStep
                case .model:
                    modelStep
                case .hotkey:
                    hotkeyStep
                case .done:
                    doneStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(32)
        }
        .frame(width: 520, height: 420)
    }

    // MARK: - Steps

    private var welcomeStep: some View {
        VStack(spacing: 20) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)

            Text("欢迎使用 Whispr")
                .font(.title.bold())

            Text("Whispr 是一款本地语音输入工具，按下快捷键即可将语音转为文字，输入到任意应用中。")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 380)

            Spacer()

            Button("开始设置") {
                step = .microphone
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private var microphoneStep: some View {
        VStack(spacing: 20) {
            stepIcon("mic.circle.fill", color: appState.isMicrophonePermissionGranted ? .green : .orange)

            Text("麦克风权限")
                .font(.title2.bold())

            Text("Whispr 需要访问麦克风来录制语音。")
                .foregroundStyle(.secondary)

            Spacer()

            if appState.isMicrophonePermissionGranted {
                Label("已授权", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.headline)
            } else {
                Button("授权麦克风") {
                    Task {
                        await appState.requestMicrophonePermission()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            Spacer()

            navigationButtons(
                canGoNext: appState.isMicrophonePermissionGranted,
                back: { step = .welcome },
                next: { step = .accessibility }
            )
        }
    }

    private var accessibilityStep: some View {
        VStack(spacing: 20) {
            stepIcon("hand.raised.circle.fill", color: appState.isAccessibilityPermissionGranted ? .green : .orange)

            Text("辅助功能权限")
                .font(.title2.bold())

            Text("Whispr 需要辅助功能权限，才能将识别的文字输入到其他应用中。")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 380)

            Spacer()

            if appState.isAccessibilityPermissionGranted {
                Label("已授权", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.headline)
            } else {
                VStack(spacing: 10) {
                    Button("打开系统设置") {
                        _ = appState.permissionManager.promptAccessibilityPermission()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Text("在系统设置中启用后，此页面会自动更新")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            navigationButtons(
                canGoNext: appState.isAccessibilityPermissionGranted,
                back: { step = .microphone },
                next: {
                    step = .model
                    Task { await appState.checkAndDownloadModel() }
                }
            )
        }
        // Poll accessibility permission — .task auto-cancels when view disappears
        .task(id: appState.isAccessibilityPermissionGranted) {
            guard !appState.isAccessibilityPermissionGranted else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                appState.checkPermissions()
                if appState.isAccessibilityPermissionGranted { break }
            }
        }
    }

    private var modelStep: some View {
        VStack(spacing: 20) {
            stepIcon(
                modelIcon,
                color: appState.modelDownloadState == .ready ? .green :
                       appState.modelDownloadState == .failed ? .red : .blue
            )

            Text("语音识别模型")
                .font(.title2.bold())

            switch appState.modelDownloadState {
            case .notDownloaded:
                Text("即将下载语音模型到本地，所有语音识别均在设备上完成，不会上传到云端。")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 380)

                Spacer()

                Button("开始下载") {
                    Task { await appState.checkAndDownloadModel() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

            case .downloading:
                Text("正在下载模型，请保持网络连接...")
                    .foregroundStyle(.secondary)

                Spacer()

                VStack(spacing: 8) {
                    ProgressView(value: appState.modelDownloadProgress)
                        .progressViewStyle(.linear)
                        .frame(maxWidth: 320)

                    HStack {
                        Text("\(Int(appState.modelDownloadProgress * 100))%")
                            .font(.subheadline.monospacedDigit())
                        Spacer()
                        Text("约 400MB")
                            .foregroundStyle(.tertiary)
                    }
                    .font(.caption)
                    .frame(maxWidth: 320)
                }

            case .ready:
                Text("模型已就绪，语音识别完全在本地运行。")
                    .foregroundStyle(.secondary)

                Spacer()

                Label("下载完成", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.headline)

            case .failed:
                Text("模型下载失败，请检查网络后重试。")
                    .foregroundStyle(.red)

                Spacer()

                Button("重新下载") {
                    Task { await appState.checkAndDownloadModel() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            Spacer()

            navigationButtons(
                canGoNext: appState.modelDownloadState == .ready,
                back: { step = .accessibility },
                next: { step = .hotkey }
            )
        }
    }

    private var hotkeyStep: some View {
        VStack(spacing: 20) {
            stepIcon("command.circle.fill", color: .purple)

            Text("设置快捷键")
                .font(.title2.bold())

            Text("按下快捷键即可开始/停止语音输入。")
                .foregroundStyle(.secondary)

            Spacer()

            HStack(spacing: 16) {
                Text("语音输入快捷键")
                    .font(.headline)
                ShortcutRecorderView(name: .toggleRecording) { keyCode, modifiers in
                        appState.hotkeyManager.updateShortcut(carbonKeyCode: keyCode, carbonModifiers: modifiers)
                    }
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(.quaternary)
            )

            Text("默认为 Option + 空格，点击上方录制框可自定义")
                .font(.caption)
                .foregroundStyle(.tertiary)

            Spacer()

            navigationButtons(
                canGoNext: true,
                back: { step = .model },
                next: { step = .done }
            )
        }
    }

    private var doneStep: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)

            Text("设置完成")
                .font(.title.bold())

            Text("现在你可以在任意输入框中，按下快捷键开始语音输入了。\nWhispr 在菜单栏中静默运行。")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 380)

            Spacer()

            Button("开始使用") {
                appState.completeSetup()
                dismissWindow(id: "setup")
                // Delay activation policy change to let SwiftUI finish
                // dismissing the window first. Synchronous call here would
                // hide the window before SwiftUI tears down its view
                // hierarchy, causing a crash.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    NSApp.setActivationPolicy(.accessory)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    // MARK: - Helpers

    private var modelIcon: String {
        switch appState.modelDownloadState {
        case .notDownloaded: return "arrow.down.circle.fill"
        case .downloading: return "arrow.down.circle.dotted"
        case .ready: return "cpu.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    private func stepIcon(_ name: String, color: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: 48))
            .foregroundStyle(color)
    }

    private func navigationButtons(canGoNext: Bool, back: @escaping () -> Void, next: @escaping () -> Void) -> some View {
        HStack {
            Button("上一步") { back() }
                .buttonStyle(.bordered)
            Spacer()
            Button("下一步") { next() }
                .buttonStyle(.borderedProminent)
                .disabled(!canGoNext)
        }
    }
}

// MARK: - Setup Steps

enum SetupStep: Int, CaseIterable {
    case welcome = 0
    case microphone = 1
    case accessibility = 2
    case model = 3
    case hotkey = 4
    case done = 5

    var label: String {
        switch self {
        case .welcome: return "欢迎"
        case .microphone: return "麦克风"
        case .accessibility: return "辅助功能"
        case .model: return "模型"
        case .hotkey: return "快捷键"
        case .done: return "完成"
        }
    }
}

// MARK: - Step Indicator

private struct StepIndicator: View {
    let current: SetupStep
    // Only show the 4 substantive steps (skip welcome & done)
    private let steps: [SetupStep] = [.microphone, .accessibility, .model, .hotkey]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(steps, id: \.rawValue) { s in
                HStack(spacing: 4) {
                    Circle()
                        .fill(s.rawValue <= current.rawValue ? Color.accentColor : Color.gray.opacity(0.3))
                        .frame(width: 8, height: 8)

                    Text(s.label)
                        .font(.caption)
                        .foregroundStyle(s.rawValue <= current.rawValue ? .primary : .tertiary)
                }

                if s != steps.last {
                    Rectangle()
                        .fill(s.rawValue < current.rawValue ? Color.accentColor : Color.gray.opacity(0.3))
                        .frame(height: 1)
                        .frame(maxWidth: 32)
                }
            }
        }
        .padding(.horizontal, 40)
    }
}
