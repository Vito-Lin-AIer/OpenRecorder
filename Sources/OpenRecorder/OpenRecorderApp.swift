import AppKit
import SwiftUI

@main
struct OpenRecorderApp: App {
    var body: some Scene {
        WindowGroup("录屏工坊") {
            RecorderView()
                .frame(minWidth: 980, minHeight: 680)
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("关于录屏工坊") { NSApp.orderFrontStandardAboutPanel(nil) }
            }
            CommandMenu("录制") {
                Button("开始 / 停止录制") { NotificationCenter.default.post(name: .openRecorderToggleRecording, object: nil) }

                Button("暂停 / 继续") { NotificationCenter.default.post(name: .openRecorderTogglePause, object: nil) }

                Divider()
                Button("全屏录制") { NotificationCenter.default.post(name: .openRecorderSetCaptureMode, object: RecorderSettings.CaptureMode.fullScreen) }
                    .keyboardShortcut("1", modifiers: [.command, .shift])
                Button("区域录制") { NotificationCenter.default.post(name: .openRecorderSetCaptureMode, object: RecorderSettings.CaptureMode.region) }
                    .keyboardShortcut("2", modifiers: [.command, .shift])
                Button("窗口录制") { NotificationCenter.default.post(name: .openRecorderSetCaptureMode, object: RecorderSettings.CaptureMode.window) }
                    .keyboardShortcut("3", modifiers: [.command, .shift])
            }
        }
        Settings { ShortcutSettingsView() }
    }
}

private struct OpenRecorderBrandIcon: View {
    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "OpenRecorder-AppIcon-1024", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Image(systemName: "record.circle.fill")
                    .font(.system(size: 27))
                    .foregroundStyle(Color.brandOrange)
            }
        }
    }
}

