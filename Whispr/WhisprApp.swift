import SwiftUI

@main
struct WhisprApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        // Menu bar icon with dynamic state
        MenuBarExtra {
            MenuBarView(appState: appState)
        } label: {
            MenuBarLabel(appState: appState)
        }

        // Setup wizard window (first launch)
        Window("Whispr 设置向导", id: "setup") {
            SetupView(appState: appState)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        // Settings window
        Settings {
            SettingsView(appState: appState)
        }
    }
}

/// Wrapper view for MenuBarExtra label — provides access to @Environment(\.openWindow)
private struct MenuBarLabel: View {
    var appState: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Label("Whispr", systemImage: appState.menuBarIcon)
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(appState.isRecordingActive ? .red : .primary)
            .task {
                await appState.setup()
            }
            .onChange(of: appState.showSetupWindow) { _, show in
                if show {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "setup")
                }
            }
    }
}
