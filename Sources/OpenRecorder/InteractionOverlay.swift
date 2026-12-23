import AppKit
import Foundation

@MainActor
final class InteractionOverlay {
    private var clickMonitor: Any?
    private var keyMonitor: Any?
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    func start(showClicks: Bool, showKeystrokes: Bool) {
        stop()
        if showClicks {
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                let location = NSEvent.mouseLocation
                Task { @MainActor [weak self] in self?.show(text: event.type == .rightMouseDown ? "Right click" : "Click", at: location, color: .systemBlue) }
            }
        }
        if showKeystrokes {
            keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let text = event.charactersIgnoringModifiers?.uppercased() ?? "Key"
                let location = NSEvent.mouseLocation
                Task { @MainActor [weak self] in self?.show(text: text, at: location, color: .systemOrange) }
            }
        }
    }

    func stop() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        clickMonitor = nil
        keyMonitor = nil
        hideWork?.cancel()
        panel?.orderOut(nil)
        panel = nil
    }

    private func show(text: String, at point: NSPoint, color: NSColor) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        let size = NSSize(width: max(76, CGFloat(text.count * 10 + 30)), height: 38)
        panel.setContentSize(size)
        panel.setFrameOrigin(NSPoint(x: point.x - size.width / 2, y: point.y + 18))
        if let label = panel.contentView as? NSTextField {
            label.stringValue = text
            label.textColor = color
        }
        panel.orderFrontRegardless()
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak panel] in
            Task { @MainActor in panel?.orderOut(nil) }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: work)
    }

    private func makePanel() -> NSPanel {
        let label = NSTextField(labelWithString: "Click")
        label.alignment = .center
        label.font = .systemFont(ofSize: 14, weight: .bold)
        label.textColor = .systemBlue
        label.wantsLayer = true
        label.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
        label.layer?.cornerRadius = 19
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 90, height: 38), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .screenSaver
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = label
        return panel
    }
}
