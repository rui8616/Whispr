import SwiftUI

struct MenuBarView: View {
    var appState: AppState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header + Status
            VStack(alignment: .leading, spacing: 4) {
                Text("语音输入")
                    .font(.headline)
                Text("状态: \(appState.statusText)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            // Model download progress (if downloading)
            if appState.modelDownloadState == .downloading {
                ModelDownloadView(
                    progress: appState.modelDownloadProgress
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }

            // Setup hint (if not completed)
            if !appState.hasCompletedSetup || !appState.isPermissionGranted {
                Button {
                    appState.showSetupWindow = true
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "setup")
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(appState.hasCompletedSetup ? "权限缺失，点击修复" : "点击完成初始设置")
                            .font(.subheadline)
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }

            Divider()

            // Settings button
            Button {
                NSApp.setActivationPolicy(.regular)
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            } label: {
                HStack {
                    Text("设置...")
                    Spacer()
                    Text("⌘,")
                        .foregroundStyle(.secondary)
                }
            }
            .keyboardShortcut(",", modifiers: .command)
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)

            Divider()

            // Quit button
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                HStack {
                    Text("退出")
                    Spacer()
                    Text("⌘Q")
                        .foregroundStyle(.secondary)
                }
            }
            .keyboardShortcut("q", modifiers: .command)
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
        .frame(width: 260)
    }

}
