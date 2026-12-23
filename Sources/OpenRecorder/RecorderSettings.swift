import Foundation

struct RecorderSettings: Codable, Equatable {
    enum CaptureMode: String, CaseIterable, Codable, Identifiable {
        case fullScreen
        case region
        case window

        var id: String { rawValue }
        var title: String {
            switch self {
            case .fullScreen: return "全屏录制"
            case .region: return "区域录制"
            case .window: return "窗口录制"
            }
        }
    }

    enum Preset: String, CaseIterable, Codable, Identifiable {
        case sd30 = "标清 · 1280×720 · 30 fps"
        case hd30 = "高清 · 1920×1080 · 30 fps"
        case hd60 = "高清 · 1920×1080 · 60 fps"
        case original30 = "原画 · 跟随屏幕 · 30 fps"
        case original60 = "原画 · 跟随屏幕 · 60 fps"
        case uhd30 = "原画 · 3840×2160 · 30 fps"

        var id: String { rawValue }

        var size: (width: Int, height: Int) {
            switch self {
            case .sd30: return (1280, 720)
            case .hd30, .hd60: return (1920, 1080)
            case .original30, .original60: return (Int.max, Int.max)
            case .uhd30: return (3840, 2160)
            }
        }

        var frameRate: Int {
            rawValue.contains("60 fps") ? 60 : 30
        }

        var isOriginal: Bool {
            self == .original30 || self == .original60
        }

        var bitrate: Int {
            switch self {
            case .sd30: return 6_000_000
            case .hd30: return 12_000_000
            case .hd60: return 20_000_000
            case .original30: return 24_000_000
            case .original60: return 36_000_000
            case .uhd30: return 32_000_000
            }
        }
    }

    enum CameraResolution: String, CaseIterable, Codable, Identifiable {
        case standard = "标清 · 640×480"
        case hd720 = "高清 · 1280×720"
        case hd1080 = "高清 · 1920×1080"
        case original = "原画 · 摄像头原生"

        var id: String { rawValue }

        var size: (width: Int, height: Int)? {
            switch self {
            case .standard: return (640, 480)
            case .hd720: return (1280, 720)
            case .hd1080: return (1920, 1080)
            case .original: return nil
            }
        }
    }

    enum CameraFrameRate: String, CaseIterable, Codable, Identifiable {
        case follow = "跟随录制"
        case fps30 = "30 fps"
        case fps60 = "60 fps"

        var id: String { rawValue }

        func resolved(for preset: Preset) -> Int {
            switch self {
            case .follow: return preset.frameRate
            case .fps30: return 30
            case .fps60: return 60
            }
        }
    }

    enum PiPShape: String, CaseIterable, Codable, Identifiable {
        case circle
        case roundedRectangle
        case pill

        var id: String { rawValue }

        var title: String {
            switch self {
            case .circle: return "圆形"
            case .roundedRectangle: return "方形"
            case .pill: return "长条"
            }
        }
    }

    enum AudioCaptureMode: String, CaseIterable, Codable, Identifiable {
        case none
        case system
        case microphone
        case systemAndMicrophone

        var id: String { rawValue }

        var title: String {
            switch self {
            case .none: return "不录声音"
            case .system: return "系统声音"
            case .microphone: return "麦克风"
            case .systemAndMicrophone: return "系统声音 + 麦克风"
            }
        }

        var detail: String {
            switch self {
            case .none: return "只保存画面"
            case .system: return "包含 Mac 当前播放的声音（耳机和扬声器输出均属于系统声音）"
            case .microphone: return "录制选定的麦克风输入"
            case .systemAndMicrophone: return "同时保存系统回放和麦克风，便于讲解和教程录制"
            }
        }
    }

    var preset: Preset = .hd30
    var cameraResolution: CameraResolution = .hd1080
    var cameraFrameRate: CameraFrameRate = .follow
    var captureMode: CaptureMode = .fullScreen
    /// Display-local coordinates used by ScreenCaptureKit's sourceRect.
    var captureRegion = CGRect(x: 0, y: 0, width: 1, height: 1)
    var captureWindowID: UInt32?
    var captureWindowTitle = ""
    var showCursor = true
    var captureSystemAudio = true
    var captureMicrophone = false
    var microphoneDeviceID: String?
    // Older settings have no preference and use AEC on the default input.
    var echoCancellationEnabled: Bool?
    var captureCamera = false
    var showClickEffects = false
    var showKeystrokes = false
    var showAnnotationCanvas = false
    var countdownSeconds = 0
    var scheduledDurationSeconds = 0
    var outputDirectory: URL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop", isDirectory: true)
    var pipShape: PiPShape = .roundedRectangle
    /// Position and size are normalized to the preview/output canvas. Position uses a top-left origin.
    var pipCenterX = 0.82
    var pipCenterY = 0.80
    var pipWidth = 0.28
    var pipHeight = 0.22
    var pipMirrored = false

    enum MicrophoneSource {
        case off, voiceProcessing, screenCaptureKit
    }

    var microphoneSource: MicrophoneSource {
        guard captureMicrophone else { return .off }
        if microphoneDeviceID == nil, echoCancellationEnabled ?? true { return .voiceProcessing }
        return .screenCaptureKit
    }

    var audioCaptureMode: AudioCaptureMode {
        get {
            switch (captureSystemAudio, captureMicrophone) {
            case (false, false): return .none
            case (true, false): return .system
            case (false, true): return .microphone
            case (true, true): return .systemAndMicrophone
            }
        }
        set {
            captureSystemAudio = newValue == .system || newValue == .systemAndMicrophone
            captureMicrophone = newValue == .microphone || newValue == .systemAndMicrophone
        }
    }
}
