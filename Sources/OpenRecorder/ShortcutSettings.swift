import AppKit
import Carbon
import SwiftUI

enum RecorderAction: String, CaseIterable, Codable, Identifiable {
    case recording, pause, mainWindow, camera, screenshot, annotation
    var id: String { rawValue }
    var title: String {
        switch self {
        case .recording: return "开始 / 停止录制"
        case .pause: return "暂停 / 恢复录制"
        case .mainWindow: return "显示主窗口"
        case .camera: return "打开 / 关闭摄像头"
        case .screenshot: return "一键截屏"
        case .annotation: return "显示 / 关闭画板"
        }
    }
    var defaultKey: UInt32 {
        switch self {
        case .recording: return UInt32(kVK_ANSI_R)
        case .pause: return UInt32(kVK_ANSI_P)
        case .mainWindow: return UInt32(kVK_ANSI_O)
        case .camera: return UInt32(kVK_ANSI_C)
        case .screenshot: return UInt32(kVK_ANSI_S)
        case .annotation: return UInt32(kVK_ANSI_D)
        }
    }
}

struct RecorderShortcut: Codable, Equatable {
    var key: UInt32
    var modifiers: UInt32
    var enabled = true
    static let keys: [(String, UInt32)] = [
        ("R", UInt32(kVK_ANSI_R)), ("P", UInt32(kVK_ANSI_P)), ("O", UInt32(kVK_ANSI_O)),
        ("C", UInt32(kVK_ANSI_C)), ("S", UInt32(kVK_ANSI_S)), ("D", UInt32(kVK_ANSI_D)),
        ("F6", UInt32(kVK_F6)), ("F7", UInt32(kVK_F7)), ("F8", UInt32(kVK_F8)),
        ("F9", UInt32(kVK_F9)), ("F10", UInt32(kVK_F10)), ("F11", UInt32(kVK_F11)), ("F12", UInt32(kVK_F12))
    ]
    static let modifierChoices: [(String, UInt32)] = [
        ("⌘ ⇧", UInt32(cmdKey | shiftKey)), ("⌃ ⌥", UInt32(controlKey | optionKey)),
        ("⌘ ⌥", UInt32(cmdKey | optionKey)), ("⌃ ⇧", UInt32(controlKey | shiftKey))
    ]
    var label: String {
        guard enabled else { return "已关闭" }
        return (Self.modifierChoices.first { $0.1 == modifiers }?.0 ?? "") + " " + (Self.keys.first { $0.1 == key }?.0 ?? "?")
    }
    static func defaults() -> [String: RecorderShortcut] {
        Dictionary(uniqueKeysWithValues: RecorderAction.allCases.map { ($0.rawValue, RecorderShortcut(key: $0.defaultKey, modifiers: UInt32(cmdKey | shiftKey))) })
    }
    static func hasDuplicates(_ values: [String: RecorderShortcut]) -> Bool {
        let enabled = values.values.filter(\.enabled)
        return Set(enabled.map { "\($0.key):\($0.modifiers)" }).count != enabled.count
    }
}

extension Notification.Name {
    static let recorderShortcut = Notification.Name("OpenRecorder.Shortcut")
}

@MainActor
final class ShortcutCenter: ObservableObject {
    static let shared = ShortcutCenter()
    @Published private(set) var bindings: [String: RecorderShortcut]
    @Published private(set) var errors: [String: String] = [:]
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private var localMonitor: Any?

