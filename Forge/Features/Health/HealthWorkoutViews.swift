import Charts
import SwiftUI
import SwiftData
import ForgeCore

extension HealthActivity {
    var icon: String {
        switch self {
        case .strength: "figure.strengthtraining.traditional"
        case .core: "figure.core.training"
        case .hiit: "figure.highintensity.intervaltraining"
        case .running: "figure.run"
        case .walking: "figure.walk"
        case .cycling: "figure.outdoor.cycle"
        case .swimming: "figure.pool.swim"
        case .rowing: "figure.rower"
        case .elliptical: "figure.elliptical"
        case .stairs: "figure.stairs"
        case .yoga: "figure.yoga"
        case .other: "figure.mixed.cardio"
        }
    }
}

/// Says where a workout came from.
struct SourceBadge: View {
    let workout: HealthWorkout
    var body: some View {
        Label(workout.sourceText, systemImage: workout.isFromWatch ? "applewatch" : "heart.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.forgeSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.forgeRaised, in: .capsule)
    }
}

/// An imported workout in the training history.
struct HealthWorkoutRow: View {
    let workout: HealthWorkout
    @Environment(HealthSync.self) private var health
    @Environment(AppSettings.self) private var settings
    var body: some View {
        HStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: 6) {
                Text(workout.activity.title).font(.headline)
                Text(workout.startedAt.formatted(.dateTime.weekday(.wide).day().month())).font(.subheadline).foregroundStyle(Color.forgeSecondary)
                Text(details).font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                SourceBadge(workout: workout)
                if health.ambiguous.contains(workout.healthUUID) { Label("Sprawdź połączenie z FORGE", systemImage: "link").font(.footnote).foregroundStyle(Color.forgeAccentText) }
            }
            Spacer(minLength: 0)
            Image(systemName: workout.activity.icon).font(.title).foregroundStyle(Color.forgeAccentText).frame(width: 56).accessibilityHidden(true)
        }
        .forgeCard(padding: Space.m)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
    private var details: String {
        ["\(Int(workout.duration / 60)) min", workout.distanceMeters.map(settings.distance), workout.activeKcal.map { "\(Int($0)) kcal" }]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

struct HealthWorkoutDetailView: View {
    let workout: HealthWorkout
    @Environment(AppSettings.self) private var settings
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text(workout.activity.title).font(.title.bold())
                    Text(workout.startedAt.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                        .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                    SourceBadge(workout: workout)
                }
                HStack(alignment: .top) {
                    StatTile(label: "czas", value: NumberText.duration(Int(workout.duration)))
                    if let kcal = workout.activeKcal { StatTile(label: "kcal aktywne", value: "\(Int(kcal.rounded()))") }
                    if let kcal = workout.totals.totalKcal { StatTile(label: "kcal razem", value: "\(Int(kcal.rounded()))") }
                    if let meters = workout.distanceMeters { StatTile(label: "dystans", value: settings.distance(meters)) }
                }
                .forgeCard()
                HeartRateCard(start: workout.startedAt, end: workout.endedAt, parts: [workout]) { EmptyView() }
                LinkCard(recording: workout)
                if workout.activity.canBeLifting {
                    Text("Apple Zdrowie nie przechowuje ćwiczeń, serii ani ciężarów, więc ten trening nie zmienia mapy mięśni.")
                        .font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Joins a recording with a FORGE workout by hand.
private struct LinkCard: View {
    let recording: HealthWorkout
    @Environment(HealthSync.self) private var health
    @Environment(\.dismiss) private var dismiss
    @Query private var candidates: [Workout]

    init(recording: HealthWorkout) {
        self.recording = recording
        let start = recording.startedAt.addingTimeInterval(-43_200), end = recording.endedAt.addingTimeInterval(43_200)
        _candidates = Query(filter: #Predicate { $0.endedAt != nil && $0.startedAt >= start && $0.startedAt < end }, sort: \.startedAt)
    }

    var body: some View {
        if !candidates.isEmpty {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Trening FORGE")
                Text(health.ambiguous.contains(recording.healthUUID) ? "To nagranie pasuje tylko częściowo albo do kilku treningów. Wybierz właściwy." : "Jeśli to ten sam trening, połącz go z seriami. W historii zostanie wtedy jeden wpis.")
                    .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                ForEach(candidates) { workout in
                    Button {
                        health.link(recording, to: workout)
                        dismiss()
                    } label: { Label("\(workout.name), \(workout.startedAt.formatted(.dateTime.hour().minute()))", systemImage: "link") }
                        .buttonStyle(.forgeSecondary)
                }
                if health.ambiguous.contains(recording.healthUUID) { Button("To osobny trening") { health.separate(recording) }.buttonStyle(.forgeSecondary) }
            }
            .forgeCard()
        }
    }
}

/// Heart rate and calories inside a FORGE workout, with the recordings they came from.
struct SessionHealthCard: View {
    let workout: Workout
    @Environment(HealthSync.self) private var health
    @Query private var linked: [HealthWorkout]
    @State private var showsLinks = false

    init(workout: Workout) {
        self.workout = workout
        let id: UUID? = workout.id
        _linked = Query(filter: #Predicate { $0.sessionID == id }, sort: \.startedAt)
    }

    var body: some View {
        if health.readsWorkouts, let end = workout.endedAt {
            HeartRateCard(start: workout.startedAt, end: end, parts: linked, showsRecording: true) { status(end) }
                .sheet(isPresented: $showsLinks) { RecordingPicker(workout: workout) }
                .task { await waitForRecording(end) }
        }
    }

    @ViewBuilder private func status(_ end: Date) -> some View {
        let status = health.linkStatus(isLinked: !linked.isEmpty)
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack {
                Label(status.title, systemImage: status.icon).font(.footnote.weight(.medium)).foregroundStyle(status == .linked ? Color.forgeAccentText : Color.forgeSecondary)
                Spacer(minLength: Space.s)
                Menu {
                    Button("Sprawdź ponownie", systemImage: "arrow.clockwise") { Task { await health.sync() } }.disabled(health.isSyncing)
                    Button("Zmień połączenie", systemImage: "link") { showsLinks = true }
                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("Połączenie z Apple Trening")
            }
            if case .failed(let text) = status {
                Text(text).font(.footnote).foregroundStyle(Color.forgeSecondary)
            } else if linked.isEmpty, Date.now.timeIntervalSince(end) < 3600 {
                Text("Nagranie z zegarka może dotrzeć kilka minut po zakończeniu treningu Apple.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
        }
    }

    /// Right after the workout, asks a few times, further apart each time.
    private func waitForRecording(_ end: Date) async {
        for pause in [15.0, 30, 60, 120] {
            guard linked.isEmpty, Date.now.timeIntervalSince(end) < 1800 else { return }
            try? await Task.sleep(for: .seconds(pause))
            guard !Task.isCancelled else { return }
            if linked.isEmpty { await health.sync() }
        }
    }
}

/// Lets the user say which recordings belong to a workout.
struct RecordingPicker: View {
    let workout: Workout
    @Environment(HealthSync.self) private var health
    @Environment(\.dismiss) private var dismiss
    @Query private var nearby: [HealthWorkout]

    init(workout: Workout) {
        self.workout = workout
        let start = Calendar.current.startOfDay(for: workout.startedAt), end = start.addingTimeInterval(2 * 86_400), early = start.addingTimeInterval(-86_400 / 2)
        _nearby = Query(filter: #Predicate { $0.startedAt >= early && $0.startedAt < end }, sort: \.startedAt)
    }

    var body: some View {
        NavigationStack {
            ForgeForm {
                Section {
                    if nearby.isEmpty { Text("Apple Zdrowie nie ma nagrań z tego dnia.").foregroundStyle(Color.forgeSecondary) }
                    ForEach(nearby) { row in
                        Toggle(isOn: Binding(get: { row.sessionID == workout.id }, set: { $0 ? health.link(row, to: workout) : health.separate(row) })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.activity.title)
                                Text("\(row.startedAt.formatted(.dateTime.day().month().hour().minute())), \(Int(row.duration / 60)) min, \(row.sourceText)").font(.footnote).foregroundStyle(Color.forgeSecondary)
                                if row.isDuplicate { Text("Pominięte, bo pokrywa się z innym nagraniem.").font(.footnote).foregroundStyle(Color.forgeSecondary) }
                            }
                        }
                        .tint(Color.forgeAccent)
                    }
                } footer: { Text("Serie zawsze pochodzą z FORGE. Z nagrania FORGE bierze tylko tętno, czas i kalorie. Nagrań, które się pokrywają, nie sumuje.") }
                if nearby.contains(where: { health.choice(for: $0) != nil }) {
                    Section { Button("Wróć do automatycznego łączenia") { for row in nearby { health.forgetChoice(for: row) } } }
                }
            }
            .forgeScreen()
            .navigationTitle("Nagrania z tego dnia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gotowe") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

extension AppleWorkoutStatus {
    var icon: String {
        switch self {
        case .notConnected: "heart.slash"
        case .notDetected: "applewatch.slash"
        case .detected: "applewatch.radiowaves.left.and.right"
        case .syncing: "arrow.triangle.2.circlepath"
        case .finished: "checkmark.circle"
        case .linked: "link"
        case .failed: "exclamationmark.triangle"
        }
    }
}

/// The watch side of the running workout: what Apple Health has passed on so far.
struct AppleWorkoutCard: View {
    let workout: Workout
    @Environment(HealthSync.self) private var health
    @Environment(WatchLink.self) private var watch
    @Environment(AppSettings.self) private var settings
    @State private var showsHealth = false

    var body: some View {
        Group {
            if health.readsWorkouts {
                TimelineView(.periodic(from: .now, by: 15)) { timeline in content(timeline.date) }
                    .task(id: workout.id) {
                        while !Task.isCancelled {
                            await health.refreshLive(since: workout.startedAt)
                            try? await Task.sleep(for: .seconds(20))
                        }
                    }
            } else if !health.isConnected, health.isAvailable, watch.status == .ready || watch.status == .notInstalled {
                Button { showsHealth = true } label: {
                    HStack {
                        Label("Połącz Apple Zdrowie, żeby widzieć tętno", systemImage: "applewatch").font(.subheadline)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote)
                    }
                    .foregroundStyle(Color.forgeSecondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .forgeCard(padding: Space.m)
            }
        }
        .sheet(isPresented: $showsHealth) {
            NavigationStack {
                AppleHealthView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Zamknij") { showsHealth = false } } }
            }
        }
    }

    private func content(_ now: Date) -> some View {
        let status = health.liveStatus(now: now)
        return VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Label(settings.values.recording.title, systemImage: "applewatch").font(.subheadline.weight(.semibold))
                Spacer()
                Button { showsHealth = true } label: { Image(systemName: "info.circle").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(Color.forgeSecondary).accessibilityLabel("Apple Zdrowie")
            }
            Label(status.title, systemImage: status.icon).font(.footnote).foregroundStyle(status == .detected ? Color.forgeAccentText : Color.forgeSecondary)
            if let live = health.live {
                let heart = live.currentHeartRate(now: now)
                if heart != nil || live.activeKcal != nil || live.finishedDuration != nil {
                    HStack(alignment: .top) {
                        if let heart { StatTile(label: "tętno, \(heart.date.formatted(.dateTime.hour().minute()))", value: "\(Int(heart.value.rounded()))") }
                        if let kcal = live.activeKcal { StatTile(label: "kcal aktywne", value: "\(Int(kcal.rounded()))") }
                        if let time = live.finishedDuration { StatTile(label: "czas nagrania", value: NumberText.duration(Int(time))) }
                    }
                }
            }
            switch status {
            case .detected: hint("Wniosek z częstych pomiarów tętna. iPhone nie pozwala zapytać wprost, czy trwa trening Apple.")
            case .notDetected: hint("Dane z zegarka docierają z opóźnieniem. Serie zapisują się także bez nich.")
            case .finished: hint("FORGE połączy nagranie z seriami, gdy zakończysz trening tutaj.")
            case .failed(let text): hint(text)
            case .notConnected, .syncing, .linked: EmptyView()
            }
        }
        .forgeCard(padding: Space.m)
    }
    private func hint(_ text: String) -> some View { Text(text).font(.footnote).foregroundStyle(Color.forgeSecondary).fixedSize(horizontal: false, vertical: true) }
}

struct HeartRateCard<Footer: View>: View {
    let start: Date
    let end: Date
    /// Recordings that don't overlap, oldest first.
    let parts: [HealthWorkout]
    var showsRecording = false
    @ViewBuilder let footer: () -> Footer
    @Environment(HealthSync.self) private var health
    @State private var samples: [Sample]?
    @State private var problem: String?

    var body: some View {
        let totals = HealthTotals(parts.map { .init(duration: $0.duration, activeKcal: $0.activeKcal, basalKcal: $0.basalKcal, averageHeartRate: $0.averageHeartRate, maxHeartRate: $0.maxHeartRate) })
        let average = totals.averageHeartRate ?? samples.flatMap { $0.isEmpty ? nil : $0.map(\.value).reduce(0, +) / Double($0.count) }
        let maximum = totals.maxHeartRate ?? samples?.map(\.value).max()
        VStack(alignment: .leading, spacing: Space.m) {
            Text("Tętno").font(.forgeTitle).accessibilityAddTraits(.isHeader)
            if average != nil || (showsRecording && totals.activeKcal != nil) {
                HStack(alignment: .top) {
                    if let average { StatTile(label: "średnie", value: "\(Int(average.rounded()))") }
                    if let maximum { StatTile(label: "najwyższe", value: "\(Int(maximum.rounded()))") }
                    if showsRecording, let kcal = totals.activeKcal { StatTile(label: "kcal aktywne", value: "\(Int(kcal.rounded()))") }
                    if showsRecording, let kcal = totals.totalKcal { StatTile(label: "kcal razem", value: "\(Int(kcal.rounded()))") }
                }
            }
            if showsRecording, parts.count > 1 {
                Text("Suma \(parts.count) części nagrania, razem \(NumberText.duration(Int(totals.duration))).\(totals.isKcalIncomplete ? " Jedna z części nie ma kalorii." : "")")
                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            if let problem {
                Text(problem).font(.subheadline).foregroundStyle(Color.forgeSecondary)
            } else if let samples {
                if samples.count > 1 {
                    HeartRateChart(samples: Trends.downsampled(samples, to: 160))
                } else if average == nil {
                    Text("Apple Zdrowie nie ma tętna z tego treningu. Zapisuje je na przykład Apple Watch lub pas na klatkę piersiową.")
                        .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            if showsRecording { ForEach(parts) { SourceBadge(workout: $0) } }
            footer()
        }
        .forgeCard()
        .task(id: "\(start)\(end)\(health.lastSync?.description ?? "")") {
            do {
                samples = try await health.heartRate(from: start, to: end)
                problem = nil
            } catch { problem = error.localizedDescription }
        }
    }
}

private struct HeartRateChart: View {
    let samples: [Sample]
    @State private var selectedDate: Date?

    private var selected: Sample? {
        selectedDate.flatMap { date in samples.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) } }
    }

    var body: some View {
        let values = samples.map(\.value)
        let low = max(0, (values.min() ?? 60) - 10), high = (values.max() ?? 180) + 10
        VStack(alignment: .leading, spacing: Space.s) {
            Text(selected.map { "\($0.date.formatted(.dateTime.hour().minute())): \(Int($0.value.rounded())) ud./min" } ?? "ud./min")
                .font(.forgeLabel).monospacedDigit().foregroundStyle(Color.forgeSecondary)
            Chart {
                ForEach(samples, id: \.self) { point in
                    LineMark(x: .value("Czas", point.date), y: .value("Tętno", point.value))
                        .foregroundStyle(Color.forgeAccentText)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
                ForEach(selected.map { [$0] } ?? [], id: \.self) { point in
                    RuleMark(x: .value("Czas", point.date)).foregroundStyle(Color.forgeSecondary.opacity(0.5))
                    PointMark(x: .value("Czas", point.date), y: .value("Tętno", point.value)).foregroundStyle(Color.forgeText).symbolSize(90)
                }
            }
            .chartYScale(domain: low...high)
            .chartXSelection(value: $selectedDate)
            .chartXAxis {
                AxisMarks(preset: .aligned, values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.hour().minute()).foregroundStyle(Color.forgeSecondary)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(Color.forgeStroke)
                    AxisValueLabel().foregroundStyle(Color.forgeSecondary)
                }
            }
            .frame(height: 180)
        }
    }
}
