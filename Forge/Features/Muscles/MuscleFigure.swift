import SwiftUI
import ForgeCore

/// One side of the anatomical figure. Each muscle is its own image layer, tinted and faded separately,
/// so any combination of muscles can be lit. Taps are resolved with the hit map in ForgeCore.
struct MuscleFigure: View {
    let side: BodySide
    let intensities: [MuscleGroup: Double]
    var selected: MuscleGroup?
    /// When set, light moves down the body from this moment on and turns the muscles on as it passes.
    var scanStart: Date?
    var onTap: ((MuscleGroup) -> Void)?

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                Image(Anatomy.figureName(side)).resizable().interpolation(.high)
                if let scanStart {
                    TimelineView(.animation) { timeline in
                        MuscleScan(side: side, intensities: intensities, time: timeline.date.timeIntervalSince(scanStart), size: size)
                    }
                }
                ForEach(Anatomy.layers(side)) { layer in
                    if scanStart == nil { tinted(layer, color: .stageAccent, size: size).opacity(intensities[layer.muscle] ?? 0) }
                    if selected == layer.muscle {
                        tinted(layer, color: .white, size: size).opacity(0.55).transition(.opacity)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { point in
                guard let onTap, let muscle = Anatomy.muscle(atX: point.x / size.width, y: point.y / size.height, side: side) else { return }
                onTap(muscle)
            }
        }
        .aspectRatio(Anatomy.aspectRatio, contentMode: .fit)
        .animation(.easeInOut(duration: 0.35), value: intensities)
        .animation(.easeInOut(duration: 0.2), value: selected)
        .accessibilityRepresentation {
            VStack {
                ForEach(Anatomy.layers(side)) { layer in
                    Button("\(layer.muscle.name), \(Int(((intensities[layer.muscle] ?? 0) * 100).rounded())) procent") { onTap?(layer.muscle) }
                }
            }
        }
    }

    private func tinted(_ layer: AnatomyLayer, color: Color, size: CGSize) -> some View { Self.tinted(layer, color: color, size: size) }
    fileprivate static func tinted(_ layer: AnatomyLayer, color: Color, size: CGSize) -> some View {
        Image(layer.imageName).resizable().interpolation(.high)
            .colorMultiply(color)
            .frame(width: layer.width * size.width, height: layer.height * size.height)
            .offset(x: layer.x * size.width, y: layer.y * size.height)
    }
}

/// The muscles of one side at one moment of the scan: dark at first, then lit from head to feet, and at the end the hardest working ones flash.
private struct MuscleScan: View {
    let side: BodySide
    let intensities: [MuscleGroup: Double]
    let time: Double
    let size: CGSize

    var body: some View {
        let top = intensities.values.max() ?? 0
        let layers = Anatomy.layers(side).filter { (intensities[$0.muscle] ?? 0) > 0 }
        let main = layers.filter { (intensities[$0.muscle] ?? 0) >= top - 0.01 }
        ZStack(alignment: .topLeading) {
            ForEach(layers) { layer in
                let since = time - ScanTiming.hit(layer)
                let level = intensities[layer.muscle] ?? 0
                MuscleFigure.tinted(layer, color: .stageAccent, size: size)
                    .opacity(ScanTiming.opacity(level, since: since))
                    .brightness(0.25 * ScanTiming.flash(since))
            }
            ForEach(main) { layer in
                let glow = max(ScanTiming.flash(time - ScanTiming.hit(layer)), ScanTiming.flash(time - ScanTiming.finale))
                if glow > 0 {
                    MuscleFigure.tinted(layer, color: .stageAccent, size: size).blur(radius: 7).blendMode(.screen).opacity(glow)
                }
            }
            if time < ScanTiming.length { band }
            let ring = (time - ScanTiming.finale + 0.2) / 0.62
            if ring > 0, ring < 1 {
                let spread = RestLight.eased(ring)
                Ellipse().strokeBorder(Color.stageAccent, lineWidth: 2).shadow(color: .stageAccent, radius: 8)
                    .frame(width: size.width * 1.2 * spread, height: size.height * 0.07 * spread)
                    .position(x: size.width / 2, y: size.height * 0.96)
                    .opacity(1 - ring)
            }
            let ember = (time - ScanTiming.finale - 0.05) / 1.0
            if ember > 0, ember < 1 {
                Embers(progress: ember, points: main.prefix(3).flatMap(Self.sides), color: .stageAccent)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The middle of a muscle on the left and on the right side of the body.
    private static func sides(_ layer: AnatomyLayer) -> [UnitPoint] {
        let y = layer.y + layer.height * 0.5
        return [UnitPoint(x: layer.x + layer.width * 0.25, y: y), UnitPoint(x: layer.x + layer.width * 0.75, y: y)]
    }

    /// Light only on the body, not on the background.
    private var band: some View {
        let height = size.height * 0.26, edge = ScanTiming.edge(time) * size.height
        return LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .stageAccent.opacity(0.25), location: 0.6), .init(color: .white, location: 1)], startPoint: .top, endPoint: .bottom)
            .frame(width: size.width, height: height)
            .offset(y: edge - height)
            .frame(width: size.width, height: size.height, alignment: .top)
            .mask { Image(Anatomy.figureName(side)).resizable() }
    }
}

enum ScanTiming {
    private static let start = 0.12, sweep = 0.9
    static let finale = start + sweep + 0.2
    static let length = start + sweep
    /// After this the figure looks the same as without a scan.
    static let total = finale + 1.1

