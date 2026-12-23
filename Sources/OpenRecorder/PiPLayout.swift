import CoreGraphics
import CoreImage

enum PiPLayout {
    static func align(_ keyframes: [PiPPositionKeyframe], firstFrameOffset: TimeInterval) -> [PiPPositionKeyframe] {
        var result: [PiPPositionKeyframe] = []
        for frame in keyframes {
            let aligned = PiPPositionKeyframe(time: max(0, frame.time - firstFrameOffset),
                                              centerX: frame.centerX, centerY: frame.centerY)
            if result.last?.time == aligned.time {
                result[result.count - 1] = aligned
            } else {
                result.append(aligned)
            }
        }
        return result
    }

    static func rect(settings: RecorderSettings, canvas: CGSize) -> CGRect {
        let aspect: CGFloat = settings.pipShape == .pill ? 16.0 / 9.0 : 1
        let width = min(canvas.width * min(0.60, max(0.05, settings.pipWidth)), canvas.height * 0.8 * aspect)
        let height = width / aspect
        return CGRect(x: min(canvas.width - width, max(0, canvas.width * settings.pipCenterX - width / 2)),
                      y: min(canvas.height - height, max(0, canvas.height * settings.pipCenterY - height / 2)),
                      width: width, height: height)
    }

    static func cameraImage(_ image: CIImage, in rect: CGRect, mirrored: Bool) -> CIImage {
        let scale = max(rect.width / image.extent.width, rect.height / image.extent.height)
        let fitted = image.transformed(by: CGAffineTransform(translationX: -image.extent.midX, y: -image.extent.midY))
            .transformed(by: CGAffineTransform(scaleX: mirrored ? -scale : scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: rect.midX, y: rect.midY))
        return fitted.cropped(to: rect)
    }

    static func center(at time: TimeInterval, initialX: Double, initialY: Double,
                       keyframes: [PiPPositionKeyframe]) -> CGPoint {
        guard !keyframes.isEmpty else { return CGPoint(x: initialX, y: initialY) }
        // Keyframes are ordered when recorded; binary search avoids per-frame sorting.
        var low = 0
        var high = keyframes.count
        while low < high {
            let middle = (low + high) / 2
            if keyframes[middle].time < time { low = middle + 1 } else { high = middle }
        }
        guard low < keyframes.count else {
            let last = keyframes[keyframes.count - 1]
            return CGPoint(x: last.centerX, y: last.centerY)
        }
        let next = keyframes[low]
        let previous = low > 0 ? keyframes[low - 1] : PiPPositionKeyframe(time: 0, centerX: initialX, centerY: initialY)
        let span = next.time - previous.time
        guard span > 0 else { return CGPoint(x: next.centerX, y: next.centerY) }
        let progress = min(1, max(0, (time - previous.time) / span))
        return CGPoint(x: previous.centerX + (next.centerX - previous.centerX) * progress,
                       y: previous.centerY + (next.centerY - previous.centerY) * progress)
    }
}

struct PiPPositionKeyframe: Codable, Equatable {
    let time: TimeInterval
    let centerX: Double
    let centerY: Double
}
