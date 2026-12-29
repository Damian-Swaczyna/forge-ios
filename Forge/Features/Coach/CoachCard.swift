import SwiftUI
import SwiftData
import ForgeCore

/// Recommendations after the latest workout: today's food and sleep, balance between muscles, and what to lift next time.
struct CoachCard: View {
    let session: SessionRecord
    @Environment(WorkoutStore.self) private var store
    @Environment(HealthSync.self) private var health
    @Environment(AppSettings.self) private var settings
    @Query private var meals: [Meal]
    @Query private var profiles: [UserProfile]
    @State private var sleepHours: Double?

    init(session: SessionRecord) {
        self.session = session
        let day = DayKey.key(for: session.date)
        _meals = Query(filter: #Predicate { $0.dayKey == day })
    }

    private var isToday: Bool { Calendar.current.isDateInToday(session.date) }
    private var advice: [Advice] {
        // "Eat more today" makes no sense for a workout from last week.
        guard isToday else { return [] }
        let eaten = meals.map(\.total).reduce(Macros(), +)
        var context = Coach.Context(now: .now, history: store.sessions, eaten: eaten.kcal > 0 ? eaten : nil, target: profiles.first?.targets ?? Macros(),
                                    sleepHours: sleepHours, weighting: settings.values.weighting, weeklySetTarget: settings.values.weeklySetTarget)
        context.isProteinIncomplete = isProteinIncomplete
        return Coach.advice(context)
    }
    private var isProteinIncomplete: Bool { meals.contains { $0.gaps(.protein) > 0 } }
    private var steps: [NextStep] {
        var seen = Set<String>()
        return session.exercises.filter { seen.insert($0.exerciseID).inserted }.compactMap { store.nextStep(for: $0.exerciseID, after: session) }
    }

    var body: some View {
        let advice = advice, steps = steps
        VStack(alignment: .leading, spacing: Space.l) {
            SectionTitle(title: "Zalecenia")
            ForEach(advice) { item in
                HStack(alignment: .top, spacing: Space.m) {
                    Image(systemName: icon(item.topic)).font(.title3).foregroundStyle(Color.forgeAccentText).frame(width: 30).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.subheadline.weight(.semibold))
                        Text(item.reason).font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if isToday, let missing { Text(missing).font(.footnote).foregroundStyle(Color.forgeSecondary) }
            if !steps.isEmpty {
                VStack(alignment: .leading, spacing: Space.m) {
                    Text("Następnym razem").font(.headline).accessibilityAddTraits(.isHeader)
                    ForEach(steps, id: \.exerciseID) { step in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline) {
                                Image(systemName: icon(step.action)).foregroundStyle(Color.forgeAccentText).accessibilityHidden(true)
                                Text(step.name).font(.subheadline)
                                Spacer()
                                Text(settings.describe(step)).font(.subheadline.weight(.semibold)).monospacedDigit()
                            }
                            Text(step.reason).font(.footnote).foregroundStyle(Color.forgeSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Text("Wskazówki treningowe, a nie porada medyczna. Przy bólu przerwij ćwiczenie.").font(.caption).foregroundStyle(Color.forgeSecondary)
        }
        .forgeCard()
        .task(id: health.lastSync) { sleepHours = isToday ? await health.sleepHours(before: session.date) : nil }
    }

    /// Says which advice is missing for lack of data.
    private var missing: String? {
        var parts: [String] = []
        if meals.allSatisfy({ $0.total.kcal <= 0 }) { parts.append("posiłków zapisanych dzisiaj") } else if (profiles.first?.targetProtein ?? 0) <= 0 { parts.append("celu białka w profilu") } else if isProteinIncomplete { parts.append("białka w części dzisiejszych produktów") }
        if sleepHours == nil { parts.append("snu z Apple Zdrowia") }
        return parts.isEmpty ? nil : "Bez rady, bo brakuje danych: \(parts.joined(separator: ", "))."
    }

    private func icon(_ topic: Advice.Topic) -> String {
        switch topic {
        case .protein: "fish"
        case .calories: "fork.knife"
        case .sleep: "bed.double"
        case .progression: "chart.line.uptrend.xyaxis"
        case .muscles: "figure.stand"
        case .rest: "pause.circle"
        }
    }
    private func icon(_ action: NextStep.Action) -> String {
        switch action {
        case .addWeight, .addReps, .lessHelp, .addTime: "arrow.up"
        case .keep: "equal"
        case .lighter: "arrow.down"
        }
    }
}
