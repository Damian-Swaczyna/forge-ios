import SwiftUI
import SwiftData
import ForgeCore

/// A row that opens another screen of the progress tab.
struct ProgressLinkCard<Destination: View>: View {
    let icon: String
    let title: String
    let detail: String
    @ViewBuilder let destination: () -> Destination
    var body: some View {
        NavigationLink(destination: destination) {
            HStack(spacing: Space.l) {
                Image(systemName: icon).font(.title2).foregroundStyle(Color.forgeAccentText).frame(width: 32).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(Color.forgeSecondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Color.forgeSecondary).accessibilityHidden(true)
            }
            .forgeCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Months of training on one screen: the work, the measurements, the first and the last photo.
struct ChangeMapView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Query(sort: \BodyMeasurement.date) private var measurements: [BodyMeasurement]
    @Query(sort: \ProgressPhoto.date) private var photos: [ProgressPhoto]
    @State private var months = 3
    @State private var map: ChangeMap?

    private struct Input: Hashable { var months: Int, workouts: Int }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                HStack(spacing: Space.s) {
                    ForEach([(3, "3 miesiące"), (6, "6 miesięcy"), (12, "Rok")], id: \.0) { value, title in Chip(title: title, isOn: months == value) { months = value } }
                }
                if let map {
                    work(map)
                    girths(map)
                    pictures(map)
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Mapa zmian")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Input(months: months, workouts: store.sessions.count)) {
            map = ChangeMap(sessions: store.sessions, months: months, now: .now, weighting: settings.values.weighting)
        }
    }

    @ViewBuilder private func work(_ map: ChangeMap) -> some View {
        if map.workouts == 0 {
            EmptyCard(icon: "dumbbell", title: "Brak treningów z tego okresu", message: "Wybierz dłuższy okres albo zapisz trening.")
        } else {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Praca", detail: Plural.workouts(map.workouts))
                MuscleStage(intensities: map.intensities(full: settings.values.primaryIntensity), height: 260)
                VStack(spacing: Space.s) {
                    ForEach(map.parts) { part in
                        HStack {
                            Text(part.part.title)
                            Spacer()
                            Text(Plural.sets(part.sets)).monospacedDigit().foregroundStyle(part.sets == 0 ? Color.forgeSecondary : Color.forgeAccentText)
                        }
                        .font(.subheadline)
                        .accessibilityElement(children: .combine)
                    }
                }
                Text("Jasność porównuje partie między sobą. To liczba serii, nie wielkość mięśni.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .forgeCard()
            .accessibilityIdentifier("changeWork")
        }
    }

    private func girths(_ map: ChangeMap) -> some View {
        let changes = MeasurementKind.allCases.compactMap { kind -> (kind: MeasurementKind, change: ChangeMap.Change)? in
            let samples = measurements.filter { $0.kind == kind }.map { Sample(date: $0.date, value: settings.display($0.value, for: kind)) }
            return map.change(kind.title, samples).map { (kind, $0) }
        }
        return VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Pomiary", detail: "pierwszy i ostatni")
            if changes.isEmpty { Text("Potrzebne są dwa pomiary z tego okresu, na przykład talii albo ramienia.").font(.subheadline).foregroundStyle(Color.forgeSecondary) }
            ForEach(changes, id: \.kind) { kind, change in
                let unit = settings.unit(for: kind), difference = change.difference
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.title).font(.subheadline.weight(.medium))
                        Text("\(NumberText.short(change.first.value)) → \(NumberText.short(change.last.value)) \(unit)").font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                    Spacer()
                    Text(abs(difference) < 0.05 ? "bez zmian" : "\(difference < 0 ? "−" : "+")\(NumberText.short(abs(difference))) \(unit)").font(.headline)
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
            }
        }
        .forgeCard()
    }

    @ViewBuilder private func pictures(_ map: ChangeMap) -> some View {
        // Two photos can only be compared in the same pose.
        let own = photos.filter { $0.date >= map.start }
        let pose = PhotoPose.allCases.first { pose in own.count { $0.pose == pose } > 1 }
        let same = own.filter { $0.pose == pose }
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Zdjęcia", detail: pose?.title.lowercased())
            if let first = same.first, let last = same.last, first.id != last.id {
                NavigationLink { ProgressPhotosView() } label: {
                    HStack(spacing: Space.m) {
                        PhotoTile(photo: first, caption: first.date.formatted(.dateTime.day().month().year()))
                        PhotoTile(photo: last, caption: last.date.formatted(.dateTime.day().month().year()))
                    }
                }
                .buttonStyle(.plain)
            } else {
                Text("Potrzebne są dwa zdjęcia z tego okresu w tym samym ujęciu.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                NavigationLink { ProgressPhotosView() } label: { Label("Zdjęcia sylwetki", systemImage: "camera") }.buttonStyle(.forgeSecondary)
            }
        }
        .forgeCard()
    }
}

/// Own progress of each part of the body, in levels.
struct PartLevelView: View {
    let levels: [PartLevel]
    @Environment(AppSettings.self) private var settings

    private var intensities: [MuscleGroup: Double] {
        let top = Double(levels.map(\.level).max() ?? 1)
        return levels.reduce(into: [:]) { out, level in for muscle in level.part.muscles { out[muscle] = settings.values.primaryIntensity * (0.25 + 0.75 * Double(level.level) / top) } }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                MuscleStage(intensities: intensities, height: 300)
                VStack(alignment: .leading, spacing: Space.l) {
                    ForEach(levels) { level in
                        VStack(alignment: .leading, spacing: Space.s) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(level.part.title).font(.headline)
                                Spacer()
                                Text("Poziom \(level.level)").font(.headline)
                                Text(percent(level.gain)).font(.subheadline).foregroundStyle(level.gain > 0 ? Color.forgeAccentText : Color.forgeSecondary)
                            }
                            .monospacedDigit()
                            ProgressBar(value: level.progress)
                            Text(level.exercises.joined(separator: ", ")).font(.footnote).foregroundStyle(Color.forgeSecondary)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("partLevel")
                    }
                }
                .forgeCard()
                let missing = BodyPart.allCases.filter { part in !levels.contains { $0.part == part } }
                if !missing.isEmpty {
                    Text("Jeszcze bez poziomu: \(missing.map { $0.title.lowercased() }.joined(separator: ", ")). Potrzeba co najmniej \(PartLevel.minimumWorkouts) treningów z tym samym ćwiczeniem na tej samej maszynie.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
                Text("Poziom rośnie co 3% siły ponad Twoje pierwsze trzy treningi, a pasek pokazuje drogę do następnego. Nie porównuje Cię z innymi ludźmi.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Poziom partii")
        .navigationBarTitleDisplayMode(.inline)
    }
    private func percent(_ gain: Double) -> String {
        let value = Int((gain * 100).rounded())
        return value == 0 ? "bez zmian" : "\(value < 0 ? "−" : "+")\(abs(value))%"
    }
}

/// The way there, with the best parts already in it. Not shown before there is a level.
struct PartLevelCard: View {
    @Environment(WorkoutStore.self) private var store
    @State private var levels: [PartLevel] = []
    var body: some View {
        VStack(spacing: 0) {
            if !levels.isEmpty {
                ProgressLinkCard(icon: "chart.bar.fill", title: "Poziom partii", detail: levels.prefix(3).map { "\($0.part.title) \($0.level)" }.joined(separator: " · ")) { PartLevelView(levels: levels) }
                    .accessibilityIdentifier("partLevels")
            }
        }
        .task(id: store.sessions.count) { levels = PartLevel.all(store.sessions) }
    }
}
