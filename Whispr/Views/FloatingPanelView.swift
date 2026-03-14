import SwiftUI

struct FloatingPanelView: View {
    var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Top row: mic icon + audio level bar + status
            HStack(spacing: 8) {
                Image(systemName: "mic.fill")
                    .foregroundStyle(.red)
                    .font(.system(size: 14))

                // Audio level bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.gray.opacity(0.3))
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.green)
                            .frame(width: geo.size.width * CGFloat(appState.audioLevel))
                            .animation(.easeOut(duration: 0.1), value: appState.audioLevel)
                    }
                }
                .frame(height: 6)

                Text(statusLabel)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            // Bottom row: partial transcription text or error message
            Text(displayText)
                .font(.system(size: 13))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(width: 220, height: 70)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(.ultraThinMaterial)
        )
    }

    private var statusLabel: String {
        if appState.currentSession.state == .transcribing {
            return "处理中..."
        }
        return "录音中"
    }

    private var displayText: String {
        if let error = appState.currentSession.errorMessage {
            return error
        }
        let partial = appState.currentSession.partialText
        return partial.isEmpty ? "请开始说话..." : partial
    }
}
