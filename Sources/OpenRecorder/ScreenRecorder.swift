import AVFoundation
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

private final class SampleBufferBox: @unchecked Sendable {
    let value: CMSampleBuffer

    init(_ value: CMSampleBuffer) {
        self.value = value
    }
}

@MainActor
final class ScreenRecorder: NSObject, ObservableObject {
    enum State: Equatable {
        case idle
        case preparing
        case scheduled
        case recording
        case paused
        case stopping
        case failed(String)

        var label: String {
            switch self {
            case .idle: return "Ready"
            case .preparing: return "Preparing capture…"
            case .scheduled: return "Scheduled"
            case .recording: return "Recording"
            case .paused: return "Paused"
            case .stopping: return "Saving recording…"
            case .failed(let message): return message
            }
        }
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var lastOutputURL: URL?
    @Published private(set) var lastScreenshotURL: URL?
    @Published private(set) var lastCameraURL: URL?
    @Published private(set) var lastGIFURL: URL?
    @Published private(set) var audioLevel: Double = 0
    @Published private(set) var displays: [SCDisplay] = []
    @Published private(set) var windows: [SCWindow] = []
    @Published private(set) var microphones: [AVCaptureDevice] = []
    @Published private(set) var displayError: String?

    func dismissError() {
        if case .failed = state { state = .idle }
    }

    private var stream: SCStream?
    private var activeDisplayID: CGDirectDisplayID?
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var lastVideoFrame: CMSampleBuffer?
    private var lastAudioEnd: CMTime = .invalid
    private var audioInput: AVAssetWriterInput?
    private var microphoneInput: AVAssetWriterInput?
    private var echoMicrophone: EchoCancelledMicrophone?
    private var microphoneResumeTime: CMTime?
    private var microphoneFailure: String?
    private var cameraRecorder: CameraRecorder?
    private var interactionOverlay: InteractionOverlay?
    private var annotationOverlay: AnnotationOverlay?
    private var cameraURL: URL?
    private var scheduledTask: Task<Void, Never>?
    private var didStartSession = false
    private var outputURL: URL?
    private var activeSettings = RecorderSettings()
    private var captureStartedAt: TimeInterval?
    private var pipPositionKeyframes: [PiPPositionKeyframe] = []
    private let sampleQueue = DispatchQueue(label: "org.openrecorder.capture", qos: .userInitiated)

