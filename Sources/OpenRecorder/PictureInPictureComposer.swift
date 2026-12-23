import AVFoundation
import CoreImage
import CoreVideo
import Foundation

enum PictureInPictureComposer {
    static func compose(screenURL: URL, cameraURL: URL, outputURL: URL, settings: RecorderSettings, positionKeyframes: [PiPPositionKeyframe] = []) async throws {
        let screen = AVURLAsset(url: screenURL)
        let camera = AVURLAsset(url: cameraURL)
        guard let screenTrack = screen.tracks(withMediaType: .video).first,
              let cameraTrack = camera.tracks(withMediaType: .video).first else {
            throw CompositionError.missingVideoTrack
        }

        let composition = AVMutableComposition()
        guard let screenCompositionTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let cameraCompositionTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw CompositionError.trackSetupFailed
        }

        let duration = screen.duration
        try screenCompositionTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: screenTrack, at: .zero)
        let cameraDuration = CMTimeMinimum(camera.duration, duration)
        try cameraCompositionTrack.insertTimeRange(CMTimeRange(start: .zero, duration: cameraDuration), of: cameraTrack, at: .zero)

        for audioTrack in screen.tracks(withMediaType: .audio) {
            guard let audio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            try audio.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: audioTrack, at: .zero)
        }

        let transformedSize = screenTrack.naturalSize.applying(screenTrack.preferredTransform)
        let renderWidth = abs(transformedSize.width)
        let renderHeight = abs(transformedSize.height)
        let renderSize = CGSize(width: renderWidth, height: renderHeight)
        let previewRect = PiPLayout.rect(settings: settings, canvas: renderSize)
        let cameraRect = CGRect(x: previewRect.minX, y: renderHeight - previewRect.maxY,
                                width: previewRect.width, height: previewRect.height)
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(settings.preset.frameRate))
        videoComposition.customVideoCompositorClass = PiPVideoCompositor.self
        videoComposition.instructions = [
            PiPVideoCompositionInstruction(
                timeRange: CMTimeRange(start: .zero, duration: duration),
                screenTrackID: screenCompositionTrack.trackID,
                cameraTrackID: cameraCompositionTrack.trackID,
                renderSize: renderSize,
                cameraRect: cameraRect,
                shape: settings.pipShape,
                mirrored: settings.pipMirrored,
                settings: settings, positionKeyframes: positionKeyframes
            )
        ]

        try? FileManager.default.removeItem(at: outputURL)
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw CompositionError.exportUnavailable
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .mov
        exporter.videoComposition = videoComposition
        try await withCheckedThrowingContinuation { continuation in
            exporter.exportAsynchronously {
                switch exporter.status {
                case .completed:
                    continuation.resume()
                case .failed:
                    continuation.resume(throwing: exporter.error ?? CompositionError.exportFailed)
                case .cancelled:
                    continuation.resume(throwing: CompositionError.exportCancelled)
                default:
                    continuation.resume(throwing: CompositionError.exportFailed)
                }
            }
        }
    }

    enum CompositionError: LocalizedError {
        case missingVideoTrack
        case trackSetupFailed
        case exportUnavailable
        case exportFailed
        case exportCancelled
        case renderFailed

        var errorDescription: String? {
            switch self {
            case .missingVideoTrack: return "The camera or screen recording has no video track."
            case .trackSetupFailed: return "Unable to prepare the picture-in-picture timeline."
            case .exportUnavailable: return "The video exporter is unavailable."
            case .exportFailed: return "Picture-in-picture export failed."
            case .exportCancelled: return "Picture-in-picture export was cancelled."
            case .renderFailed: return "Picture-in-picture frame rendering failed."
            }
        }
    }
}

private final class PiPVideoCompositionInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    let screenTrackID: CMPersistentTrackID
    let cameraTrackID: CMPersistentTrackID
    let renderSize: CGSize
    let cameraRect: CGRect
    let shape: RecorderSettings.PiPShape
    let mirrored: Bool
    let settings: RecorderSettings
    let positionKeyframes: [PiPPositionKeyframe]

    init(timeRange: CMTimeRange, screenTrackID: CMPersistentTrackID, cameraTrackID: CMPersistentTrackID, renderSize: CGSize, cameraRect: CGRect, shape: RecorderSettings.PiPShape, mirrored: Bool, settings: RecorderSettings, positionKeyframes: [PiPPositionKeyframe]) {
        self.timeRange = timeRange
        self.screenTrackID = screenTrackID
        self.cameraTrackID = cameraTrackID
        self.renderSize = renderSize
        self.cameraRect = cameraRect
        self.shape = shape
        self.mirrored = mirrored
        self.settings = settings
        self.positionKeyframes = positionKeyframes.sorted { $0.time < $1.time }
        self.requiredSourceTrackIDs = [NSNumber(value: screenTrackID), NSNumber(value: cameraTrackID)]
    }
}

