import AVFoundation
import ApplicationServices
import AppKit
import CoreGraphics
import ScreenCaptureKit
import SwiftUI

@MainActor
final class PermissionCenter: ObservableObject {
    enum Permission: String, CaseIterable, Identifiable {
        case screenRecording
        case microphone
        case camera
        case accessibility

        var id: String { rawValue }

        var title: String {
            switch self {
            case .screenRecording: return "屏幕录制"
            case .microphone: return "麦克风"
            case .camera: return "摄像头"
            case .accessibility: return "辅助功能"
            }
        }

    }

    @Published private(set) var screenRecording = false
    @Published private(set) var microphone = false
    @Published private(set) var camera = false
    @Published private(set) var accessibility = false

    var hasMissingPermissions: Bool { !screenRecording || !microphone || !camera || !accessibility }

    func isEnabled(_ permission: Permission) -> Bool {
        switch permission {
        case .screenRecording: return screenRecording
        case .microphone: return microphone
        case .camera: return camera
        case .accessibility: return accessibility
        }
    }

    func refresh() {
        screenRecording = CGPreflightScreenCaptureAccess()
        microphone = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        camera = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        accessibility = AXIsProcessTrusted()
    }

    /// CGPreflight can stay true after a bundle has been rebuilt. A real
    /// ScreenCaptureKit query is the reliable check for the current signed
    /// executable and avoids showing a green permission badge when capture is
    /// still rejected by TCC.
    func refreshScreenRecording() async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            screenRecording = !content.displays.isEmpty
        } catch {
            screenRecording = false
        }
    }

    func requestMicrophone() async { _ = await AVCaptureDevice.requestAccess(for: .audio); refresh() }
    func requestCamera() async { _ = await AVCaptureDevice.requestAccess(for: .video); refresh() }

    func request(_ permission: Permission) async {
        switch permission {
        case .screenRecording:
            // This call is what registers a freshly rebuilt bundle with TCC.
            // Opening System Settings alone cannot add an app that was deleted.
            if !CGPreflightScreenCaptureAccess() {
                _ = CGRequestScreenCaptureAccess()
                try? await Task.sleep(nanoseconds: 350_000_000)
            }
            if !CGPreflightScreenCaptureAccess() { openPrivacySettings(for: permission) }
        case .microphone:
            if AVCaptureDevice.authorizationStatus(for: .audio) == .denied {
                openPrivacySettings(for: permission)
            } else {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
            }
        case .camera:
            if AVCaptureDevice.authorizationStatus(for: .video) == .denied {
                openPrivacySettings(for: permission)
            } else {
                _ = await AVCaptureDevice.requestAccess(for: .video)
            }
        case .accessibility:
            // Keep the key local instead of touching the imported mutable C global,
            // which is rejected by Swift 6's strict concurrency checks.
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        refresh()
        await refreshScreenRecording()
    }

    func openPrivacySettings(for permission: Permission? = nil) {
        let suffix: String
        switch permission {
        case .screenRecording: suffix = "Privacy_ScreenCapture"
        case .microphone: suffix = "Privacy_Microphone"
        case .camera: suffix = "Privacy_Camera"
        case .accessibility: suffix = "Privacy_Accessibility"
        case nil: suffix = "Privacy_ScreenCapture"
        }

        // Ventura and later use the Privacy & Security extension. Keep the
        // older URL as a fallback for Monterey and machines with custom UI.
        let modern = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(suffix)")!
        if NSWorkspace.shared.open(modern) { return }
        let legacy = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(suffix)")!
        _ = NSWorkspace.shared.open(legacy)
    }
}

struct PermissionBanner: View {
    @ObservedObject var permissions: PermissionCenter

    var body: some View {
        if permissions.hasMissingPermissions {
            VStack(alignment: .leading, spacing: 8) {
                Label(permissions.screenRecording ? "可选功能权限" : "录制前需要开启屏幕权限", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                Text(permissions.screenRecording ? "屏幕录制已可用。麦克风、摄像头按需开启；辅助功能用于按键提示，不影响基本录制。" : "点击屏幕录制按钮开启权限，返回后会自动刷新状态。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(PermissionCenter.Permission.allCases) { item in
                        let enabled = permissions.isEnabled(item)
                        Button {
                            Task {
                                await permissions.request(item)
                            }
                        } label: {
                            Label(item.title, systemImage: enabled ? "checkmark.circle.fill" : "gearshape")
                                .font(.caption)
                                .foregroundStyle(enabled ? .green : .primary)
                        }
                        .buttonStyle(.bordered)
                        .disabled(enabled)
                    }
                    Spacer(minLength: 4)
                }
            }
            .padding(12)
            .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 28)
            .padding(.top, 12)
        }
    }

}
