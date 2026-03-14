import SwiftUI

struct ModelDownloadView: View {
    let progress: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("正在下载语音模型...")
                .font(.subheadline)

            ProgressView(value: progress)
                .progressViewStyle(.linear)

            HStack {
                Text("\(Int(progress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("约 400MB, 请保持网络连接")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }
}
