import SwiftUI
import ForgeCore

/// What lies over the picture of the camera: a frame that shows where the code belongs, light moving through it, and a tick once the code was read.
struct ScannerFrame: View {
    /// Where the code was read, in this view. Nil while searching.
    let found: CGRect?
    let isFound: Bool
    /// Counts the codes, for the sparks.
    let reads: Int
    @State private var shown = CGRect.zero
    private let effects = LightEffects()

    var body: some View {
        GeometryReader { geo in
            let frame = shown == .zero ? Self.resting(in: geo.size) : shown
            ZStack(alignment: .topLeading) {
                Rectangle().fill(.black.opacity(0.5)).mask {
                    Rectangle().overlay(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 20).frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY).blendMode(.destinationOut)
                    }
                    .compositingGroup()
                }
                ZStack {
                    if effects.isOn, !isFound { ScanLight() }
                    ScannerCorners().stroke(isFound ? Color.stageAccent : .white, style: StrokeStyle(lineWidth: 4.5, lineCap: .round)).shadow(color: isFound ? .stageAccent : .clear, radius: 7)
                    if isFound {
                        Image(systemName: "checkmark").font(.title.bold()).foregroundStyle(Color.forgeOnAccent)
                            .frame(width: 64, height: 64).background(Color.stageAccent, in: .circle)
                            .transition(effects.isOn ? .scale(scale: 0.2).combined(with: .opacity) : .opacity)
                    }
                }
                .frame(width: frame.width, height: frame.height)
                .overlay { Sparks(trigger: reads, count: 22, radius: 130, duration: 0.8, hasRing: true) }
                .offset(x: frame.minX, y: frame.minY)
                Text(isFound ? "Mam kod" : "Umieść kod w ramce").font(.subheadline.weight(.semibold)).foregroundStyle(isFound ? Color.stageAccent : .white)
                    .padding(.horizontal, Space.l).frame(minHeight: 36).background(.black.opacity(0.6), in: .capsule)
                    .frame(maxWidth: .infinity).padding(.top, Space.l)
            }
            .animation(effects.isOn ? .spring(duration: 0.4, bounce: 0.3) : nil, value: isFound)
            .onChange(of: isFound) { shown = isFound ? found.map { Self.around($0, in: geo.size) } ?? Self.resting(in: geo.size) : Self.resting(in: geo.size) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func resting(in size: CGSize) -> CGRect {
        let width = min(300, size.width * 0.8), height = min(180, size.height * 0.45)
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }
    /// iOS often reports a bar code as a thin line, so the frame gets a size that looks like a label and stays inside the picture.
    static func around(_ code: CGRect, in size: CGSize) -> CGRect {
        guard code.width.isFinite, code.height.isFinite, size.width > 40, size.height > 40 else { return resting(in: size) }
        let width = min(size.width - 24, max(170, code.width + 40)), height = min(size.height - 24, max(120, code.height + 36))
        return CGRect(x: min(max(12, code.midX - width / 2), size.width - width - 12), y: min(max(12, code.midY - height / 2), size.height - height - 12), width: width, height: height)
    }
}

/// A bright line that goes up and down, with light trailing behind it.
private struct ScanLight: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate * 2.6
            let place = (1 - cos(t)) / 2, goesDown = sin(t) >= 0
            GeometryReader { geo in
                let y = 10 + (geo.size.height - 20) * place
                LinearGradient(colors: [.stageAccent.opacity(0), .stageAccent.opacity(0.35)], startPoint: goesDown ? .top : .bottom, endPoint: goesDown ? .bottom : .top)
                    .frame(height: 38).offset(y: goesDown ? y - 38 : y)
                Capsule().fill(.white).frame(height: 2.5).shadow(color: .stageAccent, radius: 6).shadow(color: .stageAccent, radius: 2).offset(y: y - 1)
            }
        }
        .padding(.horizontal, Space.s)
        .clipped()
    }
}

private struct ScannerCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let r = 20.0, arm = 36.0
        var path = Path()
        for (corner, x, y) in [(CGPoint(x: rect.minX, y: rect.minY), 1.0, 1.0), (CGPoint(x: rect.maxX, y: rect.minY), -1, 1), (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1), (CGPoint(x: rect.minX, y: rect.maxY), 1, -1)] {
            path.move(to: CGPoint(x: corner.x, y: corner.y + y * arm))
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + y * r))
            path.addQuadCurve(to: CGPoint(x: corner.x + x * r, y: corner.y), control: corner)
            path.addLine(to: CGPoint(x: corner.x + x * arm, y: corner.y))
        }
        return path
    }
}
