import AVFoundation
import CoreImage
import XCTest
@testable import OpenRecorder

final class PiPExportTests: XCTestCase {
    func testExportPreservesMovementAndIdleIntervals() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let screen = directory.appendingPathComponent("screen.mov")
        let camera = directory.appendingPathComponent("camera.mov")
        let output = directory.appendingPathComponent("output.mov")
        try await makeVideo(at: screen, color: .blue)
        try await makeVideo(at: camera, color: .red)
        var settings = RecorderSettings()
        settings.pipWidth = 0.2
        settings.pipCenterX = 0.2
        settings.pipCenterY = 0.5
        let path = [
            PiPPositionKeyframe(time: 0, centerX: 0.2, centerY: 0.5),
            PiPPositionKeyframe(time: 0.5, centerX: 0.2, centerY: 0.5),
            PiPPositionKeyframe(time: 1, centerX: 0.8, centerY: 0.5),
            PiPPositionKeyframe(time: 1.5, centerX: 0.8, centerY: 0.5),
            PiPPositionKeyframe(time: 2, centerX: 0.5, centerY: 0.25)
        ]
        try await PictureInPictureComposer.compose(screenURL: screen, cameraURL: camera, outputURL: output,
                                                   settings: settings, positionKeyframes: path)
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: output))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let context = CIContext()
        for (time, x, y) in [(0.25, 0.2, 0.5), (0.75, 0.5, 0.5), (1.25, 0.8, 0.5), (2.25, 0.5, 0.25)] {
            let frame = try generator.copyCGImage(at: CMTime(seconds: time, preferredTimescale: 600), actualTime: nil)
            let image = CIImage(cgImage: frame)
            var pixel = [UInt8](repeating: 0, count: 4)
            context.render(image, toBitmap: &pixel, rowBytes: 4,
                           bounds: CGRect(x: 320 * x, y: 240 * (1 - y), width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            XCTAssertGreaterThan(pixel[0], 180, "Camera must be at the recorded position at \(time)s")
            XCTAssertLessThan(pixel[2], 70)
            context.render(image, toBitmap: &pixel, rowBytes: 4,
                           bounds: CGRect(x: 10, y: 10, width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            XCTAssertGreaterThan(pixel[2], 180, "Screen background must remain visible")
        }
    }

    private func makeVideo(at url: URL, color: CIColor) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 240
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 320, kCVPixelBufferHeightKey as String: 240,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ])
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let context = CIContext()
        let image = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 320, height: 240))
        for index in 0..<90 {
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed { throw writer.error! }
                try await Task.sleep(nanoseconds: 1_000_000)
            }
            var buffer: CVPixelBuffer?
            XCTAssertEqual(CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer), kCVReturnSuccess)
            context.render(image, to: buffer!)
            XCTAssertTrue(adaptor.append(buffer!, withPresentationTime: CMTime(value: Int64(index), timescale: 30)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed)
    }
}
