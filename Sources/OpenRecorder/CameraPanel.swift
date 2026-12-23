import AppKit
import SwiftUI

private final class CameraPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    var dragging = false
    var targetScreenFrame = CGRect.zero
}

struct CameraPanelBridge: NSViewRepresentable {
    let controller: CameraPreviewController
    @Binding var settings: RecorderSettings
    let recorder: ScreenRecorder
    let editable: Bool
    let movable: Bool
    let screen: NSScreen?
    let captureFrame: CGRect

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.update(controller: controller, settings: $settings, recorder: recorder,
                                   editable: editable, movable: movable, screen: screen, captureFrame: captureFrame)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.panel?.orderOut(nil)
    }

    @MainActor final class Coordinator: NSObject, NSWindowDelegate {
        var panel: NSPanel?
        private var binding: Binding<RecorderSettings>?
        private var screenFrame = CGRect.zero
        private var syncingFrame = false
        private var editable = true
        private var movable = true

        func update(controller: CameraPreviewController, settings: Binding<RecorderSettings>, recorder: ScreenRecorder,
                    editable: Bool, movable: Bool, screen: NSScreen?, captureFrame: CGRect) {
            binding = settings
            self.editable = editable
            self.movable = movable
            guard settings.wrappedValue.captureCamera, let screen else { panel?.orderOut(nil); return }
            screenFrame = captureFrame.isEmpty ? screen.frame : captureFrame
            if panel == nil {
                let window = CameraPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
                window.level = .floating
                window.backgroundColor = .clear
                window.isOpaque = false
                window.hasShadow = true
                window.isReleasedWhenClosed = false
                window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                window.delegate = self
                window.title = "摄像头画中画"
                panel = window
            }
            guard let panel else { return }
            (panel as? CameraPanel)?.targetScreenFrame = screenFrame
            let rect = PiPLayout.rect(settings: settings.wrappedValue, canvas: screenFrame.size)
            let width = max(64, rect.width)
            let height = rect.height + 28
            let panelWidth = max(148, width)
            let desired = CGRect(x: screenFrame.minX + rect.midX - panelWidth / 2,
                                 y: screenFrame.maxY - rect.midY - rect.height / 2,
                                 width: panelWidth, height: height)
            let frame = CGRect(x: min(screenFrame.maxX - panelWidth, max(screenFrame.minX, desired.minX)),
                               y: min(screenFrame.maxY - height, max(screenFrame.minY, desired.minY)),
                               width: panelWidth, height: height)
            // Reuse the hosting view so a drag keeps its original gesture state.
            let root = CameraPanelContent(controller: controller, settings: settings,
                                          recorder: recorder, editable: editable, movable: movable,
                                          cameraSize: rect.size, screenFrame: screenFrame)
            if let host = panel.contentView as? NSHostingView<CameraPanelContent> { host.rootView = root }
            else { panel.contentView = NSHostingView(rootView: root) }
            syncingFrame = true
            if (panel as? CameraPanel)?.dragging != true { panel.setFrame(frame, display: true) }
            panel.isMovableByWindowBackground = false
            syncingFrame = false
            if !panel.isVisible { panel.makeKeyAndOrderFront(nil) }
        }

        func windowDidMove(_ notification: Notification) {
            // Position is committed once, when the title-bar drag ends.
        }
    }
}