    /// Lower edge of the light as a fraction of the height.
    static func edge(_ time: Double) -> Double { 0.1 + max(0, time - start) / sweep }
    static func hit(_ layer: AnatomyLayer) -> Double { start + max(0, layer.y + layer.height * 0.4 - 0.1) * sweep }
    static func flash(_ since: Double) -> Double {
        guard since > 0, since < 0.55 else { return 0 }
        return since < 0.13 ? since / 0.13 : 1 - (since - 0.13) / 0.42
    }
    static func opacity(_ level: Double, since: Double) -> Double {
        guard since > 0 else { return 0 }
        return since < 0.13 ? min(1, level + 0.45) * since / 0.13 : level + (min(1, level + 0.45) - level) * flash(since)
    }
}

/// Front and back next to each other on a dark stage.
struct MuscleStage: View {
    let intensities: [MuscleGroup: Double]
    var selected: MuscleGroup?
    var height: CGFloat = 400
    var showsLabels = true
    var scanStart: Date?
    /// Adds a button that opens the 3D model.
    var onOpenModel: (() -> Void)?
    var onTap: ((MuscleGroup) -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: Space.s) {
            ForEach(BodySide.allCases) { side in
                VStack(spacing: Space.s) {
                    MuscleFigure(side: side, intensities: intensities, selected: selected, scanStart: scanStart, onTap: onTap)
                    if showsLabels { Text(side.title).font(.forgeLabel).foregroundStyle(.white.opacity(0.65)) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .overlay { if let scanStart { ScanScale(start: scanStart).padding(.bottom, showsLabels ? 26 : 0).transition(.opacity) } }
        .frame(height: height)
        .padding(.vertical, Space.l)
        .padding(.horizontal, Space.s)
        .background(StageBackground())
        .overlay(alignment: .topTrailing) {
            if let onOpenModel {
                Button(action: onOpenModel) {
                    Label("3D", systemImage: "rotate.3d").font(.footnote.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(minHeight: 36).background(.white.opacity(0.12), in: .capsule).overlay(Capsule().strokeBorder(.white.opacity(0.1)))
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(Space.s)
                .accessibilityLabel("Obróć model w 3D")
                .accessibilityIdentifier("openModel")
            }
        }
    }
}

/// A scale between the two figures that shows how far the scan is.
private struct ScanScale: View {
    let start: Date
    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSince(start), edge = ScanTiming.edge(time)
            Canvas { context, size in
                for i in 0...48 {
                    let part = Double(i) / 48, isLit = part <= edge, near = max(0, 1 - abs(part - edge) * 12)
                    let width = (i % 8 == 0 ? 12.0 : 7.0) + 8 * near
                    context.fill(Path(CGRect(x: (size.width - width) / 2, y: part * (size.height - 1.5), width: width, height: 1.5)),
                                 with: .color(isLit ? Color.stageAccent.opacity(0.45 + 0.55 * near) : .white.opacity(0.16)))
                }
            }
            .frame(width: 24)
            .opacity(time < ScanTiming.finale ? 1 : max(0, 1 - (time - ScanTiming.finale) / 0.5))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// The figure lies straight on a dark card. A light one needs a dark stage behind it.
    func figureBackdrop() -> some View { modifier(FigureBackdrop()) }
}
private struct FigureBackdrop: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        if scheme == .light { content.padding(Space.s).background(StageBackground()) } else { content }
    }
}

struct StageBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: Space.radius)
            .fill(RadialGradient(colors: [.stageTop, .stageBottom], center: .init(x: 0.5, y: 0.35), startRadius: 10, endRadius: 420))
            .overlay(RoundedRectangle(cornerRadius: Space.radius).strokeBorder(.white.opacity(0.07)))
    }
}

struct MuscleLegend: View {
    @Environment(AppSettings.self) private var settings
    var body: some View {
        HStack(spacing: Space.l) {
            item("Główne", settings.values.primaryIntensity)
            item("Pomocnicze", settings.values.secondaryIntensity)
            item("Bez pracy", 0)
        }
        .font(.forgeLabel)
        .foregroundStyle(Color.forgeSecondary)
        .frame(maxWidth: .infinity)
    }
    private func item(_ title: String, _ intensity: Double) -> some View {
        HStack(spacing: 6) {
            Circle().fill(Color(white: 0.35)).overlay(Circle().fill(Color.forgeAccent.opacity(intensity))).frame(width: 12, height: 12)
            Text(title)
        }
    }
}

/// Which muscles got how many sets and in how many workouts, strongest first.
struct MuscleRanking: View {
    let loads: [MuscleGroup: MuscleLoad]
    var target: Double?
    let onTap: (MuscleGroup) -> Void

    var body: some View {
        let sorted = loads.values.filter { $0.effectiveSets > 0 }.sorted { ($0.effectiveSets, $1.muscle.name) > ($1.effectiveSets, $0.muscle.name) }
        let scale = max(target ?? 0, sorted.first?.effectiveSets ?? 1)
        VStack(spacing: Space.m) {
            ForEach(sorted) { load in
                Button { onTap(load.muscle) } label: {
                    VStack(spacing: 6) {
                        HStack {
                            Text(load.muscle.name).font(.subheadline.weight(.medium))
                            Text(Plural.text(load.frequency, "raz", "razy", "razy")).font(.footnote).foregroundStyle(Color.forgeSecondary)
                            Spacer()
                            Text("\(NumberText.short(load.effectiveSets)) serii").font(.subheadline).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                        }
                        ProgressBar(value: load.effectiveSets / scale)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Pokazuje szczegóły mięśnia")
            }
        }
    }
}
