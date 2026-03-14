import SwiftUI

struct OnboardingView: View {
    var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Microphone permission
            HStack(spacing: 8) {
                Image(systemName: appState.isMicrophonePermissionGranted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(appState.isMicrophonePermissionGranted ? .green : .secondary)
                VStack(alignment: .leading) {
                    Text("麦克风权限")
                        .font(.subheadline.bold())
                    if !appState.isMicrophonePermissionGranted {
                        Button("授权麦克风") {
                            Task { await appState.requestMicrophonePermission() }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }

            // Accessibility permission
            HStack(spacing: 8) {
                Image(systemName: appState.isAccessibilityPermissionGranted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(appState.isAccessibilityPermissionGranted ? .green : .secondary)
                VStack(alignment: .leading) {
                    Text("辅助功能权限")
                        .font(.subheadline.bold())
                    if !appState.isAccessibilityPermissionGranted {
                        Text("用于将文字输入到其他应用")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("打开系统设置") {
                            appState.openAccessibilitySettings()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            // Refresh hint
            if !appState.isPermissionGranted {
                Text("授权后请重新打开此菜单以刷新状态")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }
}