private struct CameraPanelContent: View {
    @ObservedObject var controller: CameraPreviewController
    @Binding var settings: RecorderSettings
    let recorder: ScreenRecorder
    let editable: Bool
    let movable: Bool
    let cameraSize: CGSize
    let screenFrame: CGRect
    @State private var resizeWidth: Double?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                CameraOptionsButton(settings: $settings, editable: editable)
                    .frame(width: 32, height: 24)
                Text(controller.deviceName).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onHover { hovering in (hovering && movable ? NSCursor.openHand : NSCursor.arrow).set() }
                    .overlay {
                        if movable {
                            CameraPanelDragHandle(screenFrame: screenFrame,
                                onDragBegan: {
                                    recorder.recordPiPPosition(centerX: settings.pipCenterX, centerY: settings.pipCenterY)
                                },
                                onDragged: { frame in recordPosition(from: frame, commit: false) },
                                onDragEnded: { frame in recordPosition(from: frame, commit: true) })
                        }
                    }
            }.foregroundStyle(.white).padding(.horizontal, 10).frame(height: 28)
                .background(Color(red: 0.19, green: 0.19, blue: 0.23))
            ZStack(alignment: .bottom) {
                CameraPreviewView(controller: controller, mirrored: settings.pipMirrored)
                    .frame(width: cameraSize.width, height: cameraSize.height)
                    .clipShape(PiPMask(kind: settings.pipShape))
                if let error = controller.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.white).padding(12)
                }
                if !editable {
                    Label(movable ? "拖动标题栏移动" : "录制中 · 外观已锁定", systemImage: movable ? "hand.draw" : "lock.fill")
                        .font(.system(size: 10)).foregroundStyle(.white)
                        .padding(7).background(.black.opacity(0.7), in: Capsule()).padding(.bottom, 10)
                }
            }.frame(width: max(148, cameraSize.width), height: cameraSize.height)
                .overlay(alignment: .bottomTrailing) {
                    if editable {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 15, weight: .bold)).foregroundStyle(Color(red: 1, green: 0.35, blue: 0.32))
                            .padding(6).background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white, lineWidth: 1))
                            .padding(4).contentShape(Rectangle())
                            .accessibilityLabel("拖动调整画中画窗口大小")
                            .gesture(DragGesture(coordinateSpace: .global).onChanged { value in
                                if resizeWidth == nil { resizeWidth = settings.pipWidth }
                                settings.pipWidth = min(0.60, max(0.05, (resizeWidth ?? settings.pipWidth) + value.translation.width / screenFrame.width))
                            }.onEnded { _ in resizeWidth = nil })
                    }
                }
        }.frame(width: max(148, cameraSize.width), height: cameraSize.height + 28)
            .background(Color(red: 0.13, green: 0.13, blue: 0.17))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(red: 1, green: 0.36, blue: 0.16), lineWidth: 2))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func recordPosition(from frame: CGRect, commit: Bool) {
        let centerX = min(1, max(0, (frame.midX - screenFrame.minX) / max(screenFrame.width, 1)))
        let cameraCenterY = frame.minY + (frame.height - 28) / 2
        let centerY = min(1, max(0, (screenFrame.maxY - cameraCenterY) / max(screenFrame.height, 1)))
        if commit {
            var updated = settings
            updated.pipCenterX = centerX
            updated.pipCenterY = centerY
            settings = updated
        }
        recorder.recordPiPPosition(centerX: centerX, centerY: centerY)
    }
}

private struct CameraPanelDragHandle: NSViewRepresentable {
    let screenFrame: CGRect
    let onDragBegan: () -> Void
    let onDragged: (CGRect) -> Void
    let onDragEnded: (CGRect) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> CameraPanelDragHandleView {
        let view = CameraPanelDragHandleView()
        context.coordinator.view = view
        return view
    }
    func updateNSView(_ view: CameraPanelDragHandleView, context: Context) {
        context.coordinator.screenFrame = screenFrame
        context.coordinator.onDragBegan = onDragBegan
        context.coordinator.onDragged = onDragged
        context.coordinator.onDragEnded = onDragEnded
        view.coordinator = context.coordinator
    }

    @MainActor final class Coordinator {
        weak var view: CameraPanelDragHandleView?
        var screenFrame = CGRect.zero
        var startFrame = CGRect.zero
        var startPointer = CGPoint.zero
        var onDragBegan: () -> Void = {}
        var onDragged: (CGRect) -> Void = { _ in }
        var onDragEnded: (CGRect) -> Void = { _ in }

