import SwiftUI
import SwiftData
import ForgeCore

struct ProgressScreen: View {
    private enum Page: String, CaseIterable, Identifiable {
        case body = "Ciało", strength = "Siła", training = "Trening", activity = "Ruch", food = "Dieta"
        var id: String { rawValue }
    }
    @State private var page = Page.body
    @State private var range = TimeRange.quarter
    @Environment(AppRouter.self) private var router

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                HeadlineCard()
                PageTabs(pages: Page.allCases.map { ($0, $0.rawValue) }, selection: $page)
                switch page {
                case .body: BodyProgress(range: range)
                case .strength: StrengthProgress(range: range)
                case .training: TrainingProgress(range: range)
                case .activity: ActivityProgress(range: range)
                case .food: NutritionProgress(range: range)
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        // The card of the last record on Start leads here.
        .onChange(of: router.showsStrength, initial: true) {
            guard router.showsStrength else { return }
            (page, router.showsStrength) = (.strength, false)
        }
        .navigationTitle("Postępy")
        .toolbar {
            Menu {
                Picker("Okres", selection: $range.animation(Motion.change)) { ForEach(TimeRange.allCases) { Text($0.name).tag($0) } }
            } label: {
                HStack(spacing: 4) {
                    Text(range.name)
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                }
                .font(.subheadline.weight(.medium))
            }
            .tint(Color.forgeAccentText)
            .accessibilityLabel("Okres wykresów: \(range.name)")
            .accessibilityIdentifier("chartRange")
        }
    }
}

extension TimeRange {
    var name: String {
        switch self {
        case .week: "7 dni"
        case .month: "30 dni"
        case .quarter: "90 dni"
        case .halfYear: "6 miesięcy"
        case .year: "Rok"
        case .all: "Całość"
        }
    }
}

/// What changed, in one sentence. A tap opens the month.
private struct HeadlineCard: View {
    @Environment(AgentStore.self) private var agent
    @Environment(WorkoutStore.self) private var store
    var body: some View {
        GrowingLink { MonthSummaryView() } label: {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack {
                    Text("Ostatnie tygodnie").font(.forgeLabel).foregroundStyle(Color.forgeAccentText)
                    Spacer()
                    Text("Podsumowanie miesiąca").font(.footnote).foregroundStyle(Color.forgeSecondary)
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                Text(agent.snapshot.map(ProgressHeadline.text) ?? " ").font(.title3.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .forgeCard()
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .accessibilityIdentifier("monthSummary")
        .task(id: store.sessions.map(\.id)) { await agent.refresh() }
    }
}

private struct BodyProgress: View {
    let range: TimeRange
    @Query(sort: \BodyMeasurement.date) private var all: [BodyMeasurement]
    @Environment(AppSettings.self) private var settings
    @State private var adding: MeasurementKind?

    var body: some View {
        let start = range.start(from: .now) ?? .distantPast
        ProgressLinkCard(icon: "figure.stand", title: "Mapa zmian", detail: "Praca, pomiary i zdjęcia z kilku miesięcy") { ChangeMapView() }.accessibilityIdentifier("changeMap")
        PhotosCard()
        BodyCompositionCard(range: range)
        ForEach([MeasurementKind.weight, .waist] + MeasurementKind.allCases.filter { k in k != .weight && k != .bodyFat && k != .waist && all.contains { $0.kind == k } }) { kind in
            let items = all.filter { $0.kind == kind }
            let samples = items.filter { $0.date >= start }.map { Sample(date: $0.date, value: settings.display($0.value, for: kind)) }
            VStack(alignment: .leading, spacing: Space.m) {
                HStack {
                    Text(kind.title).font(.forgeTitle)
                    Spacer()
                    if !items.isEmpty { NavigationLink("Lista") { MeasurementListView(kind: kind) }.font(.subheadline).tint(Color.forgeAccentText) }
                    Button { adding = kind } label: { Image(systemName: "plus").frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .tint(Color.forgeAccentText).accessibilityLabel("Dodaj pomiar: \(kind.title)")
                }
                if samples.isEmpty {
                    Text(items.isEmpty ? "Brak pomiarów. Dodaj pierwszy, a wykres pokaże trend." : "Brak pomiarów z tego okresu.")
                        .font(.subheadline).foregroundStyle(Color.forgeSecondary)
                } else {
                    TrendChart(samples: samples, smooth: true, previous: range.previous(of: items.map { Sample(date: $0.date, value: settings.display($0.value, for: kind)) }), format: { "\(NumberText.short($0)) \(settings.unit(for: kind))" })
                    if let change = Trends.change(samples, since: nil) {
                        Text("Zmiana trendu: \(change < 0 ? "−" : "+")\(NumberText.short(abs(change))) \(settings.unit(for: kind))")
                            .font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                }
            }
            .forgeCard()
        }
        Menu {
            ForEach(MeasurementKind.allCases) { kind in Button(kind.title) { adding = kind } }
        } label: { Label("Dodaj inny pomiar", systemImage: "plus") }
            .buttonStyle(.forgeSecondary)
            .sheet(item: $adding) { AddMeasurementView(kind: $0) }
    }
}

struct MeasurementListView: View {
    let kind: MeasurementKind
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutStore.self) private var store
    @Query private var items: [BodyMeasurement]

    init(kind: MeasurementKind) {
        self.kind = kind
        let raw = kind.rawValue
        _items = Query(filter: #Predicate { $0.kindRaw == raw }, sort: \.date, order: .reverse)
    }

    var body: some View {
        List {
            ForEach(items) { item in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.date.formatted(.dateTime.day().month().year()))
                        if item.healthUUID != nil { Text("Apple Zdrowie").font(.footnote).foregroundStyle(Color.forgeSecondary) }
                    }
                    Spacer()
                    Text("\(NumberText.short(settings.display(item.value, for: kind))) \(settings.unit(for: kind))").monospacedDigit().foregroundStyle(Color.forgeSecondary)
                }
                .listRowBackground(Color.forgeCard)
                // Values from Apple Health can only be removed there. They would come back with the next sync.
                .deleteDisabled(item.healthUUID != nil)
            }
            .onDelete { offsets in
                for i in offsets { context.delete(items[i]) }
                store.save()
                if kind == .weight { store.rebuildHistory() }
            }
        }
        .forgeScreen()
        .navigationTitle(kind.title)
        .toolbar { EditButton() }
    }
}

struct AddMeasurementView: View {
    let kind: MeasurementKind
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutStore.self) private var store
    @State private var value = 0.0
    @State private var date = Date.now
    @State private var error: String?
    @FocusState private var focused: Bool

    private var stored: Double { settings.stored(value, for: kind) }
    private var isValid: Bool { kind.validRange.contains(stored) }

    var body: some View {
        NavigationStack {
            ForgeForm {
                HStack(alignment: .firstTextBaseline) {
                    NumberField(label: kind.title, value: value, placeholder: "0", decimals: 1, maximum: 999) { value = $0 }
                        .font(.forgeHero).focused($focused).accessibilityIdentifier("measurement")
                    Text(settings.unit(for: kind)).font(.forgeNumber).foregroundStyle(Color.forgeSecondary)
                }
                DatePicker("Data", selection: $date, in: ...Date.now, displayedComponents: .date)
                if let error { Text(error).font(.footnote).foregroundStyle(Color.forgeDanger) }
                if value > 0, !isValid {
                    Text("Podaj wartość od \(limit(kind.validRange.lowerBound)) do \(limit(kind.validRange.upperBound)) \(settings.unit(for: kind)).")
                        .font(.footnote).foregroundStyle(Color.forgeDanger)
                }
            }
            .forgeScreen()
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Zapisz", action: save).disabled(!isValid) }
            }
            .onAppear { focused = true }
        }
        .tint(Color.forgeAccentText)
        .presentationDetents([.medium])
    }

