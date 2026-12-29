import SwiftUI
import ForgeCore

/// One side of the anatomical figure. Each muscle is its own image layer, tinted and faded separately,
/// so any combination of muscles can be lit. Taps are resolved with the hit map in ForgeCore.
struct MuscleFigure: View {
    let side: BodySide
    let intensities: [MuscleGroup: Double]
    var selected: MuscleGroup?
    var onTap: ((MuscleGroup) -> Void)?

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                Image(Anatomy.figureName(side)).resizable().interpolation(.high)
                ForEach(Anatomy.layers(side)) { layer in
                    tinted(layer, color: .stageAccent, size: size).opacity(intensities[layer.muscle] ?? 0)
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

    private func tinted(_ layer: AnatomyLayer, color: Color, size: CGSize) -> some View {
        Image(layer.imageName).resizable().interpolation(.high)
            .colorMultiply(color)
            .frame(width: layer.width * size.width, height: layer.height * size.height)
            .offset(x: layer.x * size.width, y: layer.y * size.height)
    }
}

/// Front and back next to each other on a dark stage.
struct MuscleStage: View {
    let intensities: [MuscleGroup: Double]
    var selected: MuscleGroup?
    var height: CGFloat = 400
    var showsLabels = true
    /// Adds a button that opens the 3D model.
    var onOpenModel: (() -> Void)?
    var onTap: ((MuscleGroup) -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: Space.s) {
            ForEach(BodySide.allCases) { side in
                VStack(spacing: Space.s) {
                    MuscleFigure(side: side, intensities: intensities, selected: selected, onTap: onTap)
                    if showsLabels { Text(side.title).font(.forgeLabel).foregroundStyle(.white.opacity(0.65)) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: height)
        .padding(.vertical, Space.l)
        .padding(.horizontal, Space.s)
        .background(StageBackground())
        .overlay(alignment: .topTrailing) {
            if let onOpenModel {
                Button(action: onOpenModel) {
                    Label("3D", systemImage: "rotate.3d").font(.footnote.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(minHeight: 36).background(.white.opacity(0.12), in: .capsule)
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
