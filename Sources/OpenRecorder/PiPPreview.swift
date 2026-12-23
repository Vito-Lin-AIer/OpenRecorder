import SwiftUI

struct PiPMask: Shape {
    let kind: RecorderSettings.PiPShape

    func path(in rect: CGRect) -> Path {
        switch kind {
        case .circle: return Circle().path(in: rect)
        case .roundedRectangle:
            return RoundedRectangle(cornerRadius: min(rect.width, rect.height) * 0.08).path(in: rect)
        case .pill: return Capsule().path(in: rect)
        }
    }
}

struct PiPPreview: View {
    @ObservedObject var controller: CameraPreviewController
    @Binding var settings: RecorderSettings
    let editable: Bool
    @State private var moveOrigin: CGPoint?
    @State private var resizeWidth: Double?

    var body: some View {
        GeometryReader { proxy in
            let rect = PiPLayout.rect(settings: settings, canvas: proxy.size)
            CameraPreviewView(controller: controller, mirrored: settings.pipMirrored)
                .frame(width: rect.width, height: rect.height)
                .clipShape(PiPMask(kind: settings.pipShape))
                .overlay(PiPMask(kind: settings.pipShape).stroke(.white.opacity(0.95), lineWidth: 2))
                .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
                .contentShape(Rectangle())
                .gesture(DragGesture(coordinateSpace: .named("pipCanvas")).onChanged { value in
                    guard editable else { return }
                    if moveOrigin == nil { moveOrigin = CGPoint(x: rect.midX, y: rect.midY) }
                    guard let origin = moveOrigin else { return }
                    settings.pipCenterX = min(proxy.size.width - rect.width / 2, max(rect.width / 2, origin.x + value.translation.width)) / proxy.size.width
                    settings.pipCenterY = min(proxy.size.height - rect.height / 2, max(rect.height / 2, origin.y + value.translation.height)) / proxy.size.height
                }.onEnded { _ in moveOrigin = nil })
                .overlay(alignment: .bottomTrailing) {
                    if editable && rect.width >= 44 && rect.height >= 44 {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                            .padding(5).background(Color(red: 0.94, green: 0.31, blue: 0.12), in: RoundedRectangle(cornerRadius: 5))
                            .contentShape(Rectangle())
                            .accessibilityLabel("拖动调整画中画大小")
                            .gesture(DragGesture(coordinateSpace: .named("pipCanvas")).onChanged { value in
                                if resizeWidth == nil { resizeWidth = settings.pipWidth }
                                settings.pipWidth = min(0.60, max(0.05, (resizeWidth ?? settings.pipWidth) + value.translation.width / proxy.size.width))
                            }.onEnded { _ in resizeWidth = nil })
                    }
                }
                .position(x: rect.midX, y: rect.midY)
        }.coordinateSpace(name: "pipCanvas").clipped()
    }
}

struct PiPControls: View {
    @Binding var settings: RecorderSettings

    var body: some View {
        HStack(spacing: 4) {
            Button { settings.pipMirrored.toggle() } label: {
                Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                    .frame(width: 30, height: 27)
                    .background(settings.pipMirrored ? Color.white.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 5))
            }.help("水平镜像").accessibilityLabel("水平镜像")
            ForEach(RecorderSettings.PiPShape.allCases) { shape in
                Button { settings.pipShape = shape } label: {
                    Text(shape.title).frame(width: 38, height: 27)
                        .background(settings.pipShape == shape ? Color.white.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 5))
                }.accessibilityLabel("画中画" + shape.title)
            }
        }.buttonStyle(.plain).font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white).padding(4)
            .background(Color(red: 0.19, green: 0.19, blue: 0.23), in: RoundedRectangle(cornerRadius: 7))
    }
}
