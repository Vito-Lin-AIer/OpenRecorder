import AVFoundation

@MainActor
final class EchoCancelledMicrophone {
    private let engine = AVAudioEngine()
    private var observer: NSObjectProtocol?
    private var tapInstalled = false

    func start(onSample: @escaping @Sendable (CMSampleBuffer) -> Void,
               onFailure: @escaping @MainActor (Error) -> Void) throws {
        let input = engine.inputNode
        try input.setVoiceProcessingEnabled(true)
        let hardware = input.outputFormat(forBus: 0)
        guard hardware.sampleRate > 0, hardware.channelCount > 0,
              let mono = AVAudioFormat(standardFormatWithSampleRate: hardware.sampleRate, channels: 1)
        else { throw MicrophoneError.unavailable }

        // AVAudioEngine can stop while the default input/output pair is being reconfigured.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.tapInstalled, !self.engine.isRunning else { return }
                do {
                    try self.startEngine()
                } catch {
                    self.stop()
                    onFailure(error)
                }
            }
        }
        do {
            try Self.installTap(input: input, format: mono, onSample: onSample) { [weak self] error in
                Task { @MainActor in
                    guard let self, self.tapInstalled else { return }
                    self.stop()
                    onFailure(error)
                }
            }
            tapInstalled = true
            try startEngine()
        } catch {
            stop()
            throw error
        }
    }

    private func startEngine() throws {
        try engine.start()
        let input = engine.inputNode
        guard input.isVoiceProcessingEnabled, !input.isVoiceProcessingBypassed else {
            throw MicrophoneError.unavailable
        }
        if #available(macOS 14, *) {
            input.voiceProcessingOtherAudioDuckingConfiguration = .init(
                enableAdvancedDucking: false, duckingLevel: .min
            )
        }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine.stop()
        if tapInstalled { engine.inputNode.removeTap(onBus: 0) }
        tapInstalled = false
    }

    private nonisolated static func installTap(input: AVAudioInputNode, format: AVAudioFormat,
                                               onSample: @escaping @Sendable (CMSampleBuffer) -> Void,
                                               onError: @escaping @Sendable (Error) -> Void) throws {
        // Copy the tap's reusable storage before transferring the sample to the writer.
        @Sendable func receive(_ list: UnsafePointer<AudioBufferList>, frames: Int,
                               format: AVAudioFormat, time: AVAudioTime) {
            guard frames > 0 else { return }
            do {
                onSample(try makeSample(list, frames: frames, format: format, time: time))
            } catch {
                onError(error)
            }
        }
        #if compiler(>=6.4)
        if #available(macOS 27, *) {
            try input.installAudioTap(onBus: 0, bufferSize: 1024, format: format) { buffer, time in
                buffer.withUnsafeAudioBufferList { list in
                    receive(list, frames: buffer.frameLength, format: buffer.format, time: time)
                }
            }
            return
        }
        #endif
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, time in
            receive(buffer.audioBufferList, frames: Int(buffer.frameLength), format: buffer.format, time: time)
        }
    }

    nonisolated static func makeSample(_ list: UnsafePointer<AudioBufferList>, frames: Int,
                                       format: AVAudioFormat, time: AVAudioTime) throws -> CMSampleBuffer {
        guard frames > 0, format.channelCount == 1, format.sampleRate > 0 else {
            throw MicrophoneError.unavailable
        }
        let rate = CMTimeScale(format.sampleRate)
        // ScreenCaptureKit timestamps use the host clock, not the time the tap delivers its batch.
        let start = time.isHostTimeValid && time.hostTime > 0
            ? CMClockMakeHostTimeFromSystemUnits(time.hostTime)
            : CMClockGetTime(CMClockGetHostTimeClock()) - CMTime(value: Int64(frames), timescale: rate)
        let timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: rate),
                                        presentationTimeStamp: start, decodeTimeStamp: .invalid)
        let sample = try CMSampleBuffer(dataBuffer: nil, formatDescription: format.formatDescription,
                                        numSamples: frames, sampleTimings: [timing],
                                        sampleSizes: [Int(format.streamDescription.pointee.mBytesPerFrame)])
        try sample.setDataBuffer(fromAudioBufferList: list)
        return sample
    }

    private enum MicrophoneError: LocalizedError {
        case unavailable
        var errorDescription: String? { "当前默认麦克风无法使用回声消除，请检查系统输入设备或关闭 AEC。" }
    }
}