    private init() {
        var loaded = RecorderShortcut.defaults()
        if let data = UserDefaults.standard.data(forKey: "RecorderShortcuts"),
           let saved = try? JSONDecoder().decode([String: RecorderShortcut].self, from: data) {
            loaded.merge(saved) { _, new in new }
        }
        bindings = loaded
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard result == noErr, identifier.signature == 0x4F524543,
                  RecorderAction.allCases.indices.contains(Int(identifier.id)) else { return OSStatus(eventNotHandledErr) }
            let action = RecorderAction.allCases[Int(identifier.id)]
            Task { @MainActor in NotificationCenter.default.post(name: .recorderShortcut, object: action) }
            return noErr
        }, 1, &spec, nil, &handler)
        register()
        // AppKit-directed key events (including accessibility tools) may bypass Carbon.
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, !event.isARepeat else { return event }
            var modifiers: UInt32 = 0
            if event.modifierFlags.contains(.command) { modifiers |= UInt32(cmdKey) }
            if event.modifierFlags.contains(.shift) { modifiers |= UInt32(shiftKey) }
            if event.modifierFlags.contains(.control) { modifiers |= UInt32(controlKey) }
            if event.modifierFlags.contains(.option) { modifiers |= UInt32(optionKey) }
            guard let action = RecorderAction.allCases.first(where: {
                let shortcut = self.binding(for: $0)
                return shortcut.enabled && shortcut.key == UInt32(event.keyCode) && shortcut.modifiers == modifiers && self.errors[$0.rawValue] == nil
            }) else { return event }
            NotificationCenter.default.post(name: .recorderShortcut, object: action)
            return nil
        }
    }

    func binding(for action: RecorderAction) -> RecorderShortcut { bindings[action.rawValue] ?? RecorderShortcut.defaults()[action.rawValue]! }
    func update(_ action: RecorderAction, _ value: RecorderShortcut) {
        bindings[action.rawValue] = value
        register()
        if let data = try? JSONEncoder().encode(bindings) { UserDefaults.standard.set(data, forKey: "RecorderShortcuts") }
    }
    func restoreDefaults() { bindings = RecorderShortcut.defaults(); register(); UserDefaults.standard.removeObject(forKey: "RecorderShortcuts") }
    private func register() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        errors = [:]
        for (index, action) in RecorderAction.allCases.enumerated() {
            let value = binding(for: action)
            guard value.enabled else { continue }
            if bindings.contains(where: { $0.key != action.rawValue && $0.value.enabled && $0.value.key == value.key && $0.value.modifiers == value.modifiers }) {
                errors[action.rawValue] = "与其他操作重复，请换一组按键"
                continue
            }
            var ref: EventHotKeyRef?
            let result = RegisterEventHotKey(value.key, value.modifiers, EventHotKeyID(signature: 0x4F524543, id: UInt32(index)), GetApplicationEventTarget(), 0, &ref)
            if result == noErr, let ref { refs.append(ref) }
            else { errors[action.rawValue] = "这组按键已被占用，请更换" }
        }
    }
}

struct ShortcutSettingsView: View {
    @ObservedObject var center = ShortcutCenter.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("快捷键设置").font(.title2.bold())
            Text("切换到其他应用后仍可使用。修改会自动保存；重复或被占用的按键会显示提示。").font(.callout).foregroundStyle(.secondary)
            ForEach(RecorderAction.allCases) { action in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Toggle(action.title, isOn: value(action, \.enabled)).frame(width: 200, alignment: .leading)
                        Picker("组合键", selection: value(action, \.modifiers)) {
                            ForEach(RecorderShortcut.modifierChoices, id: \.1) { Text($0.0).tag($0.1) }
                        }.labelsHidden().frame(width: 110)
                        Picker("按键", selection: value(action, \.key)) {
                            ForEach(RecorderShortcut.keys, id: \.1) { Text($0.0).tag($0.1) }
                        }.labelsHidden().frame(width: 90)
                    }
                    if let error = center.errors[action.rawValue] { Text(error).font(.caption).foregroundStyle(.red) }
                }
            }
            Text("录制中：摄像头外观保持锁定；画板仅在全屏或区域录制中显示。").font(.caption).foregroundStyle(.secondary)
            Button("恢复默认快捷键") { center.restoreDefaults() }
        }.padding(24).frame(width: 480)
    }
    private func value<T>(_ action: RecorderAction, _ keyPath: WritableKeyPath<RecorderShortcut, T>) -> Binding<T> {
        Binding(get: { center.binding(for: action)[keyPath: keyPath] }, set: { new in
            var changed = center.binding(for: action)
            changed[keyPath: keyPath] = new
            center.update(action, changed)
        })
    }
}
