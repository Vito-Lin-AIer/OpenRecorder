import AVFoundation
import CoreMedia
import Foundation

private final class CameraSampleWriter: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private var didStartSession = false

    init(writer: AVAssetWriter, input: AVAssetWriterInput, adaptor: AVAssetWriterInputPixelBufferAdaptor) {
        self.writer = writer
        self.input = input
        self.adaptor = adaptor
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard CMSampleBufferDataIsReady(sampleBuffer) else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        if !didStartSession {
            guard writer.startWriting() else { return }
            writer.startSession(atSourceTime: timestamp)
            didStartSession = true
        }
        guard input.isReadyForMoreMediaData else { return }
        _ = adaptor.append(pixelBuffer, withPresentationTime: timestamp)
    }

    func finish(completion: @escaping @Sendable (Bool) -> Void) {
        guard didStartSession else {
            writer.cancelWriting()
            completion(false)
            return
        }
        input.markAsFinished()
        writer.finishWriting { completion(self.writer.status == .completed) }
    }
}

@MainActor
final class CameraRecorder: NSObject, ObservableObject {
    private let session: AVCaptureSession
    private let sessionQueue: DispatchQueue
    private let output = AVCaptureVideoDataOutput()
    private let sampleQueue = DispatchQueue(label: "org.openrecorder.camera-writer", qos: .userInitiated)
    private var sampleWriter: CameraSampleWriter?
    private(set) var outputURL: URL?
    private(set) var activeDimensions = CMVideoDimensions(width: 0, height: 0)
    private var pixelFormat: OSType = kCVPixelFormatType_32BGRA

    init(session: AVCaptureSession, sessionQueue: DispatchQueue) {
        self.session = session
        self.sessionQueue = sessionQueue
        super.init()
    }