private final class PiPVideoCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    private let context = CIContext(options: [.workingColorSpace: NSNull()])
    private let renderQueue = DispatchQueue(label: "org.openrecorder.pip-compositor", qos: .userInitiated)
    private var renderContext: AVVideoCompositionRenderContext?

    var sourcePixelBufferAttributes: [String: any Sendable]? {
        [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    }

    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {
        renderQueue.sync { renderContext = newRenderContext }
    }

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        renderQueue.async { [weak self] in
            guard let self else { return }
            guard let instruction = request.videoCompositionInstruction as? PiPVideoCompositionInstruction,
                  let screenBuffer = request.sourceFrame(byTrackID: instruction.screenTrackID),
                  let cameraBuffer = request.sourceFrame(byTrackID: instruction.cameraTrackID),
                  let renderContext else {
                request.finish(with: PictureInPictureComposer.CompositionError.renderFailed)
                return
            }

            let screen = CIImage(cvPixelBuffer: screenBuffer)
            let camera = CIImage(cvPixelBuffer: cameraBuffer)
            var settings = instruction.settings
            let center = PiPLayout.center(at: request.compositionTime.seconds,
                                          initialX: settings.pipCenterX, initialY: settings.pipCenterY,
                                          keyframes: instruction.positionKeyframes)
            settings.pipCenterX = center.x
            settings.pipCenterY = center.y
            let topRect = PiPLayout.rect(settings: settings, canvas: instruction.renderSize)
            let cameraRect = CGRect(x: topRect.minX, y: instruction.renderSize.height - topRect.maxY,
                                    width: topRect.width, height: topRect.height)
            let transformedCamera = PiPLayout.cameraImage(camera, in: cameraRect, mirrored: instruction.mirrored)
            let mask = Self.maskImage(size: cameraRect.size, shape: instruction.shape)
                .transformed(by: CGAffineTransform(translationX: cameraRect.minX, y: cameraRect.minY))
            let composited = transformedCamera.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: screen,
                kCIInputMaskImageKey: mask
            ])
            guard let output = renderContext.newPixelBuffer() else {
                request.finish(with: PictureInPictureComposer.CompositionError.renderFailed)
                return
            }
            self.context.render(composited, to: output, bounds: CGRect(origin: .zero, size: instruction.renderSize), colorSpace: nil)
            request.finish(withComposedVideoFrame: output)
        }
    }

    func cancelAllPendingVideoCompositionRequests() {}
    func cancelPendingVideoCompositionRequest(_ request: AVAsynchronousVideoCompositionRequest) {}

    private static func maskImage(size: CGSize, shape: RecorderSettings.PiPShape) -> CIImage {
        let width = max(2, Int(size.width.rounded()))
        let height = max(2, Int(size.height.rounded()))
        let colorSpace = CGColorSpaceCreateDeviceGray()
        let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: colorSpace, bitmapInfo: 0)!
        bitmap.setFillColor(gray: 0, alpha: 1)
        bitmap.fill(CGRect(x: 0, y: 0, width: width, height: height))
        bitmap.setFillColor(gray: 1, alpha: 1)
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        switch shape {
        case .circle: bitmap.fillEllipse(in: bounds)
        case .roundedRectangle: bitmap.addPath(CGPath(roundedRect: bounds, cornerWidth: min(size.width, size.height) * 0.08, cornerHeight: min(size.width, size.height) * 0.08, transform: nil)); bitmap.fillPath()
        case .pill: bitmap.addPath(CGPath(roundedRect: bounds, cornerWidth: size.height / 2, cornerHeight: size.height / 2, transform: nil)); bitmap.fillPath()
        }
        guard let image = bitmap.makeImage() else { return CIImage(color: .white).cropped(to: bounds) }
        return CIImage(cgImage: image)
    }
}
