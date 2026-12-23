import AppKit
import Foundation

@MainActor
final class AnnotationOverlay {
    private var panel: NSPanel?

    func start(screen: NSScreen? = NSScreen.main) {
        stop()
        guard let screen else { return }
        let canvas = DrawingCanvas(frame: NSRect(origin: .zero, size: screen.frame.size))
        let toolbar = AnnotationToolbar(canvas: canvas)
        let container = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        container.addSubview(canvas)
        container.addSubview(toolbar)
        canvas.frame = container.bounds
        canvas.autoresizingMask = [.width, .height]
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: container.topAnchor, constant: 18),
            toolbar.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: 34),
            toolbar.widthAnchor.constraint(equalToConstant: 260)
        ])
        let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "录制画板"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = container
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
    }

    func stop() {
        panel?.orderOut(nil)
        panel = nil
    }
}

private final class DrawingCanvas: NSView {
    private var paths: [NSBezierPath] = []
    private var activePath: NSBezierPath?
    var strokeColor: NSColor = .systemRed
    var strokeWidth: CGFloat = 5

    func clear() {
        paths.removeAll()
        activePath = nil
        needsDisplay = true
    }

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        let path = NSBezierPath()
        path.lineWidth = strokeWidth
        path.lineCapStyle = .round
        path.move(to: convert(event.locationInWindow, from: nil))
        activePath = path
        paths.append(path)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        activePath?.line(to: convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        activePath = nil
    }

    override func draw(_ dirtyRect: NSRect) {
        strokeColor.setStroke()
        for path in paths { path.stroke() }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { window?.orderOut(nil) }
    }
}

private final class AnnotationToolbar: NSView {
    private weak var canvas: DrawingCanvas?

    init(canvas: DrawingCanvas) {
        self.canvas = canvas
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.75).cgColor
        layer?.cornerRadius = 10
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        ])
        for (title, color) in [("Red", NSColor.systemRed), ("Yellow", NSColor.systemYellow), ("Blue", NSColor.systemBlue)] {
            let button = NSButton(title: title, target: self, action: #selector(selectColor(_:)))
            button.bezelStyle = .texturedRounded
            button.contentTintColor = color
            stack.addArrangedSubview(button)
        }
        let clear = NSButton(title: "Clear", target: self, action: #selector(clearCanvas))
        clear.bezelStyle = .texturedRounded
        stack.addArrangedSubview(clear)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func selectColor(_ sender: NSButton) {
        switch sender.title {
        case "Yellow": canvas?.strokeColor = .systemYellow
        case "Blue": canvas?.strokeColor = .systemBlue
        default: canvas?.strokeColor = .systemRed
        }
    }

    @objc private func clearCanvas() { canvas?.clear() }
}