        func begin(_ event: NSEvent) {
            guard let window = view?.window else { return }
            startFrame = window.frame
            startPointer = window.convertPoint(toScreen: event.locationInWindow)
            (window as? CameraPanel)?.dragging = true
            onDragBegan()
        }

        func move(_ event: NSEvent) {
            guard let window = view?.window else { return }
            let pointer = window.convertPoint(toScreen: event.locationInWindow)
            let frame = startFrame.offsetBy(dx: pointer.x - startPointer.x, dy: pointer.y - startPointer.y)
            let x = min(screenFrame.maxX - frame.width, max(screenFrame.minX, frame.minX))
            let y = min(screenFrame.maxY - frame.height, max(screenFrame.minY, frame.minY))
            window.setFrameOrigin(CGPoint(x: x, y: y))
            onDragged(window.frame)
        }

        func end(_ event: NSEvent) {
            move(event)
            guard let window = view?.window else { return }
            (window as? CameraPanel)?.dragging = false
            onDragEnded(window.frame)
        }
    }
}

@MainActor private final class CameraPanelDragHandleView: NSView {
    weak var coordinator: CameraPanelDragHandle.Coordinator?

    override func mouseDown(with event: NSEvent) { coordinator?.begin(event) }
    override func mouseDragged(with event: NSEvent) { coordinator?.move(event) }
    override func mouseUp(with event: NSEvent) { coordinator?.end(event) }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}

private struct CameraOptionsButton: NSViewRepresentable {
    @Binding var settings: RecorderSettings
    let editable: Bool
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: "⚙", target: context.coordinator, action: #selector(Coordinator.openMenu(_:)))
        button.bezelStyle = .regularSquare
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.backgroundColor = NSColor(calibratedRed: 0.8, green: 0.22, blue: 0.04, alpha: 1).cgColor
        button.layer?.cornerRadius = 5
        button.layer?.borderColor = NSColor.white.cgColor
        button.layer?.borderWidth = 1
        button.setAccessibilityLabel("画中画选项")
        return button
    }
    func updateNSView(_ view: NSButton, context: Context) {
        context.coordinator.settings = $settings
        view.isEnabled = editable
        view.attributedTitle = NSAttributedString(string: "⚙", attributes: [.font: NSFont.boldSystemFont(ofSize: 19), .foregroundColor: NSColor.white])
        view.alphaValue = editable ? 1 : 0.55
    }
    @MainActor final class Coordinator: NSObject {
        var settings: Binding<RecorderSettings>?
        @objc func openMenu(_ button: NSButton) {
            guard let settings else { return }
            let menu = NSMenu()
            let mirror = NSMenuItem(title: "水平镜像", action: #selector(toggleMirror), keyEquivalent: "")
            mirror.target = self
            mirror.state = settings.wrappedValue.pipMirrored ? .on : .off
            menu.addItem(mirror)
            menu.addItem(.separator())
            for (index, shape) in RecorderSettings.PiPShape.allCases.enumerated() {
                let item = NSMenuItem(title: shape.title, action: #selector(selectShape(_:)), keyEquivalent: "")
                item.tag = index
                item.target = self
                item.state = settings.wrappedValue.pipShape == shape ? .on : .off
                menu.addItem(item)
            }
            menu.addItem(.separator())
            let close = NSMenuItem(title: "关闭画中画", action: #selector(closeCamera), keyEquivalent: "")
            close.target = self
            menu.addItem(close)
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
        }
        @objc func toggleMirror() { settings?.wrappedValue.pipMirrored.toggle() }
        @objc func selectShape(_ item: NSMenuItem) { settings?.wrappedValue.pipShape = RecorderSettings.PiPShape.allCases[item.tag] }
        @objc func closeCamera() { settings?.wrappedValue.captureCamera = false }
    }
}
