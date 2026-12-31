import SwiftUI
import ForgeCore

/// A picture of a finished workout for friends. Weights stay out of it until they are switched on.
struct SharePictureView: View {
    let workout: Workout
    let session: SessionRecord
    let records: Int
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var showsWeights = false
    @State private var picture: UIImage?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Space.l) {
                    Group {
                        if let picture {
                            Image(uiImage: picture).resizable().scaledToFit().clipShape(.rect(cornerRadius: Space.radius))
                                .overlay(RoundedRectangle(cornerRadius: Space.radius).strokeBorder(Color.forgeStroke))
                                .accessibilityLabel("Podgląd obrazka: \(workout.name)").accessibilityIdentifier("sharePreview")
                        } else { ProgressView().frame(height: 400) }
                    }
                    Toggle(isOn: $showsWeights) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pokaż ciężary")
                            Text("Objętość i najlepsza seria ćwiczeń").font(.footnote).foregroundStyle(Color.forgeSecondary)
                        }
                    }
                    .forgeCard()
                    .accessibilityIdentifier("shareWeights")
                    if let picture {
                        let image = Image(uiImage: picture)
                        ShareLink(item: image, preview: SharePreview(workout.name, image: image)) { Label("Wyślij obrazek", systemImage: "square.and.arrow.up") }
                            .buttonStyle(.forgePrimary).accessibilityIdentifier("sendPicture")
                    }
                    Text("Obrazek powstaje na tym iPhonie. Trafi tylko tam, gdzie go wyślesz.").font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                .padding(Space.l)
            }
            .forgeScreen()
            .navigationTitle("Obrazek z treningu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } } }
            .task(id: showsWeights) { picture = Self.render(card) }
        }
        .tint(Color.forgeAccentText)
    }

    private var card: WorkoutPicture {
        let totals = StrengthAnalytics.totals(session)
        return WorkoutPicture(
            name: workout.name, date: workout.startedAt.formatted(.dateTime.day().month(.wide).year()),
            intensities: settings.highlighter.byRole(MuscleAnalytics.loads([session], weighting: settings.values.weighting)),
            numbers: numbers(totals), lines: showsWeights ? weights(totals) : [])
    }
    private func numbers(_ totals: SessionTotals) -> [WorkoutPicture.Line] {
        var out = [WorkoutPicture.Line(name: "czas", value: "\(max(1, Int(workout.duration / 60))) min")]
        if totals.sets > 0 { out.append(.init(name: Plural.form(totals.sets, "seria", "serie", "serii"), value: "\(totals.sets)")) }
        if totals.cardioSeconds > 0 { out.append(.init(name: "cardio", value: "\(totals.cardioSeconds / 60) min")) }
        if records > 0 { out.append(.init(name: Plural.form(records, "rekord", "rekordy", "rekordów"), value: "\(records)")) }
        return out
    }
    private func weights(_ totals: SessionTotals) -> [WorkoutPicture.Line] {
        let best = session.exercises.compactMap { exercise -> WorkoutPicture.Line? in
            guard exercise.kind == .weighted, let set = exercise.workingSets.max(by: { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }) else { return nil }
            return .init(name: exercise.name, value: settings.describe(set, kind: exercise.kind))
        }
        return [.init(name: "Objętość", value: settings.volume(totals.volumeKg))] + best.prefix(4)
    }

    /// 1080 pixels wide, which is what most apps show.
    static func render(_ card: WorkoutPicture) -> UIImage? {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

/// Always dark and always the same size, whatever the settings of the phone are.
struct WorkoutPicture: View {
    struct Line { var name: String, value: String }
    let name: String
    let date: String
    let intensities: [MuscleGroup: Double]
    let numbers: [Line]
    let lines: [Line]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("FORGE").font(.system(size: 15, weight: .heavy)).kerning(1.5).foregroundStyle(Color.stageAccent)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 27, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
                Text(date).font(.system(size: 15)).foregroundStyle(.white.opacity(0.6))
            }
            HStack(spacing: 8) { ForEach(BodySide.allCases) { MuscleFigure(side: $0, intensities: intensities).frame(maxWidth: .infinity) } }
                .frame(height: 300)
                .padding(.vertical, 14)
                .background(StageBackground())
            HStack(alignment: .top) {
                ForEach(Array(numbers.enumerated()), id: \.offset) { _, number in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(number.value).font(.system(size: 22, weight: .bold).width(.expanded)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(number.name).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !lines.isEmpty {
                VStack(spacing: 7) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        HStack {
                            Text(line.name).lineLimit(1)
                            Spacer()
                            Text(line.value).fontWeight(.semibold).fixedSize()
                        }
                        .font(.system(size: 14))
                    }
                }
                .padding(.top, 2)
            }
        }
        .monospacedDigit()
        .foregroundStyle(.white)
        .padding(22)
        .frame(width: 360)
        .background(Color.stageBottom)
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
    }
}
