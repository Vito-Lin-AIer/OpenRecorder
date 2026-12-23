import XCTest
@testable import OpenRecorder

final class CaptureSettingsTests: XCTestCase {
    func testRegionStaysInsideLogicalDisplayBounds() {
        let rect = CaptureGeometry.region(CGRect(x: 1400, y: -30, width: 800, height: 500), in: CGSize(width: 1512, height: 982))
        XCTAssertEqual(rect, CGRect(x: 712, y: 0, width: 800, height: 500))
        let oversized = CaptureGeometry.region(CGRect(x: -100, y: 10, width: 3024, height: 1964), in: CGSize(width: 1512, height: 982))
        XCTAssertEqual(oversized, CGRect(x: 0, y: 0, width: 1512, height: 982))
    }

    func testPortraitWindowPreservesAspectAndEncoderAlignment() {
        let size = CaptureGeometry.outputSize(source: CGSize(width: 601, height: 901), limit: CGSize(width: 1920, height: 1080))
        XCTAssertEqual(size.height, 1080)
        XCTAssertLessThanOrEqual(size.width, 1920)
        XCTAssertEqual(Int(size.width) % 2, 0)
        XCTAssertEqual(size.width / size.height, 601.0 / 901.0, accuracy: 0.002)
    }

    func testRegionAndShortcutRoundTrip() throws {
        var settings = RecorderSettings()
        settings.captureMode = .region
        settings.captureRegion = CGRect(x: 130, y: 260, width: 640, height: 480)
        XCTAssertEqual(try JSONDecoder().decode(RecorderSettings.self, from: JSONEncoder().encode(settings)), settings)
        let shortcuts = RecorderShortcut.defaults()
        XCTAssertEqual(try JSONDecoder().decode([String: RecorderShortcut].self, from: JSONEncoder().encode(shortcuts)), shortcuts)
        XCTAssertFalse(RecorderShortcut.hasDuplicates(shortcuts))
    }

    func testDisabledShortcutDoesNotConflict() {
        var shortcuts = RecorderShortcut.defaults()
        shortcuts[RecorderAction.pause.rawValue] = shortcuts[RecorderAction.recording.rawValue]
        XCTAssertTrue(RecorderShortcut.hasDuplicates(shortcuts))
        shortcuts[RecorderAction.pause.rawValue]?.enabled = false
        XCTAssertFalse(RecorderShortcut.hasDuplicates(shortcuts))
    }
}
