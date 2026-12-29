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
    @Environment(AppSettings.self) private var settings
    var body: some View {
        HStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: 6) {
                Text(workout.activity.title).font(.headline)
                Text(workout.startedAt.formatted(.dateTime.weekday(.wide).day().month())).font(.subheadline).foregroundStyle(Color.forgeSecondary)
                Text(details).font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
                SourceBadge(workout: workout)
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
                    if let kcal = workout.activeKcal { StatTile(label: "kcal aktywne", value: "\(Int(kcal))") }
                    if let meters = workout.distanceMeters { StatTile(label: "dystans", value: settings.distance(meters)) }
                }
                .forgeCard()
                HeartRateCard(start: workout.startedAt, end: workout.endedAt, recorded: workout)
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

/// Heart rate and calories inside a FORGE workout, with the recording it came from.
struct SessionHealthCard: View {
    let workout: Workout
    @Environment(HealthSync.self) private var health
    @Query private var linked: [HealthWorkout]

    init(workout: Workout) {
        self.workout = workout
        let id: UUID? = workout.id
        _linked = Query(filter: #Predicate { $0.sessionID == id })
    }

    var body: some View {
        if health.isConnected, let end = workout.endedAt {
            HeartRateCard(start: workout.startedAt, end: end, recorded: linked.first, showsRecording: true)
        }
    }
}

struct HeartRateCard: View {
    let start: Date
    let end: Date
    let recorded: HealthWorkout?
    var showsRecording = false
    @Environment(HealthSync.self) private var health
    @State private var samples: [Sample]?

    private var average: Double? {
        recorded?.averageHeartRate ?? samples.flatMap { $0.isEmpty ? nil : $0.map(\.value).reduce(0, +) / Double($0.count) }
    }
    private var maximum: Double? { recorded?.maxHeartRate ?? samples?.map(\.value).max() }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("Tętno").font(.forgeTitle).accessibilityAddTraits(.isHeader)
            if let average, let maximum {
                HStack(alignment: .top) {
                    StatTile(label: "średnie", value: "\(Int(average.rounded()))")
                    StatTile(label: "najwyższe", value: "\(Int(maximum.rounded()))")
                    if showsRecording, let kcal = recorded?.activeKcal { StatTile(label: "kcal aktywne", value: "\(Int(kcal))") }
                }
            }
            if let samples {
                if samples.count > 1 {
                    HeartRateChart(samples: Trends.downsampled(samples, to: 160))
                } else if average == nil {
                    Text("Apple Zdrowie nie ma tętna z tego treningu. Zapisuje je na przykład Apple Watch lub pas na klatkę piersiową.")
                        .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            if showsRecording, let recorded { SourceBadge(workout: recorded) }
        }
        .forgeCard()
        .task(id: health.lastSync) { samples = await health.heartRate(from: start, to: end) }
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
