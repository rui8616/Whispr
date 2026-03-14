import SwiftUI
import ServiceManagement

struct SettingsView: View {
    var appState: AppState
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("快捷键")
                    Spacer()
                    ShortcutRecorderView(name: .toggleRecording) { keyCode, modifiers in
                        appState.hotkeyManager.updateShortcut(carbonKeyCode: keyCode, carbonModifiers: modifiers)
                    }
                }

                Toggle("登录时自动启动", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        do {
                            if newValue {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            }
        }
        .formStyle(.grouped)
        .frame(width: 400, height: 200)
        .onDisappear {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