    func refreshDisplays() async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            displays = content.displays
            windows = content.windows.filter { $0.owningApplication != nil && $0.owningApplication?.bundleIdentifier != Bundle.main.bundleIdentifier && $0.windowLayer == 0 && $0.frame.width > 80 && $0.frame.height > 60 }
            displayError = displays.isEmpty ? "ScreenCaptureKit returned no displays (windows: \(content.windows.count))" : nil
            // A permission grant can happen while the app is open. Clear the
            // transient startup error once ScreenCaptureKit can see displays.
            if !displays.isEmpty, case .failed = state { state = .idle }
        } catch {
            // Permission discovery runs during launch and whenever the app
            // returns from System Settings. Do not turn a transient missing
            // permission into a sticky recorder failure; the banner already
            // explains how to grant it and the next Start click retries.
            displays = []
            displayError = error.localizedDescription
        }
    }

    func toggleAnnotation(screen: NSScreen?) {
        if let annotationOverlay { annotationOverlay.stop(); self.annotationOverlay = nil }
        else if activeSettings.captureMode != .window || state == .idle {
            let overlay = AnnotationOverlay()
            overlay.start(screen: screen)
            annotationOverlay = overlay
        }
        Task {
            guard let stream, let activeDisplayID else { return }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == activeDisplayID }) else { return }
                let target = try CaptureTarget(settings: activeSettings, display: display, content: content, includeAnnotations: true)
                try await stream.updateContentFilter(target.filter)
            } catch { displayError = error.localizedDescription }
        }
    }

    func refreshMicrophones() async {
        var types: [AVCaptureDevice.DeviceType] = [.externalUnknown]
        if #available(macOS 14.0, *) { types.append(.microphone) }
        microphones = AVCaptureDevice.DiscoverySession(
            deviceTypes: types,
            mediaType: .audio,
            position: .unspecified
        ).devices
    }

    func start(settings: RecorderSettings, displayIndex: Int = 0, cameraSession: AVCaptureSession? = nil, cameraSessionQueue: DispatchQueue? = nil) async {
        guard state == .idle else { return }
        if displays.isEmpty { await refreshDisplays() }
        guard !displays.isEmpty else {
            let detail = displayError.map { "（\($0)）" } ?? ""
            state = .failed("未检测到可录制的屏幕，请先在系统设置中开启屏幕录制权限，然后再试一次。\(detail)")
            return
        }
        scheduledTask = nil
        activeSettings = settings
        pipPositionKeyframes = [PiPPositionKeyframe(time: 0, centerX: settings.pipCenterX, centerY: settings.pipCenterY)]
        captureStartedAt = nil
        state = .preparing
        if settings.countdownSeconds > 0 {
            try? await Task.sleep(nanoseconds: UInt64(settings.countdownSeconds) * 1_000_000_000)
        }

        let display = displays[min(displayIndex, displays.count - 1)]
        activeDisplayID = display.displayID
        let destination = settings.outputDirectory.appendingPathComponent(settings.captureCamera ? Self.screenFileName() : Self.fileName())

        do {
            if settings.captureMicrophone {
                if settings.microphoneSource == .screenCaptureKit {
                    guard #available(macOS 15, *) else { throw RecorderError.microphoneUnsupported }
                }
                guard await AVCaptureDevice.requestAccess(for: .audio) else {
                    throw RecorderError.microphonePermissionDenied
                }
            }
            if settings.showAnnotationCanvas, settings.captureMode != .window {
                let annotation = AnnotationOverlay()
                let screen = NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == display.displayID }
                annotation.start(screen: screen)
                annotationOverlay = annotation
            }
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let target = try CaptureTarget(settings: settings, display: display, content: content, includeAnnotations: true)
            let preset = settings.preset.size
            let limit = settings.preset.isOriginal
                ? CGSize(width: target.sourceSize.width, height: target.sourceSize.height)
                : CGSize(width: preset.width, height: preset.height)
            let dimensions = CaptureGeometry.outputSize(source: target.sourceSize, limit: limit)
            try FileManager.default.createDirectory(at: settings.outputDirectory, withIntermediateDirectories: true)
            let assetWriter = try AVAssetWriter(outputURL: destination, fileType: .mov)
            let input = AVAssetWriterInput(
                mediaType: .video,
                outputSettings: [
                    AVVideoCodecKey: AVVideoCodecType.h264,
                    AVVideoWidthKey: dimensions.width,
                    AVVideoHeightKey: dimensions.height,
                    AVVideoCompressionPropertiesKey: [
                        AVVideoAverageBitRateKey: settings.preset.bitrate,
                        AVVideoExpectedSourceFrameRateKey: settings.preset.frameRate,
                        AVVideoMaxKeyFrameIntervalKey: settings.preset.frameRate * 2
                    ]
                ]
            )
            input.expectsMediaDataInRealTime = true
            guard assetWriter.canAdd(input) else { throw RecorderError.writerSetupFailed }
            assetWriter.add(input)

            let audio = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: 192_000
                ]
            )
            audio.expectsMediaDataInRealTime = true
            if settings.captureSystemAudio {
                guard assetWriter.canAdd(audio) else { throw RecorderError.writerSetupFailed }
                assetWriter.add(audio)
                audioInput = audio
            } else {
                audioInput = nil
            }

            let microphone = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 1,
                    AVEncoderBitRateKey: 128_000
                ]
            )
            microphone.expectsMediaDataInRealTime = true
            if settings.captureMicrophone {
                guard assetWriter.canAdd(microphone) else { throw RecorderError.writerSetupFailed }
                assetWriter.add(microphone)
                microphoneInput = microphone
            } else {
                microphoneInput = nil
            }

            let configuration = SCStreamConfiguration()
            target.configure(configuration, limit: dimensions)
            configuration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(settings.preset.frameRate))
            configuration.queueDepth = 5
            configuration.pixelFormat = kCVPixelFormatType_32BGRA
            configuration.showsCursor = settings.showCursor
            configuration.capturesAudio = settings.captureSystemAudio
            configuration.sampleRate = 48_000
            configuration.channelCount = 2
            if #available(macOS 15.0, *), settings.microphoneSource == .screenCaptureKit {
                configuration.captureMicrophone = true
                configuration.microphoneCaptureDeviceID = settings.microphoneDeviceID
            }

            let captureStream = SCStream(filter: target.filter, configuration: configuration, delegate: self)
            if settings.captureCamera {
                let cameraURL = settings.outputDirectory.appendingPathComponent(Self.cameraFileName())
                let camera = CameraRecorder(
                    session: cameraSession ?? AVCaptureSession(),
                    sessionQueue: cameraSessionQueue ?? DispatchQueue(label: "org.openrecorder.camera-session")
                )
                try await camera.start(to: cameraURL,
                                       frameRate: settings.cameraFrameRate.resolved(for: settings.preset),
                                       resolution: settings.cameraResolution)
                cameraRecorder = camera
                self.cameraURL = cameraURL
            }
            try captureStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
            if settings.captureSystemAudio {
                try captureStream.addStreamOutput(self, type: .audio, sampleHandlerQueue: sampleQueue)
            }
            if settings.microphoneSource == .voiceProcessing {
                try startEchoMicrophone()
            } else if settings.microphoneSource == .screenCaptureKit, #available(macOS 15.0, *) {
                try captureStream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: sampleQueue)
            }
            // A static region may deliver its only frame before startCapture returns.
            writer = assetWriter
            videoInput = input
            stream = captureStream
            outputURL = destination
            captureStartedAt = CMClockGetTime(CMClockGetHostTimeClock()).seconds
            try await captureStream.startCapture()
            guard stream === captureStream, state == .preparing else { return }
            if let microphoneFailure {
                try? await captureStream.stopCapture()
                throw RecorderError.echoCancellationFailed(microphoneFailure)
            }

            if settings.showClickEffects || settings.showKeystrokes {
                let overlay = InteractionOverlay()
                overlay.start(showClicks: settings.showClickEffects, showKeystrokes: settings.showKeystrokes)
                interactionOverlay = overlay
            }

            state = .recording
        } catch {
            lastCameraURL = await cameraRecorder?.stop()
            state = .failed(error.localizedDescription)
            cleanup()
        }
    }

    func schedule(settings: RecorderSettings, at date: Date, displayIndex: Int = 0, cameraSession: AVCaptureSession? = nil, cameraSessionQueue: DispatchQueue? = nil) {
        guard state == .idle else { return }
        let delay = max(0, date.timeIntervalSinceNow)
        state = .scheduled
        scheduledTask = Task { @MainActor [weak self] in
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            guard let self, !Task.isCancelled else { return }
            self.state = .idle
            await self.start(settings: settings, displayIndex: displayIndex, cameraSession: cameraSession, cameraSessionQueue: cameraSessionQueue)
            if settings.scheduledDurationSeconds > 0 {
                try? await Task.sleep(nanoseconds: UInt64(settings.scheduledDurationSeconds) * 1_000_000_000)
                if self.state == .recording || self.state == .paused { await self.stop() }
            }
        }
    }

    func cancelSchedule() {
        guard state == .scheduled else { return }
        scheduledTask?.cancel()
        scheduledTask = nil
        state = .idle
    }

    func takeScreenshot(settings: RecorderSettings, displayIndex: Int = 0) async {
        guard state == .idle, !displays.isEmpty else { return }
        state = .preparing
        guard #available(macOS 14.0, *) else {
            state = .failed("Screenshots require macOS 14 or later")
            return
        }
        let display = displays[min(displayIndex, displays.count - 1)]
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let target = try CaptureTarget(settings: settings, display: display, content: content)
            let configuration = SCStreamConfiguration()
            target.configure(configuration, limit: CGSize(width: display.width, height: display.height))
            configuration.pixelFormat = kCVPixelFormatType_32BGRA
            configuration.showsCursor = settings.showCursor
            let image = try await SCScreenshotManager.captureImage(contentFilter: target.filter, configuration: configuration)
            try FileManager.default.createDirectory(at: settings.outputDirectory, withIntermediateDirectories: true)
            let url = settings.outputDirectory.appendingPathComponent(Self.screenshotName())
            guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
                throw RecorderError.screenshotFailed
            }
            CGImageDestinationAddImage(destination, image, nil)
            guard CGImageDestinationFinalize(destination) else { throw RecorderError.screenshotFailed }
            lastScreenshotURL = url
            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func exportGIF(settings: RecorderSettings) async {
        guard state == .idle, let sourceURL = lastOutputURL else { return }
        state = .preparing
        do {
            let asset = AVURLAsset(url: sourceURL)
            let duration = asset.duration.seconds
            guard duration.isFinite, duration > 0 else { throw RecorderError.gifFailed }
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 960, height: 540)
            try FileManager.default.createDirectory(at: settings.outputDirectory, withIntermediateDirectories: true)
            let url = settings.outputDirectory.appendingPathComponent(Self.gifName())
            guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, 0, nil) else {
                throw RecorderError.gifFailed
            }
            let loopProperties = [
                kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFLoopCount as String: 0]
            ]
            CGImageDestinationSetProperties(destination, loopProperties as CFDictionary)
            let frameDelay = 0.1
            var time = 0.0
            while time < duration {
                let image = try generator.copyCGImage(at: CMTime(seconds: time, preferredTimescale: 600), actualTime: nil)
                let frameProperties = [
                    kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFDelayTime as String: frameDelay]
                ]
                CGImageDestinationAddImage(destination, image, frameProperties as CFDictionary)
                time += frameDelay
            }
            guard CGImageDestinationFinalize(destination) else { throw RecorderError.gifFailed }
            lastGIFURL = url
            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func trimLatest(start: Double, tail: Double, settings: RecorderSettings) async {
        guard state == .idle, let sourceURL = lastOutputURL else { return }
        state = .preparing
        do {
            let output = settings.outputDirectory.appendingPathComponent(Self.trimName())
            try FileManager.default.createDirectory(at: settings.outputDirectory, withIntermediateDirectories: true)
            try await VideoEditor.trim(sourceURL: sourceURL, start: start, tail: tail, outputURL: output)
            lastOutputURL = output
            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func joinVideos(_ urls: [URL], settings: RecorderSettings) async {
        guard state == .idle else { return }
        state = .preparing
        do {
            let output = settings.outputDirectory.appendingPathComponent(Self.joinName())
            try FileManager.default.createDirectory(at: settings.outputDirectory, withIntermediateDirectories: true)
            try await VideoEditor.concatenate(urls: urls, outputURL: output)
            lastOutputURL = output
            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func stop() async {
        guard (state == .recording || state == .paused), let captureStream = stream else { return }
        state = .stopping
        stopEchoMicrophone()
        do {
            try await captureStream.stopCapture()
            interactionOverlay?.stop()
            annotationOverlay?.stop()
            lastCameraURL = await cameraRecorder?.stop()
            guard didStartSession, writer?.status == .writing else {
                let message = writer?.error?.localizedDescription ?? "还未收到可用的视频帧，请稍后再试。"
                cleanup()
                state = .failed(message)
                return
            }
            extendStaticFrameToAudioEnd()
            videoInput?.markAsFinished()
            audioInput?.markAsFinished()
            microphoneInput?.markAsFinished()
            await finishWriter()
        } catch {
            lastCameraURL = await cameraRecorder?.stop()
            state = .failed(error.localizedDescription)
            cleanup()
        }
    }

    private func extendStaticFrameToAudioEnd() {
        // ScreenCaptureKit stops sending images while a region stays still.
        guard let frame = lastVideoFrame, lastAudioEnd.isNumeric,
              let videoInput, videoInput.isReadyForMoreMediaData else { return }
        let duration = CMTime(value: 1, timescale: CMTimeScale(activeSettings.preset.frameRate))
        let start = lastAudioEnd - duration
        guard start > frame.presentationTimeStamp + duration else { return }
        let timing = CMSampleTimingInfo(duration: duration, presentationTimeStamp: start, decodeTimeStamp: .invalid)
        if let finalFrame = try? CMSampleBuffer(copying: frame, withNewTiming: [timing]) {
            videoInput.append(finalFrame)
        }
    }

    func togglePause() {
        guard state == .recording || state == .paused else { return }
        if state == .paused { microphoneResumeTime = CMClockGetTime(CMClockGetHostTimeClock()) }
        state = state == .recording ? .paused : .recording
    }

    private func startEchoMicrophone() throws {
        let microphone = EchoCancelledMicrophone()
        echoMicrophone = microphone
        do {
            try microphone.start { [weak self, weak microphone] sample in
                let level = Self.level(from: sample)
                let box = SampleBufferBox(sample)
                Task { @MainActor in
                    guard let self, let microphone, self.echoMicrophone === microphone else { return }
                    self.appendMicrophone(box.value, level: level)
                }
            } onFailure: { [weak self, weak microphone] error in
                guard let self, let microphone, self.echoMicrophone === microphone else { return }
                self.microphoneFailure = error.localizedDescription
                Task { await self.stop() }
            }
        } catch {
            throw RecorderError.echoCancellationFailed(error.localizedDescription)
        }
    }

    private func stopEchoMicrophone() {
        echoMicrophone?.stop()
        echoMicrophone = nil
    }

    private func appendMicrophone(_ sample: CMSampleBuffer, level: Double) {
        guard state == .recording else { return }
        // A tap may deliver samples captured while paused after the user resumes.
        if let microphoneResumeTime, sample.presentationTimeStamp < microphoneResumeTime { return }
        audioLevel = activeSettings.captureSystemAudio ? max(audioLevel, level) : level
        guard didStartSession, let microphoneInput, microphoneInput.isReadyForMoreMediaData else { return }
        appendAudio(sample, to: microphoneInput)
    }

    private func appendAudio(_ sample: CMSampleBuffer, to input: AVAssetWriterInput) {
        guard input.append(sample) else { return }
        let end = sample.presentationTimeStamp + sample.duration
        if end.isNumeric, !lastAudioEnd.isNumeric || end > lastAudioEnd { lastAudioEnd = end }
    }

    func recordPiPPosition(centerX: Double, centerY: Double) {
        guard state == .recording || state == .paused else { return }
        let now = CMClockGetTime(CMClockGetHostTimeClock()).seconds
        let time = max(pipPositionKeyframes.last?.time ?? 0, max(0, now - (captureStartedAt ?? now)))
        let point = PiPPositionKeyframe(time: time, centerX: min(1, max(0, centerX)), centerY: min(1, max(0, centerY)))
        // Preserve drag-start/stop anchors so idle intervals never interpolate into a later drag.
        if pipPositionKeyframes.last?.time == time {
            pipPositionKeyframes[pipPositionKeyframes.count - 1] = point
        } else {
            pipPositionKeyframes.append(point)
        }
    }

    private func finishWriter() async {
        guard let writer else { cleanup(); return }
        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }
        guard writer.status == .completed else {
            let detail = writer.error.map { String(describing: $0 as NSError) } ?? "没有收到可用的视频帧"
            cleanup()
            state = .failed("屏幕视频保存失败：\(detail)")
            return
        }
        let rawOutputURL = outputURL
        if let rawOutputURL, let cameraURL, FileManager.default.fileExists(atPath: cameraURL.path) {
            let finalURL = rawOutputURL.deletingLastPathComponent().appendingPathComponent(Self.fileName())
            do {
                try await PictureInPictureComposer.compose(screenURL: rawOutputURL, cameraURL: cameraURL, outputURL: finalURL,
                                                           settings: activeSettings, positionKeyframes: pipPositionKeyframes)
                lastOutputURL = finalURL
            } catch {
                lastOutputURL = rawOutputURL
                cleanup()
                state = .failed("画中画合成失败，原始屏幕视频和摄像头视频已保留：\(error.localizedDescription)")
                return
            }
        } else {
            lastOutputURL = rawOutputURL
        }
        let failure = microphoneFailure
        cleanup()
        if let failure {
            state = .failed("回声消除中断，已保存此前的录制内容。\(failure)")
        } else {
            state = .idle
        }
    }

    private func cleanup() {
        stopEchoMicrophone()
        microphoneResumeTime = nil
        microphoneFailure = nil
        annotationOverlay?.stop()
        activeDisplayID = nil
        stream = nil
        if writer?.status == .writing { writer?.cancelWriting() }
        writer = nil
        lastVideoFrame = nil
        lastAudioEnd = .invalid
        videoInput = nil
        audioInput = nil
        microphoneInput = nil
        cameraRecorder = nil
        interactionOverlay = nil
        annotationOverlay = nil
        cameraURL = nil
        outputURL = nil
        didStartSession = false
        captureStartedAt = nil
        pipPositionKeyframes = []
        audioLevel = 0
    }

    nonisolated static func level(from sampleBuffer: CMSampleBuffer) -> Double {
        guard let format = sampleBuffer.formatDescription,
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
              asbd.mFormatID == kAudioFormatLinearPCM else { return 0 }
        return (try? sampleBuffer.withAudioBufferList { buffers, _ in
            var sum = 0.0
            var count = 0
            for buffer in buffers {
                guard let data = buffer.mData else { continue }
                let bytes = UnsafeRawBufferPointer(start: data, count: Int(buffer.mDataByteSize))
                if asbd.mBitsPerChannel == 32, asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0 {
                    let samples = bytes.bindMemory(to: Float.self)
                    for sample in samples { sum += Double(sample * sample) }
                    count += samples.count
                } else if asbd.mBitsPerChannel == 16 {
                    let samples = bytes.bindMemory(to: Int16.self)
                    for sample in samples {
                        let normalized = Double(sample) / Double(Int16.max)
                        sum += normalized * normalized
                    }
                    count += samples.count
                }
            }
            guard count > 0 else { return 0.0 }
            return min(1, sqrt(sum / Double(count)) * 3)
        }) ?? 0
    }

    private static func fileName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "OpenRecorder-\(formatter.string(from: Date())).mov"
    }

    private static func screenFileName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "OpenRecorder-Screen-\(formatter.string(from: Date())).mov"
    }

    private static func screenshotName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "OpenRecorder-Screenshot-\(formatter.string(from: Date())).png"
    }

    private static func gifName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "OpenRecorder-\(formatter.string(from: Date())).gif"
    }

    private static func trimName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "OpenRecorder-Trimmed-\(formatter.string(from: Date())).mov"
    }

    private static func joinName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "OpenRecorder-Joined-\(formatter.string(from: Date())).mov"
    }

    private static func cameraFileName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "OpenRecorder-Camera-\(formatter.string(from: Date())).mov"
    }

    enum RecorderError: LocalizedError {
        case writerSetupFailed
        case microphonePermissionDenied
        case microphoneUnsupported
        case echoCancellationFailed(String)
        case screenshotFailed
        case gifFailed

        var errorDescription: String? {
            switch self {
            case .writerSetupFailed: return "Unable to configure the video writer."
            case .microphonePermissionDenied: return "请在系统设置的“隐私与安全性”中允许录屏工坊使用麦克风。"
            case .microphoneUnsupported: return "当前系统请使用系统默认麦克风并开启回声消除，其他麦克风模式需要 macOS 15 或更高版本。"
            case .echoCancellationFailed(let message): return "无法启动回声消除。\(message)"
            case .screenshotFailed: return "Unable to save the screenshot."
            case .gifFailed: return "Unable to export the GIF."
            }
        }
    }
}