struct RecorderView: View {
    @StateObject private var recorder = ScreenRecorder()
    @StateObject private var library = RecordingLibrary()
    @StateObject private var cameraPreview = CameraPreviewController()
    @State private var screenPreview = ScreenPreviewController()
    @StateObject private var permissions = PermissionCenter()
    @State private var settings = RecorderSettings()
    @AppStorage("echoCancellationEnabled") private var echoCancellationEnabled = true
    @State private var selectedDisplay = 0
    @State private var selectedTab = WorkspaceTab.record
    @State private var trimStart = "0"
    @State private var trimTail = "0"
    @State private var scheduleDate = Date().addingTimeInterval(60)
    @State private var scheduleDuration = "60"
    @State private var showingError = false
    @State private var showingShortcuts = false
    @State private var regionSelector = RegionSelector()
    @ObservedObject private var shortcuts = ShortcutCenter.shared

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(spacing: 0) {
                topBar
                if permissions.hasMissingPermissions { PermissionBanner(permissions: permissions).padding(.horizontal, 28).padding(.top, 16) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if selectedTab == .record { recordWorkspace }
                        else if selectedTab == .edit { editWorkspace }
                        else { libraryWorkspace }
                    }
                    .padding(28)
                    .frame(maxWidth: 1120, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                bottomBar
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .background(CameraPanelBridge(controller: cameraPreview, settings: $settings, recorder: recorder,
                                      editable: canEditPiP, movable: canMovePiP, screen: selectedScreen, captureFrame: captureFrame))
        .task {
            await recorder.refreshDisplays()
            await recorder.refreshMicrophones()
            permissions.refresh()
            await permissions.refreshScreenRecording()
            await refreshScreenPreview()
        }
        .onChange(of: settings.captureCamera) { enabled in Task { if enabled { await cameraPreview.start() } else { cameraPreview.stop() } } }
        .onReceive(NotificationCenter.default.publisher(for: .openRecorderToggleRecording)) { _ in toggleRecording() }
        .onReceive(NotificationCenter.default.publisher(for: .openRecorderTogglePause)) { _ in recorder.togglePause() }
        .onReceive(NotificationCenter.default.publisher(for: .openRecorderSetCaptureMode)) { note in
            guard canEditPiP else { return }
            if let mode = note.object as? RecorderSettings.CaptureMode { settings.captureMode = mode; if mode == .region && settings.captureRegion.width <= 1 { centerCaptureRegion() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .recorderShortcut)) { note in
            guard let action = note.object as? RecorderAction else { return }
            handleShortcut(action)
        }
        .sheet(isPresented: $showingShortcuts) {
            VStack { ShortcutSettingsView(); Button("完成") { showingShortcuts = false }.keyboardShortcut(.defaultAction).padding(.bottom, 18) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissions.refresh()
            Task {
                if canEditPiP { await recorder.refreshDisplays() }
                await permissions.refreshScreenRecording()
                await refreshScreenPreview()
            }
        }
        .onChange(of: selectedDisplay) { _ in if settings.captureMode == .region { centerCaptureRegion() } }
        .task(id: previewKey) {
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
            await refreshScreenPreview()
        }
        .onChange(of: settings.captureMode) { mode in
            if mode == .region && settings.captureRegion.width <= 1 { centerCaptureRegion() }
        }
        .onChange(of: recorder.lastOutputURL) { output in if let output { library.add(output) } }
        .onChange(of: recorder.state) { state in if case .failed = state { showingError = true } }
        .alert("无法完成操作", isPresented: $showingError) {
            Button("好", role: .cancel) { recorder.dismissError() }
        } message: {
            if case .failed(let message) = recorder.state { Text(message) }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                OpenRecorderBrandIcon()
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("录屏工坊").font(.system(size: 16, weight: .bold))
                    Text("OPEN RECORDER").font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(1.2).foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 18).padding(.top, 24).padding(.bottom, 30)
            ForEach(WorkspaceTab.allCases) { tab in
                Button { selectedTab = tab } label: {
                    Label(tab.title, systemImage: tab.symbol)
                        .font(.system(size: 13, weight: selectedTab == tab ? .semibold : .regular))
                        .foregroundStyle(selectedTab == tab ? Color.brandOrange : Color.primary.opacity(0.78))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14).padding(.vertical, 11)
                        .background(selectedTab == tab ? Color.brandOrange.opacity(0.11) : .clear, in: RoundedRectangle(cornerRadius: 9))
                }.buttonStyle(.plain).padding(.horizontal, 10).padding(.bottom, 4)
            }
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                Text("全部功能免费开放").font(.system(size: 12, weight: .semibold))
                Text("本地录制 · 文件保存在你的 Mac").font(.system(size: 10)).foregroundStyle(.secondary)
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10)).padding(12)
        }
        .frame(width: 205)
        .background(Color(nsColor: .underPageBackgroundColor))
        .overlay(alignment: .trailing) { Rectangle().fill(Color.primary.opacity(0.07)).frame(width: 1) }
    }

    private var topBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(selectedTab.title).font(.system(size: 21, weight: .bold))
                Text(selectedTab.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            StatusPill(state: recorder.state)
        }.padding(.horizontal, 28).padding(.vertical, 18)
            .background(Color(nsColor: .windowBackgroundColor))
            .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1) }
    }

    private var recordWorkspace: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 20) {
                captureCard.frame(maxWidth: .infinity)
                settingsCard.frame(width: 310)
            }
            HStack(spacing: 12) {
                Label("\(shortcuts.binding(for: .recording).label) 开始 / 停止", systemImage: "keyboard").foregroundStyle(.secondary)
                Label("\(shortcuts.binding(for: .pause).label) 暂停 / 继续", systemImage: "pause.circle").foregroundStyle(.secondary)
                Spacer()
                if let screenshot = recorder.lastScreenshotURL { Text("截图已保存：\(screenshot.lastPathComponent)").lineLimit(1).foregroundStyle(.secondary) }
                Button("快捷键设置…") { showingShortcuts = true }.buttonStyle(.link)
            }.font(.system(size: 11))
            if let output = recorder.lastOutputURL { TimelineInspector(url: output) }
        }
    }

    private var captureCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Label("录制预览", systemImage: "display").font(.system(size: 14, weight: .semibold)); Spacer(); Text("本地保存").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary) }
            ZStack {
                ScreenPreviewView(controller: screenPreview)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle().fill(recorder.state == .recording ? Color.red : Color.white.opacity(0.85)).frame(width: 7, height: 7)
                        Text(recorder.state == .recording ? "正在录制屏幕" : "实时预览").font(.system(size: 11, weight: .semibold))
                    }
                    if let output = recorder.lastOutputURL {
                        Text(output.lastPathComponent).font(.system(size: 10)).lineLimit(1)
                    }
                }.foregroundStyle(.white).padding(8).background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 6)).padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .aspectRatio(max(0.1, captureFrame.width / max(1, captureFrame.height)), contentMode: .fit)
            .overlay {
                if settings.captureCamera {
                    PiPPreview(controller: cameraPreview, settings: $settings, editable: canEditPiP)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            HStack(spacing: 10) {
                Button(action: toggleRecording) {
                    Label(recordButtonTitle, systemImage: recorder.state == .recording ? "stop.fill" : "record.circle.fill")
                        .font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity).padding(.vertical, 4)
                }.buttonStyle(.borderedProminent).tint(recorder.state == .recording ? .red : Color.brandOrange)
                    .disabled(recorder.state == .preparing || recorder.state == .stopping || recorder.state == .scheduled)
                if recorder.state == .recording || recorder.state == .paused {
                    Button { recorder.togglePause() } label: { Label(recorder.state == .paused ? "继续" : "暂停", systemImage: recorder.state == .paused ? "play.fill" : "pause.fill").padding(.vertical, 4) }.buttonStyle(.bordered)
                }
                Button { Task { await recorder.takeScreenshot(settings: settings, displayIndex: selectedDisplay) } } label: { Image(systemName: "camera").padding(.vertical, 4) }.buttonStyle(.bordered).help("截取所选屏幕")
            }
        }.padding(17).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 13))
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("录制设置").font(.system(size: 14, weight: .semibold))
            Group {
            Picker("录制屏幕", selection: $selectedDisplay) {
                if recorder.displays.isEmpty { Text("未检测到屏幕").tag(0) }
                ForEach(Array(recorder.displays.enumerated()), id: \.offset) { index, display in Text("屏幕 \(index + 1) · \(display.width)×\(display.height)").tag(index) }
            }.pickerStyle(.menu)
            Picker("录制范围", selection: $settings.captureMode) {
                ForEach(RecorderSettings.CaptureMode.allCases) { mode in
                    Label(mode.title, systemImage: mode == .fullScreen ? "rectangle.inset.filled" : mode == .region ? "viewfinder" : "macwindow").tag(mode)
                }
            }.pickerStyle(.segmented)
            if settings.captureMode == .window {
                Picker("选择窗口", selection: $settings.captureWindowID) {
                    Text("请选择窗口").tag(UInt32?.none)
                    ForEach(recorder.windows, id: \.windowID) { window in
                        Text("\(window.owningApplication?.applicationName ?? "应用") · \(window.title ?? "未命名窗口")").tag(Optional(window.windowID))
                    }
                }.pickerStyle(.menu)
                Button("刷新窗口列表") { Task { await recorder.refreshDisplays() } }.buttonStyle(.link)
            } else if settings.captureMode == .region {
                VStack(alignment: .leading, spacing: 5) {
                    Text("区域录制").font(.system(size: 11, weight: .semibold))
                    Text("在屏幕上拖动框选，或调整区域宽高").font(.system(size: 10)).foregroundStyle(.secondary)
                    HStack {
                        Text("宽度").font(.system(size: 10)).foregroundStyle(.secondary)
                        Slider(value: regionWidthBinding, in: 0.2...1)
                        Text("\(Int(settings.captureRegion.width)) pt").font(.system(size: 10)).monospacedDigit()
                    }
                    HStack {
                        Text("高度").font(.system(size: 10)).foregroundStyle(.secondary)
                        Slider(value: regionHeightBinding, in: 0.2...1)
                        Text("\(Int(settings.captureRegion.height)) pt").font(.system(size: 10)).monospacedDigit()
                    }
                    HStack {
                        Button("框选区域…") { selectRegion() }.buttonStyle(.borderedProminent)
                        Button("居中区域") { centerCaptureRegion() }.buttonStyle(.bordered)
                    }
                    Text("位置：\(Int(settings.captureRegion.minX)), \(Int(settings.captureRegion.minY))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Picker("清晰度", selection: $settings.preset) { ForEach(RecorderSettings.Preset.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.menu)
            Picker("开始倒计时", selection: $settings.countdownSeconds) { Text("关闭").tag(0); Text("3 秒").tag(3); Text("5 秒").tag(5) }.pickerStyle(.menu)
            Divider()
            Picker("声音来源", selection: audioCaptureModeBinding) {
                ForEach(RecorderSettings.AudioCaptureMode.allCases) { mode in
                    VStack(alignment: .leading) {
                        Text(mode.title)
                        Text(mode.detail).font(.caption).foregroundStyle(.secondary)
                    }.tag(mode)
                }
            }.pickerStyle(.menu)
            Text(settings.audioCaptureMode.detail).font(.system(size: 10)).foregroundStyle(.secondary)
            if settings.captureMicrophone { microphoneSettings }
            Toggle("摄像头画中画", isOn: $settings.captureCamera).disabled(!canEditPiP)
            if settings.captureCamera {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("摄像头画质", selection: $settings.cameraResolution) {
                        ForEach(RecorderSettings.CameraResolution.allCases) { resolution in
                            Text(resolution.rawValue).tag(resolution)
                        }
                    }.pickerStyle(.menu)
                    Picker("摄像头帧率", selection: $settings.cameraFrameRate) {
                        ForEach(RecorderSettings.CameraFrameRate.allCases) { frameRate in
                            Text(frameRate.rawValue).tag(frameRate)
                        }
                    }.pickerStyle(.menu)
                    Text("画中画外观").font(.system(size: 12, weight: .semibold))
                    Picker("形状", selection: $settings.pipShape) {
                        ForEach(RecorderSettings.PiPShape.allCases) { Text($0.title).tag($0) }
                    }.pickerStyle(.segmented)
                    Toggle("镜像摄像头", isOn: $settings.pipMirrored)
                    HStack {
                        Text("大小").foregroundStyle(.secondary)
                        Slider(value: $settings.pipWidth, in: 0.05...0.60)
                        Text("\(Int(settings.pipWidth * 100))%").monospacedDigit().frame(width: 35, alignment: .trailing).foregroundStyle(.secondary)
                    }
                    Button("恢复默认位置和大小") {
                        settings.pipCenterX = 0.82; settings.pipCenterY = 0.80
                        settings.pipWidth = 0.28; settings.pipHeight = 0.22
                    }.buttonStyle(.bordered)
                    Text(canEditPiP ? "拖动画中画调整位置；拖动右下角调整大小。浮窗左上角橙色按钮可切换镜像与形状。" : "录制中可拖动浮窗标题栏改变位置，移动过程会保存在视频中；大小、形状和镜像在停止后可调整。")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }.disabled(!canEditPiP)
            }
            Toggle("显示鼠标指针", isOn: $settings.showCursor)
            Toggle("鼠标点击提示", isOn: $settings.showClickEffects)
            Toggle("显示按键提示", isOn: $settings.showKeystrokes)
            Toggle("屏幕标注画笔", isOn: $settings.showAnnotationCanvas)
            Divider()
            VStack(alignment: .leading, spacing: 7) {
                Text("保存位置").font(.system(size: 12, weight: .semibold))
                HStack(spacing: 8) {
                    Image(systemName: "folder").foregroundStyle(Color.brandOrange)
                    Text(settings.outputDirectory.path)
                        .lineLimit(1).truncationMode(.middle).font(.system(size: 11)).foregroundStyle(.secondary)
                    Spacer()
                    Button("选择…") { chooseOutputDirectory() }.buttonStyle(.bordered)
                }
                Text("默认保存到桌面，截图、GIF 和视频工具也会使用此位置").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            }.disabled(!canEditPiP)
            Button("快捷键设置…") { showingShortcuts = true }.buttonStyle(.bordered)
            Divider()
            Text("预约录制").font(.system(size: 12, weight: .semibold))
            DatePicker("开始时间", selection: $scheduleDate, in: Date()..., displayedComponents: [.date, .hourAndMinute])
            HStack {
                Text("录制时长").foregroundStyle(.secondary)
                Spacer()
                TextField("秒数", text: $scheduleDuration).textFieldStyle(.roundedBorder).frame(width: 72)
                Text("秒").foregroundStyle(.secondary)
            }
            if recorder.state == .scheduled {
                Button("取消预约") { recorder.cancelSchedule() }.buttonStyle(.bordered)
            } else {
                Button { var planned = recordingSettings; planned.scheduledDurationSeconds = max(0, Int(scheduleDuration) ?? 0); recorder.schedule(settings: planned, at: scheduleDate, displayIndex: selectedDisplay, cameraSession: cameraPreview.captureSession, cameraSessionQueue: cameraPreview.captureSessionQueue) } label: {
                    Label("预约开始录制", systemImage: "calendar.badge.plus").frame(maxWidth: .infinity)
                }.buttonStyle(.bordered).disabled(recorder.state != .idle || scheduleDate <= Date())
            }
            if recorder.state == .recording || recorder.state == .paused {
                VStack(alignment: .leading, spacing: 5) { HStack { Text("输入音量"); Spacer(); Text("\(Int(recorder.audioLevel * 100))%").monospacedDigit() }.font(.system(size: 11)).foregroundStyle(.secondary); ProgressView(value: recorder.audioLevel).tint(recorder.audioLevel > 0.8 ? .red : .green) }
            }
        }.font(.system(size: 12)).padding(17).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 13))
    }

    private var editWorkspace: some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionTitle("视频工具", detail: "快速整理录制内容")
            HStack(spacing: 14) {
                toolCard("裁剪视频", detail: "移除开头或结尾", icon: "scissors") {
                    TextField("开头秒数", text: $trimStart).textFieldStyle(.roundedBorder)
                    TextField("结尾秒数", text: $trimTail).textFieldStyle(.roundedBorder)
                    Button("裁剪最近录制") { Task { await recorder.trimLatest(start: Double(trimStart) ?? 0, tail: Double(trimTail) ?? 0, settings: settings) } }.buttonStyle(.borderedProminent).tint(Color.brandOrange).disabled(recorder.lastOutputURL == nil || recorder.state != .idle)
                }
                toolCard("导出 GIF", detail: "将最近录制转换为动画", icon: "film.stack") {
                    Button("导出 GIF") { Task { await recorder.exportGIF(settings: settings) } }.buttonStyle(.borderedProminent).tint(Color.brandOrange).disabled(recorder.lastOutputURL == nil || recorder.state != .idle)
                    if let url = recorder.lastGIFURL { Text(url.lastPathComponent).font(.caption).lineLimit(1) }
                }
                toolCard("合并视频", detail: "按选择顺序拼接多个片段", icon: "rectangle.stack") {
                    Button("选择视频并合并…") { joinVideos() }.buttonStyle(.borderedProminent).tint(Color.brandOrange).disabled(recorder.state != .idle)
                }
            }
            if let output = recorder.lastOutputURL { TimelineInspector(url: output) }
        }
    }

    private var libraryWorkspace: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("最近录制", detail: "录制文件只保存在本机")
            if library.entries.isEmpty {
                VStack(spacing: 10) { Image(systemName: "film").font(.system(size: 32)).foregroundStyle(.secondary); Text("还没有录制内容").font(.system(size: 15, weight: .semibold)); Text("完成第一次录制后，文件会显示在这里。打开「屏幕录制」即可开始。").font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                    .frame(maxWidth: .infinity).padding(55).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 13))
            } else {
                ForEach(library.entries) { entry in
                    HStack(spacing: 12) {
                        Image(systemName: "film").font(.system(size: 18)).foregroundStyle(Color.brandOrange).frame(width: 40, height: 40).background(Color.brandOrange.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 3) { Text(entry.url.lastPathComponent).font(.system(size: 12, weight: .semibold)).lineLimit(1); Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 10)).foregroundStyle(.secondary) }
                        Spacer()
                        Button("在访达中显示") { library.reveal(entry) }.buttonStyle(.bordered)
                    }.padding(12).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private var bottomBar: some View {
        HStack { Label("屏幕录制权限用于捕获画面", systemImage: "lock.shield"); Spacer(); Text("macOS 13 或更高版本") }.font(.system(size: 10)).foregroundStyle(.secondary).padding(.horizontal, 24).padding(.vertical, 11).background(Color(nsColor: .underPageBackgroundColor))
    }

    private var canEditPiP: Bool {
        switch recorder.state {
        case .idle, .failed: return true
        default: return false
        }
    }

    private var canMovePiP: Bool {
        switch recorder.state {
        case .idle, .failed, .recording, .paused: return true
        default: return false
        }
    }

    private var selectedScreen: NSScreen? {
        guard recorder.displays.indices.contains(selectedDisplay) else { return NSScreen.main }
        let id = recorder.displays[selectedDisplay].displayID
        return NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id }
    }

    private var recordButtonTitle: String {
        switch recorder.state { case .recording: return "停止并保存"; case .paused: return "停止并保存"; case .preparing: return "正在准备…"; case .stopping: return "正在保存…"; case .scheduled: return "已预约录制"; default: return "开始录制" }
    }

    private func sectionTitle(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) { Text(title).font(.system(size: 18, weight: .bold)); Text(detail).font(.system(size: 12)).foregroundStyle(.secondary) }
    }

    private func toolCard<Content: View>(_ title: String, detail: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(Color.brandOrange)
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            content()
            Spacer(minLength: 0)
        }.padding(16).frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
    }

    private var microphoneSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("麦克风", selection: $settings.microphoneDeviceID) {
                Text("系统默认").tag(String?.none)
                ForEach(recorder.microphones, id: \.uniqueID) { Text($0.localizedName).tag(Optional($0.uniqueID)) }
            }.pickerStyle(.menu)
            if settings.microphoneDeviceID == nil {
                Toggle("回声消除（AEC）", isOn: $echoCancellationEnabled)
                Text("减少麦克风重复录入外放声音。开启后，系统音量可能降低。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("回声消除已停用。要启用 AEC，请在系统设置中选择输入设备，再将此处切换为“系统默认”。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var recordingSettings: RecorderSettings {
        var snapshot = settings
        snapshot.echoCancellationEnabled = echoCancellationEnabled
        return snapshot
    }

    private func toggleRecording() {
        Task {
            if recorder.state == .recording || recorder.state == .paused { await recorder.stop() }
            else { if recorder.displays.isEmpty { await recorder.refreshDisplays() }; await recorder.start(settings: recordingSettings, displayIndex: selectedDisplay, cameraSession: cameraPreview.captureSession, cameraSessionQueue: cameraPreview.captureSessionQueue) }
        }
    }

    private func joinVideos() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.movie]; panel.allowsMultipleSelection = true; panel.canChooseDirectories = false
        if panel.runModal() == .OK { Task { await recorder.joinVideos(panel.urls, settings: settings) } }
    }

    private var audioCaptureModeBinding: Binding<RecorderSettings.AudioCaptureMode> {
        Binding(
            get: { settings.audioCaptureMode },
            set: { settings.audioCaptureMode = $0 }
        )
    }

    private func refreshScreenPreview() async {
        guard !recorder.displays.isEmpty else {
            screenPreview.stop()
            return
        }
        await screenPreview.start(display: recorder.displays[min(selectedDisplay, recorder.displays.count - 1)], settings: settings)
    }

    private func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.title = "选择录制保存位置"
        panel.message = "录制视频、截图和 GIF 将保存到此文件夹"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = settings.outputDirectory
        if panel.runModal() == .OK, let url = panel.url {
            settings.outputDirectory = url
        }
    }

    private var regionWidthBinding: Binding<Double> {
        Binding(get: { settings.captureRegion.width / max(selectedDisplaySize.width, 1) }, set: { value in
            settings.captureRegion.size.width = max(32, selectedDisplaySize.width * value)
            settings.captureRegion = CaptureGeometry.region(settings.captureRegion, in: selectedDisplaySize)
        })
    }

    private var regionHeightBinding: Binding<Double> {
        Binding(get: { settings.captureRegion.height / max(selectedDisplaySize.height, 1) }, set: { value in
            settings.captureRegion.size.height = max(32, selectedDisplaySize.height * value)
            settings.captureRegion = CaptureGeometry.region(settings.captureRegion, in: selectedDisplaySize)
        })
    }

    private var selectedDisplaySize: CGSize {
        guard recorder.displays.indices.contains(selectedDisplay) else { return CGSize(width: 1470, height: 956) }
        let display = recorder.displays[selectedDisplay]
        return display.frame.size
    }

    private var previewKey: String {
        "\(selectedDisplay):\(settings.captureMode):\(settings.captureRegion):\(settings.captureWindowID ?? 0)"
    }

    private var captureFrame: CGRect {
        let screen = selectedScreen?.frame ?? CGRect(x: 0, y: 0, width: 1470, height: 956)
        if settings.captureMode == .region {
            let rect = CaptureGeometry.region(settings.captureRegion, in: screen.size)
            return CGRect(x: screen.minX + rect.minX, y: screen.maxY - rect.maxY, width: rect.width, height: rect.height)
        }
        if settings.captureMode == .window,
           let window = recorder.windows.first(where: { $0.windowID == settings.captureWindowID }) {
            // ScreenCaptureKit uses a top-left desktop origin; AppKit uses bottom-left.
            let desktopTop = NSScreen.screens.first?.frame.maxY ?? screen.maxY
            return CGRect(x: window.frame.minX, y: desktopTop - window.frame.maxY, width: window.frame.width, height: window.frame.height)
        }
        return screen
    }

    private func selectRegion() {
        guard canEditPiP, let screen = selectedScreen else { return }
        regionSelector.select(on: screen) { rect in settings.captureRegion = rect }
    }

    private func handleShortcut(_ action: RecorderAction) {
        switch action {
        case .recording: toggleRecording()
        case .pause: recorder.togglePause()
        case .mainWindow:
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first(where: { $0.title == "录屏工坊" })?.makeKeyAndOrderFront(nil)
        case .camera:
            if canEditPiP { settings.captureCamera.toggle() }
        case .screenshot:
            Task { await recorder.takeScreenshot(settings: settings, displayIndex: selectedDisplay) }
        case .annotation:
            recorder.toggleAnnotation(screen: selectedScreen)
        }
    }

    private func centerCaptureRegion() {
        let size = selectedDisplaySize
        let width = size.width * 0.8
        let height = size.height * 0.8
        settings.captureRegion = CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2,
                                        width: width, height: height)
    }
}