    private func limit(_ v: Double) -> String { NumberText.short(settings.display(v, for: kind), decimals: 0) }

    private func save() {
        do {
            try MeasurementStore(context: context).save(stored, kind: kind, date: date)
            if kind == .weight { store.rebuildHistory() }
            dismiss()
        } catch { self.error = "Nie udało się zapisać pomiaru. \(error.localizedDescription)" }
    }
}

private struct StrengthProgress: View {
    let range: TimeRange
    @Environment(WorkoutStore.self) private var store
    @Query(sort: \PersonalRecord.date, order: .reverse) private var records: [PersonalRecord]
    @State private var slug: String?

    private struct Trained: Identifiable {
        var id: String
        var name: String
        var kind: ExerciseKind
        var fraction: Double
        var count: Int
    }
    /// Exercises with history, most often trained first.
    private var trained: [Trained] {
        var out: [String: Trained] = [:]
        for e in store.sessions.flatMap(\.exercises) where !e.workingSets.isEmpty {
            out[e.exerciseID, default: .init(id: e.exerciseID, name: e.name, kind: e.kind, fraction: e.bodyweightFraction, count: 0)].count += 1
        }
        return out.values.sorted { ($1.count, $0.name) < ($0.count, $1.name) }
    }

    var body: some View {
        let list = trained
        PartLevelCard()
        if let current = list.first(where: { $0.id == slug }) ?? list.first {
            Picker("Ćwiczenie", selection: Binding(get: { current.id }, set: { slug = $0 })) {
                ForEach(list) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.navigationLink)
            .forgeCard(padding: Space.m)
            StrengthProgressCard(slug: current.id, kind: current.kind, bodyweightFraction: current.fraction, range: range).id(current.id)
            let shown = records.filter { $0.date >= (range.start(from: .now) ?? .distantPast) }
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Rekordy", detail: "\(shown.count)")
                if shown.isEmpty { Text("Rekord pojawi się, gdy pobijesz wynik z wcześniejszego treningu.").font(.subheadline).foregroundStyle(Color.forgeSecondary) }
                ForEach(shown.prefix(20)) { RecordRow(record: $0, showsDate: true) }
            }
            .forgeCard()
        } else {
            EmptyCard(icon: "chart.line.uptrend.xyaxis", title: "Brak danych o sile", message: "Wykresy ćwiczeń pojawią się po pierwszym treningu.")
        }
    }
}

