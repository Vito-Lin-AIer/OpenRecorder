import AVFoundation
import Foundation

enum VideoEditor {
    static func trim(sourceURL: URL, start: Double, tail: Double, outputURL: URL) async throws {
        let asset = AVURLAsset(url: sourceURL)
        let duration = asset.duration.seconds
        let startTime = max(0, start)
        let endTime = min(duration, duration - max(0, tail))
        guard duration > 0, endTime > startTime else { throw EditorError.invalidRange }

        try? FileManager.default.removeItem(at: outputURL)
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw EditorError.exportUnavailable
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .mov
        exporter.timeRange = CMTimeRange(start: CMTime(seconds: startTime, preferredTimescale: 600),
                                         end: CMTime(seconds: endTime, preferredTimescale: 600))
        try await export(exporter)
    }

    static func concatenate(urls: [URL], outputURL: URL) async throws {
        guard urls.count >= 2 else { throw EditorError.needTwoVideos }
        let composition = AVMutableComposition()
        var cursor = CMTime.zero
        for url in urls {
            let asset = AVURLAsset(url: url)
            let duration = asset.duration
            if let sourceVideo = asset.tracks(withMediaType: .video).first,
               let targetVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
                try targetVideo.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: sourceVideo, at: cursor)
            }
            if let sourceAudio = asset.tracks(withMediaType: .audio).first,
               let targetAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                try targetAudio.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: sourceAudio, at: cursor)
            }
            cursor = CMTimeAdd(cursor, duration)
        }
        try? FileManager.default.removeItem(at: outputURL)
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw EditorError.exportUnavailable
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .mov
        try await export(exporter)
    }

    private static func export(_ exporter: AVAssetExportSession) async throws {
        try await withCheckedThrowingContinuation { continuation in
            exporter.exportAsynchronously {
                switch exporter.status {
                case .completed: continuation.resume()
                case .failed: continuation.resume(throwing: exporter.error ?? EditorError.exportFailed)
                case .cancelled: continuation.resume(throwing: EditorError.exportCancelled)
                default: continuation.resume(throwing: EditorError.exportFailed)
                }
            }
        }
    }

    enum EditorError: LocalizedError {
        case invalidRange
        case needTwoVideos
        case exportUnavailable
        case exportFailed
        case exportCancelled

        var errorDescription: String? {
            switch self {
            case .invalidRange: return "The trim range is invalid."
            case .needTwoVideos: return "Select at least two videos to join."
            case .exportUnavailable: return "The video exporter is unavailable."
            case .exportFailed: return "Video export failed."
            case .exportCancelled: return "Video export was cancelled."
            }
        }
    }
}
