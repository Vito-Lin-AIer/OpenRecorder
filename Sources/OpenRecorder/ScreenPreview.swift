import CoreImage
import ScreenCaptureKit
import SwiftUI

private final class PreviewImageBox: @unchecked Sendable {
    let image: CGImage

    init(_ image: CGImage) {
        self.image = image
    }
}

private let previewCIContext = CIContext(options: [.cacheIntermediates: false])

@MainActor
final class ScreenPreviewController: NSObject, ObservableObject, SCStreamOutput, SCStreamDelegate {
    @Published private(set) var image: CGImage?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private var stream: SCStream?
    private var generation = 0
    private let previewQueue = DispatchQueue(label: "org.openrecorder.preview", qos: .userInitiated)

    func start(display: SCDisplay?, settings: RecorderSettings) async {
        guard let display else {
            stop()
            return
        }
        stop()
        let request = generation
        isLoading = true
        image = nil
        errorMessage = nil
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard request == generation, !Task.isCancelled else { return }
            let target = try CaptureTarget(settings: settings, display: display, content: content)
            let configuration = SCStreamConfiguration()
            target.configure(configuration, limit: CGSize(width: 960, height: 640))
            configuration.minimumFrameInterval = CMTime(value: 1, timescale: 15)
            configuration.queueDepth = 3
            configuration.pixelFormat = kCVPixelFormatType_32BGRA
            configuration.showsCursor = true
            configuration.capturesAudio = false
            let newStream = SCStream(filter: target.filter, configuration: configuration, delegate: self)
            try newStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: previewQueue)
            try await newStream.startCapture()
            guard request == generation, !Task.isCancelled else {
                try? await newStream.stopCapture()
                return
            }
            stream = newStream
            isLoading = false
        } catch {
            guard request == generation else { return }
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func stop() {
        generation += 1
        image = nil
        isLoading = false
        guard let stream else { return }
        self.stream = nil
        Task { try? await stream.stopCapture() }
        isLoading = false
    }

    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let image = previewCIContext.createCGImage(ciImage, from: ciImage.extent)
        guard let image else { return }
        let box = PreviewImageBox(image)
        let streamID = ObjectIdentifier(stream)
        Task { @MainActor [weak self] in
            guard let self, let current = self.stream, ObjectIdentifier(current) == streamID else { return }
            self.image = box.image
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        let streamID = ObjectIdentifier(stream)
        Task { @MainActor [weak self] in
            guard let self, let current = self.stream, ObjectIdentifier(current) == streamID else { return }
            self.stream = nil
            self.isLoading = false
            self.errorMessage = error.localizedDescription
        }
    }
}

struct ScreenPreviewView: View {
    @ObservedObject var controller: ScreenPreviewController
    private var image: CGImage? { controller.image }
    private var isLoading: Bool { controller.isLoading }
    private var errorMessage: String? { controller.errorMessage }

    var body: some View {
        ZStack {
            Color.black
            if let image {
                Image(decorative: image, scale: 1, orientation: .up)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else if isLoading {
                ProgressView("正在获取屏幕画面…").tint(.white).foregroundStyle(.white)
            } else if let errorMessage {
                VStack(spacing: 8) {
                    Image(systemName: "display.trianglebadge.exclamationmark").font(.system(size: 28))
                    Text("无法显示实时预览").font(.system(size: 14, weight: .semibold))
                    Text(errorMessage).font(.system(size: 10)).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.65)).lineLimit(3)
                }.foregroundStyle(.white).padding(20)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "display").font(.system(size: 28))
                    Text("选择屏幕后显示实时画面").font(.system(size: 14, weight: .semibold))
                }.foregroundStyle(.white.opacity(0.75))
            }
        }
    }
}