private enum WorkspaceTab: String, CaseIterable, Identifiable {
    case record, edit, library
    var id: String { rawValue }
    var title: String { switch self { case .record: "屏幕录制"; case .edit: "视频工具"; case .library: "最近录制" } }
    var subtitle: String { switch self { case .record: "选择录制范围、清晰度和声音来源"; case .edit: "裁剪、拼接与导出录制内容"; case .library: "查找并管理最近保存的文件" } }
    var symbol: String { switch self { case .record: "record.circle"; case .edit: "scissors"; case .library: "clock" } }
}

private extension Notification.Name {
    static let openRecorderToggleRecording = Notification.Name("OpenRecorder.ToggleRecording")
    static let openRecorderTogglePause = Notification.Name("OpenRecorder.TogglePause")
    static let openRecorderSetCaptureMode = Notification.Name("OpenRecorder.SetCaptureMode")
}

private extension Color {
    static let brandOrange = Color(red: 0.94, green: 0.31, blue: 0.12)
}

private struct StatusPill: View {
    let state: ScreenRecorder.State
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(state == .recording ? Color.red : state == .paused ? Color.orange : Color.green).frame(width: 6, height: 6)
            Text(state.label).font(.system(size: 11, weight: .semibold))
        }.padding(.horizontal, 11).padding(.vertical, 7).background(Color(nsColor: .controlBackgroundColor), in: Capsule())
    }
}
