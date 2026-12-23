import AVFoundation
import XCTest
@testable import OpenRecorder

final class RecorderSettingsTests: XCTestCase {
    func testPresetDimensions() {
        XCTAssertEqual(RecorderSettings.Preset.hd30.size.width, 1920)
        XCTAssertEqual(RecorderSettings.Preset.uhd30.size.height, 2160)
        XCTAssertEqual(RecorderSettings.Preset.hd60.frameRate, 60)
        XCTAssertTrue(RecorderSettings.Preset.original60.isOriginal)
        XCTAssertEqual(RecorderSettings.Preset.sd30.rawValue, "标清 · 1280×720 · 30 fps")
    }

    func testCameraResolutionOptionsExposeQualityLevels() {
        XCTAssertEqual(RecorderSettings.CameraResolution.standard.size?.width, 640)
        XCTAssertEqual(RecorderSettings.CameraResolution.hd720.size?.height, 720)
        XCTAssertEqual(RecorderSettings.CameraResolution.hd1080.size?.width, 1920)
        XCTAssertNil(RecorderSettings.CameraResolution.original.size)
        XCTAssertEqual(RecorderSettings.CameraFrameRate.follow.resolved(for: .hd60), 60)
        XCTAssertEqual(RecorderSettings.CameraFrameRate.fps30.resolved(for: .hd60), 30)
    }

    func testAudioCaptureModeMapping() {
        var settings = RecorderSettings()
        settings.audioCaptureMode = .none
        XCTAssertFalse(settings.captureSystemAudio)
        XCTAssertFalse(settings.captureMicrophone)

        settings.audioCaptureMode = .systemAndMicrophone
        XCTAssertTrue(settings.captureSystemAudio)
        XCTAssertTrue(settings.captureMicrophone)
        XCTAssertEqual(settings.audioCaptureMode, .systemAndMicrophone)
    }

    func testDefaultOutputIsDesktop() {
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        XCTAssertEqual(RecorderSettings().outputDirectory.standardizedFileURL, desktop.standardizedFileURL)
    }

    func testEchoCancellationRoutingAndLegacySettings() throws {
        var settings = RecorderSettings()
        settings.audioCaptureMode = .systemAndMicrophone
        let legacy = try JSONEncoder().encode(settings)
        settings = try JSONDecoder().decode(RecorderSettings.self, from: legacy)
        XCTAssertEqual(settings.microphoneSource, .voiceProcessing)
        settings.microphoneDeviceID = "external"
        XCTAssertEqual(settings.microphoneSource, .screenCaptureKit)
        settings.microphoneDeviceID = nil
        settings.echoCancellationEnabled = false
        XCTAssertEqual(settings.microphoneSource, .screenCaptureKit)
        settings.echoCancellationEnabled = true
        settings.audioCaptureMode = .microphone
        XCTAssertEqual(settings.microphoneSource, .voiceProcessing)
        settings.audioCaptureMode = .system
        XCTAssertEqual(settings.microphoneSource, .off)
        settings.audioCaptureMode = .none
        XCTAssertEqual(settings.microphoneSource, .off)
    }

    func testEchoCancelledSampleOwnsPCMAndPreservesHostTiming() throws {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480))
        buffer.frameLength = 480
        let samples = try XCTUnwrap(buffer.floatChannelData?[0])
        samples.update(repeating: 0.25, count: 480)
        let time = AVAudioTime(hostTime: mach_absolute_time())
        let sample = try EchoCancelledMicrophone.makeSample(buffer.audioBufferList, frames: 480,
                                                            format: format, time: time)
        samples[0] = 0
        XCTAssertEqual(sample.presentationTimeStamp, CMClockMakeHostTimeFromSystemUnits(time.hostTime))
        XCTAssertEqual(sample.duration.seconds, 0.01, accuracy: 0.000001)
        XCTAssertEqual(sample.dataReadiness, .ready)
        XCTAssertEqual(ScreenRecorder.level(from: sample), 0.75, accuracy: 0.000001)
        try sample.copyPCMData(fromRange: 0..<480, into: buffer.mutableAudioBufferList)
        XCTAssertEqual(samples[0], 0.25)
    }

    func testPictureInPictureDefaultsAreUsable() {
        let settings = RecorderSettings()
        XCTAssertEqual(settings.pipShape, .roundedRectangle)
        XCTAssertGreaterThan(settings.pipWidth, 0)
        XCTAssertGreaterThan(settings.pipHeight, 0)
        XCTAssertGreaterThan(settings.pipCenterX, settings.pipWidth / 2)
        XCTAssertLessThan(settings.pipCenterX, 1 - settings.pipWidth / 2)
    }
}
