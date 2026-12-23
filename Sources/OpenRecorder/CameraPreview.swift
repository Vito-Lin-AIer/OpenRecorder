import AVFoundation
import SwiftUI

final class PreviewSession: @unchecked Sendable {
    let session = AVCaptureSession()
    let queue = DispatchQueue(label: "org.openrecorder.camera-preview")
    func start() { queue.async { if !self.session.isRunning { self.session.startRunning() } } }
    func stop() { queue.async { if self.session.isRunning { self.session.stopRunning() } } }
    func configure<T>(_ body: () throws -> T) rethrows -> T { try queue.sync(execute: body) }
    func ensureRunning() { queue.sync { if !session.isRunning { session.startRunning() } } }
}

@MainActor
final class CameraPreviewController: ObservableObject {
    private let capture = PreviewSession()
    var captureSession: AVCaptureSession { capture.session }
    var captureSessionQueue: DispatchQueue { capture.queue }
    private var configured = false
    @Published private(set) var deviceName = "摄像头"
    @Published private(set) var errorMessage: String?

    func start() async {
        guard !configured else { capture.start(); return }
        guard await AVCaptureDevice.requestAccess(for: .video), let device = AVCaptureDevice.default(for: .video) else {
            errorMessage = "无法使用摄像头，请检查摄像头权限和设备连接。"
            return
        }
        do {
            try capture.configure {
                capture.session.beginConfiguration()
                defer { capture.session.commitConfiguration() }
                if capture.session.canSetSessionPreset(.high) {
                    capture.session.sessionPreset = .high
                }
                let input = try AVCaptureDeviceInput(device: device)
                guard capture.session.canAddInput(input) else {
                    throw CameraError.noCamera
                }
                capture.session.addInput(input)
            }
            // The preview layer renders directly from the capture session, so no
            // per-frame pixel conversion or main-thread image publishing is needed.
            capture.session.commitConfiguration()
            configured = true
            deviceName = device.localizedName
            errorMessage = nil
            capture.start()
        } catch { errorMessage = error.localizedDescription }
    }
    func stop() { capture.stop() }
}

struct CameraPreviewView: NSViewRepresentable {
    let session: AVCaptureSession
    var mirrored: Bool
    init(controller: CameraPreviewController, mirrored: Bool = false) {
        session = controller.captureSession
        self.mirrored = mirrored
    }
    func makeNSView(context: Context) -> CameraImageView { CameraImageView() }
    func updateNSView(_ view: CameraImageView, context: Context) {
        view.previewLayer.session = session
        if let connection = view.previewLayer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrored
        }
    }
}

final class CameraImageView: NSView {
    let previewLayer = AVCaptureVideoPreviewLayer()
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        previewLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(previewLayer)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        CATransaction.commit()
    }
}