/// Minutes of cardio per week, and whether the same time takes one further than before.
private struct CardioProgress: View {
    let sessions: [SessionRecord]
    let weeks: Int
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let goal = settings.values.weeklyCardioMinutes, speeds = CardioTrend.speeds(sessions)
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Cardio w tygodniu", detail: "cel: \(goal) min")
            BarSeriesChart(bars: CardioTrend.weeklyMinutes(sessions, weeks: weeks, now: .now).map { .init(date: $0.date, value: $0.value) }, goal: Double(goal)) { "\(Int($0)) min" }
        }
        .forgeCard()
        if !speeds.isEmpty {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Tempo cardio", detail: "\(settings.distanceUnit)/h, średnio")
                ForEach(speeds.prefix(5)) { row($0) }
            }
            .forgeCard()
        }
    }

    private func row(_ speed: CardioTrend.Speed) -> some View {
        let now = settings.displayDistance(speed.meters(in: 3600)), change = speed.before.map { now - settings.displayDistance($0 * 3600) }
        let minutes = 20.0 * 60
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(speed.name).font(.subheadline.weight(.medium))
                Text("20 min to teraz \(settings.distance(speed.meters(in: minutes)))" + (speed.before.map { ", wcześniej \(settings.distance($0 * minutes))" } ?? ""))
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(NumberText.short(now)).font(.headline).monospacedDigit()
                if let change {
                    Text("\(change < 0 ? "−" : "+")\(NumberText.short(abs(change)))").font(.footnote).monospacedDigit()
                        .foregroundStyle(change > 0 ? Color.forgeAccentText : Color.forgeSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct TrainingProgress: View {
    let range: TimeRange
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Query private var profiles: [UserProfile]

    var body: some View {
        let sessions = store.sessions(from: range.start(from: .now))
        if sessions.isEmpty {
            EmptyCard(icon: "calendar", title: "Brak treningów z tego okresu", message: "Wybierz dłuższy okres albo zapisz trening.")
        } else {
            let calendar = Calendar.current
            let oldest = sessions.map(\.date).min() ?? .now
            let weeks = min(52, max(4, (calendar.dateComponents([.weekOfYear], from: range.start(from: .now) ?? oldest, to: .now).weekOfYear ?? 0) + 1))
            let counts = Trends.weeklyCounts(sessions.map(\.date), weeks: weeks, now: .now)
            let totals = sessions.map(StrengthAnalytics.totals)
            HStack(alignment: .top) {
                StatTile(label: "treningi", value: "\(sessions.count)")
                StatTile(label: "serie", value: "\(totals.map(\.sets).reduce(0, +))")
                StatTile(label: "powtórzenia", value: "\(totals.map(\.reps).reduce(0, +))")
            }
            .forgeCard()
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Treningi w tygodniu", detail: "cel: \(profiles.first?.weeklyWorkoutGoal ?? 3)")
                BarSeriesChart(bars: Trends.weeklyCounts(sessions.towardGoal.map(\.date), weeks: weeks, now: .now).map { .init(date: $0.week, value: Double($0.count)) }, goal: Double(profiles.first?.weeklyWorkoutGoal ?? 3)) { Plural.workouts(Int($0)) }
            }
            .forgeCard()
            CrewCard()
            if totals.contains(where: { $0.cardioSeconds > 0 }) { CardioProgress(sessions: sessions, weeks: weeks) }
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Objętość w tygodniu", detail: settings.values.weightUnit.rawValue)
                BarSeriesChart(bars: counts.map { week, _ in
                    let end = calendar.date(byAdding: .weekOfYear, value: 1, to: week) ?? week
                    let kg = store.sessions(from: week, to: end).map { StrengthAnalytics.totals($0).volumeKg }.reduce(0, +)
                    return .init(date: week, value: settings.values.weightUnit.fromKg(kg))
                }) { "\(Int($0).formatted()) \(settings.values.weightUnit.rawValue)" }
            }
            .forgeCard()
            NavigationLink { TrainingStatisticsView(range: range) } label: { Label("Statystyki treningu", systemImage: "chart.line.uptrend.xyaxis") }.buttonStyle(.forgeSecondary)
            NavigationLink { VolumeAnalysisView() } label: { Label("Analiza objętości i proporcji", systemImage: "chart.bar") }.buttonStyle(.forgeSecondary)
            NavigationLink { WeeklyMusclesView() } label: { Label("Zobacz mapę mięśni", systemImage: "figure.stand") }.buttonStyle(.forgeSecondary)
        }
    }
}
