import AppKit
import ScreenCaptureKit

enum CaptureGeometry {
    static func region(_ requested: CGRect, in size: CGSize) -> CGRect {
        let width = min(size.width, max(32, requested.width))
        let height = min(size.height, max(32, requested.height))
        return CGRect(x: min(max(0, requested.minX), size.width - width),
                      y: min(max(0, requested.minY), size.height - height), width: width, height: height)
    }

    static func outputSize(source: CGSize, limit: CGSize) -> CGSize {
        let scale = min(limit.width / max(1, source.width), limit.height / max(1, source.height))
        return CGSize(width: max(2, floor(source.width * scale / 2) * 2),
                      height: max(2, floor(source.height * scale / 2) * 2))
    }
}

struct CaptureTarget {
    let filter: SCContentFilter
    let sourceRect: CGRect?
    let sourceSize: CGSize

    init(settings: RecorderSettings, display: SCDisplay, content: SCShareableContent, includeAnnotations: Bool = false) throws {
        if settings.captureMode == .window {
            guard let window = content.windows.first(where: { $0.windowID == settings.captureWindowID }) else {
                throw TargetError.windowUnavailable
            }
            filter = SCContentFilter(desktopIndependentWindow: window)
            sourceSize = window.frame.size
            sourceRect = nil
        } else {
            let ownApps = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
            let annotations = includeAnnotations ? content.windows.filter {
                $0.owningApplication?.bundleIdentifier == Bundle.main.bundleIdentifier && $0.title == "录制画板"
            } : []
            filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: annotations)
            if settings.captureMode == .region {
                let rect = CaptureGeometry.region(settings.captureRegion, in: display.frame.size)
                sourceRect = rect
                sourceSize = rect.size
            } else {
                sourceRect = nil
                sourceSize = display.frame.size
            }
        }
    }

    func configure(_ configuration: SCStreamConfiguration, limit: CGSize) {
        let size = CaptureGeometry.outputSize(source: sourceSize, limit: limit)
        configuration.width = Int(size.width)
        configuration.height = Int(size.height)
        if let sourceRect { configuration.sourceRect = sourceRect }
    }

    enum TargetError: LocalizedError {
        case windowUnavailable
        var errorDescription: String? { "所选窗口已关闭或不可录制，请刷新列表并重新选择窗口。" }
    }
}
