import CoreImage
import XCTest
@testable import OpenRecorder

final class PiPLayoutTests: XCTestCase {
    func testShapesStayInsideCanvasAtEveryCorner() {
        for shape in RecorderSettings.PiPShape.allCases {
            for center in [CGPoint(x: -1, y: -1), CGPoint(x: 2, y: 2)] {
                var settings = RecorderSettings()
                settings.pipShape = shape
                settings.pipCenterX = center.x
                settings.pipCenterY = center.y
                settings.pipWidth = 10
                let canvas = CGSize(width: 1920, height: 1080)
                let rect = PiPLayout.rect(settings: settings, canvas: canvas)
                XCTAssertTrue(CGRect(origin: .zero, size: canvas).contains(rect))
                XCTAssertEqual(rect.width / rect.height, shape == .pill ? 16.0 / 9.0 : 1, accuracy: 0.001)
            }
        }
    }

    func testPreviewAndExportGeometryMatch() {
        var settings = RecorderSettings()
        settings.pipCenterX = 0.98
        settings.pipCenterY = 0.05
        for shape in RecorderSettings.PiPShape.allCases {
            settings.pipShape = shape
            let preview = PiPLayout.rect(settings: settings, canvas: CGSize(width: 480, height: 270))
            let output = PiPLayout.rect(settings: settings, canvas: CGSize(width: 1920, height: 1080))
            XCTAssertEqual(preview.minX * 4, output.minX, accuracy: 0.001)
            XCTAssertEqual(preview.minY * 4, output.minY, accuracy: 0.001)
            XCTAssertEqual(preview.width * 4, output.width, accuracy: 0.001)
            XCTAssertEqual(preview.height * 4, output.height, accuracy: 0.001)
        }
    }

    func testPiPCanShrinkToFivePercentOfDisplayWidth() {
        var settings = RecorderSettings()
        settings.pipWidth = 0.01
        settings.pipShape = .circle
        let rect = PiPLayout.rect(settings: settings, canvas: CGSize(width: 1470, height: 956))
        XCTAssertEqual(rect.width, 73.5, accuracy: 0.001)
        XCTAssertEqual(rect.height, 73.5, accuracy: 0.001)
    }

    func testMirrorSwapsAsymmetricPixelsAndCropsWithoutStretching() {
        let source = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 60, height: 60))
            .composited(over: CIImage(color: .blue).cropped(to: CGRect(x: 0, y: 0, width: 120, height: 60)))
        let bounds = CGRect(x: 10, y: 20, width: 60, height: 60)
        let normal = PiPLayout.cameraImage(source, in: bounds, mirrored: false)
        let mirrored = PiPLayout.cameraImage(source, in: bounds, mirrored: true)
        XCTAssertEqual(normal.extent, bounds)
        XCTAssertEqual(mirrored.extent, bounds)
        let context = CIContext()
        func pixel(_ image: CIImage, x: CGFloat) -> [UInt8] {
            var data = [UInt8](repeating: 0, count: 4)
            context.render(image, toBitmap: &data, rowBytes: 4,
                           bounds: CGRect(x: x, y: 35, width: 1, height: 1), format: .RGBA8,
                           colorSpace: CGColorSpaceCreateDeviceRGB())
            return data
        }
        XCTAssertGreaterThan(pixel(normal, x: 15)[0], 240)
        XCTAssertGreaterThan(pixel(mirrored, x: 15)[2], 240)
        XCTAssertGreaterThan(pixel(normal, x: 65)[2], 240)
        XCTAssertGreaterThan(pixel(mirrored, x: 65)[0], 240)
    }

    func testMirrorSurvivesSettingsRoundTrip() throws {
        var settings = RecorderSettings()
        settings.pipMirrored = true
        settings.pipShape = .pill
        XCTAssertEqual(try JSONDecoder().decode(RecorderSettings.self, from: JSONEncoder().encode(settings)), settings)
    }

    func testLiveMovementHoldsUntilDragStartsAndThenFollowsPath() {
        let frames = [
            PiPPositionKeyframe(time: 0, centerX: 0.2, centerY: 0.3),
            PiPPositionKeyframe(time: 5, centerX: 0.2, centerY: 0.3),
            PiPPositionKeyframe(time: 6, centerX: 0.8, centerY: 0.7)
        ]
        func center(_ time: Double) -> CGPoint {
            PiPLayout.center(at: time, initialX: 0.2, initialY: 0.3, keyframes: frames)
        }
        XCTAssertEqual(center(0).x, 0.2, accuracy: 0.001)
        XCTAssertEqual(center(4).x, 0.2, accuracy: 0.001)
        XCTAssertEqual(center(5.5).x, 0.5, accuracy: 0.001)
        XCTAssertEqual(center(5.5).y, 0.5, accuracy: 0.001)
        XCTAssertEqual(center(10).x, 0.8, accuracy: 0.001)
        XCTAssertEqual(center(10).y, 0.7, accuracy: 0.001)
    }

    func testMovementBeforeFirstVideoFrameUsesLatestPositionAtZero() {
        let frames = [
            PiPPositionKeyframe(time: 0, centerX: 0.2, centerY: 0.3),
            PiPPositionKeyframe(time: 0.1, centerX: 0.4, centerY: 0.3),
            PiPPositionKeyframe(time: 1, centerX: 0.8, centerY: 0.7)
        ]
        let aligned = PiPLayout.align(frames, firstFrameOffset: 0.2)
        XCTAssertEqual(aligned.count, 2)
        XCTAssertEqual(aligned[0].time, 0)
        XCTAssertEqual(aligned[0].centerX, 0.4)
        XCTAssertEqual(aligned[1].time, 0.8, accuracy: 0.001)
    }
}