    func start(to url: URL, frameRate: Int = 30, resolution: RecorderSettings.CameraResolution = .hd1080) async throws {
        guard sampleWriter == nil else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let device = sessionQueue.sync(execute: { session.inputs
            .compactMap({ $0 as? AVCaptureDeviceInput })
            .first(where: { $0.device.hasMediaType(.video) })?.device
            }) ?? AVCaptureDevice.default(for: .video) else { throw CameraError.noCamera }
        let authorized = await AVCaptureDevice.requestAccess(for: .video)
        guard authorized else { throw CameraError.permissionDenied }

        let requestedRate = max(1, frameRate)
        do {
            try sessionQueue.sync {
                session.beginConfiguration()
                defer { session.commitConfiguration() }
                if session.canSetSessionPreset(.high) {
                    session.sessionPreset = .high
                }
                if !session.inputs.contains(where: { ($0 as? AVCaptureDeviceInput)?.device.uniqueID == device.uniqueID }) {
                    let input = try AVCaptureDeviceInput(device: device)
                    guard session.canAddInput(input) else {
                        throw CameraError.noCamera
                    }
                    session.addInput(input)
                }

                var didLockDevice = false
                do {
                    try device.lockForConfiguration()
                    didLockDevice = true
                } catch {
                    // Keep the current hardware format if another client owns the lock.
                }
                if didLockDevice {
                    if let format = Self.bestFormat(for: device, resolution: resolution, frameRate: requestedRate) {
                        device.activeFormat = format
                    }
                    if device.activeFormat.videoSupportedFrameRateRanges.contains(where: {
                        $0.minFrameRate <= Double(requestedRate) && $0.maxFrameRate >= Double(requestedRate)
                    }) {
                        device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(requestedRate))
                        device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: CMTimeScale(requestedRate))
                    }
                    activeDimensions = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
                    device.unlockForConfiguration()
                } else {
                    activeDimensions = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
                }

                output.alwaysDiscardsLateVideoFrames = true
                pixelFormat = Self.preferredPixelFormat(from: output.availableVideoPixelFormatTypes)
                output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: pixelFormat]
                guard session.canAddOutput(output) else {
                    throw CameraError.noCamera
                }
                session.addOutput(output)
            }
        } catch {
            removeOutput()
            throw error
        }

        guard activeDimensions.width > 0, activeDimensions.height > 0 else { throw CameraError.noCamera }
        let writer: AVAssetWriter
        do {
            writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        } catch {
            removeOutput()
            throw error
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(activeDimensions.width),
            AVVideoHeightKey: Int(activeDimensions.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Self.bitrate(dimensions: activeDimensions, frameRate: requestedRate),
                AVVideoExpectedSourceFrameRateKey: requestedRate,
                AVVideoMaxKeyFrameIntervalKey: requestedRate
            ]
        ])
        input.expectsMediaDataInRealTime = true
        guard writer.canAdd(input) else {
            removeOutput()
            throw CameraError.writerSetupFailed
        }
        writer.add(input)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: pixelFormat,
            kCVPixelBufferWidthKey as String: Int(activeDimensions.width),
            kCVPixelBufferHeightKey as String: Int(activeDimensions.height)
        ])
        let sampleWriter = CameraSampleWriter(writer: writer, input: input, adaptor: adaptor)
        self.sampleWriter = sampleWriter
        self.outputURL = url
        output.setSampleBufferDelegate(sampleWriter, queue: sampleQueue)
        sessionQueue.sync { if !session.isRunning { session.startRunning() } }
    }

    func stop() async -> URL? {
        guard let sampleWriter else { return outputURL }
        removeOutput()
        sampleQueue.sync {}
        return await withCheckedContinuation { continuation in
            sampleWriter.finish { [weak self] success in
                Task { @MainActor in
                    guard let self else {
                        continuation.resume(returning: nil)
                        return
                    }
                    self.sampleWriter = nil
                    continuation.resume(returning: success ? self.outputURL : nil)
                }
            }
        }
    }

    private func removeOutput() {
        output.setSampleBufferDelegate(nil, queue: nil)
        sessionQueue.sync {
            session.beginConfiguration()
            if session.outputs.contains(where: { $0 === output }) { session.removeOutput(output) }
            session.commitConfiguration()
        }
    }

    private static func bestFormat(for device: AVCaptureDevice, resolution: RecorderSettings.CameraResolution, frameRate: Int) -> AVCaptureDevice.Format? {
        let supported = device.formats.filter { format in
            format.videoSupportedFrameRateRanges.contains {
                $0.minFrameRate <= Double(frameRate) && $0.maxFrameRate >= Double(frameRate)
            }
        }
        guard !supported.isEmpty else { return nil }
        guard let target = resolution.size else {
            return supported.max {
                let lhs = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
                let rhs = CMVideoFormatDescriptionGetDimensions($1.formatDescription)
                return Int64(lhs.width) * Int64(lhs.height) < Int64(rhs.width) * Int64(rhs.height)
            }
        }
        let aspect = Double(target.width) / Double(target.height)
        return supported.min {
            let lhs = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
            let rhs = CMVideoFormatDescriptionGetDimensions($1.formatDescription)
            return formatScore(lhs, target: target, aspect: aspect) < formatScore(rhs, target: target, aspect: aspect)
        }
    }

    private static func formatScore(_ dimensions: CMVideoDimensions, target: (width: Int, height: Int), aspect: Double) -> Double {
        let width = Double(dimensions.width)
        let height = Double(dimensions.height)
        let area = abs(log(max(1, width * height) / Double(target.width * target.height)))
        return area + abs(width / max(1, height) - aspect) * 3
    }

    private static func bitrate(dimensions: CMVideoDimensions, frameRate: Int) -> Int {
        let value = Int64(dimensions.width) * Int64(dimensions.height) * Int64(max(1, frameRate)) / 10
        return Int(min(Int64(40_000_000), max(Int64(4_000_000), value)))
    }

    private static func preferredPixelFormat(from formats: [OSType]) -> OSType {
        let supported = Set(formats)
        if supported.contains(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) {
            return kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        }
        if supported.contains(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange) {
            return kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        }
        return kCVPixelFormatType_32BGRA
    }
}

enum CameraError: LocalizedError {
    case noCamera
    case permissionDenied
    case writerSetupFailed

    var errorDescription: String? {
        switch self {
        case .noCamera: return "No camera is available."
        case .permissionDenied: return "Camera permission was denied."
        case .writerSetupFailed: return "Unable to prepare camera recording."
        }
    }
}