extension ScreenRecorder: SCStreamOutput, SCStreamDelegate {
    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard CMSampleBufferIsValid(sampleBuffer) else { return }
        let boxedSampleBuffer = SampleBufferBox(sampleBuffer)
        let isMicrophone: Bool
        if #available(macOS 15.0, *) { isMicrophone = type == .microphone } else { isMicrophone = false }
        let measuredLevel = (type == .audio || isMicrophone) ? Self.level(from: sampleBuffer) : nil
        let streamID = ObjectIdentifier(stream)
        Task { @MainActor [weak self, boxedSampleBuffer] in
            guard let self, let current = self.stream, ObjectIdentifier(current) == streamID,
                  self.state == .recording || (self.state == .preparing && type == .screen),
                  let input = self.videoInput else { return }
            if type == .audio {
                if let measuredLevel { self.audioLevel = measuredLevel }
                guard self.didStartSession, let audioInput = self.audioInput, audioInput.isReadyForMoreMediaData else { return }
                self.appendAudio(boxedSampleBuffer.value, to: audioInput)
                return
            }
            if #available(macOS 15.0, *), type == .microphone {
                guard self.activeSettings.microphoneSource == .screenCaptureKit else { return }
                self.appendMicrophone(boxedSampleBuffer.value, level: measuredLevel ?? 0)
                return
            }
            guard type == .screen else { return }
            guard CMSampleBufferGetImageBuffer(boxedSampleBuffer.value) != nil else { return }
            if !self.didStartSession {
                guard let writer = self.writer, writer.status == .unknown else { return }
                let timestamp = CMSampleBufferGetPresentationTimeStamp(boxedSampleBuffer.value)
                if let captureStartedAt = self.captureStartedAt {
                    let firstFrameOffset = timestamp.seconds - captureStartedAt
                    if firstFrameOffset > 0 {
                        self.pipPositionKeyframes = PiPLayout.align(self.pipPositionKeyframes,
                                                                    firstFrameOffset: firstFrameOffset)
                    }
                }
                guard writer.startWriting() else { return }
                writer.startSession(atSourceTime: timestamp)
                self.captureStartedAt = timestamp.seconds
                self.didStartSession = true
            }
            if input.isReadyForMoreMediaData, input.append(boxedSampleBuffer.value),
               self.audioInput != nil || self.microphoneInput != nil {
                self.lastVideoFrame = boxedSampleBuffer.value
            }
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        let streamID = ObjectIdentifier(stream)
        Task { @MainActor [weak self] in
            guard let self, let current = self.stream, ObjectIdentifier(current) == streamID,
                  self.state != .stopping else { return }
            self.state = .stopping
            self.stopEchoMicrophone()
            self.lastCameraURL = await self.cameraRecorder?.stop()
            self.state = .failed(error.localizedDescription)
            self.cleanup()
        }
    }
}
