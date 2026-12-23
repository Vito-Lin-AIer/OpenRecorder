import AVFoundation
import SwiftUI

struct TimelineInspector: View {
    let url: URL
    @State private var start = 0.0
    @State private var end = 1.0

    private var duration: Double {
        max(0.1, AVURLAsset(url: url).duration.seconds)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Timeline").font(.headline)
                Spacer()
                Text(format(duration)).font(.caption).foregroundStyle(.secondary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6).fill(.blue.opacity(0.25))
                    HStack(spacing: 2) {
                        ForEach(0..<32, id: \.self) { index in
                            RoundedRectangle(cornerRadius: 1)
                                .fill(.blue.opacity(0.45))
                                .frame(height: CGFloat(8 + (index * 17) % 24))
                        }
                    }
                    .padding(.horizontal, 6)
                }
            }
            .frame(height: 42)
            HStack {
                Label("Video", systemImage: "film")
                Label("Audio", systemImage: "waveform")
                if AVURLAsset(url: url).tracks(withMediaType: .video).count > 1 {
                    Label("Camera", systemImage: "camera")
                }
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
        .onAppear { end = duration }
    }

    private func format(_ value: Double) -> String {
        String(format: "%02d:%02d", Int(value) / 60, Int(value) % 60)
    }
}
