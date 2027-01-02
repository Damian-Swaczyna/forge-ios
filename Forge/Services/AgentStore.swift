import Foundation
import Observation
import SwiftData
import ForgeCore

/// Hands the database to the rules in ForgeCore and keeps their answer for the screens. It never sends anything anywhere,
/// and it never changes a workout, a meal or a goal.
@MainActor @Observable
final class AgentStore {
    private(set) var report: AgentReport?
    private(set) var snapshot: AgentSnapshot?
    private(set) var isLoading = false
    /// Reading failed, which is something else than having no data.
    private(set) var problem: String?

    private let workouts: WorkoutStore
    private let settings: AppSettings
    private let health: HealthSync
    @ObservationIgnored private var generation = 0

    init(workouts: WorkoutStore, settings: AppSettings, health: HealthSync) {
        self.workouts = workouts
        self.settings = settings
        self.health = health
    }

    /// Works everything out again. Sleep is read from Apple Health each time and not stored.
    func refresh(now: Date = .now) async {
        generation += 1
        let number = generation
        isLoading = true
        var sleep: [TracedSample] = []
        var problem: String?
        do { sleep = try await health.sleepNights(days: 28, now: now).map { TracedSample(date: $0.date, value: $0.value, source: .appleHealth) } } catch { problem = "Nie udało się odczytać snu. \(error.localizedDescription)" }
        // A newer call has more recent data.
        guard number == generation else { return }
        do {
            let new = try makeSnapshot(now: now, sleep: sleep)
            snapshot = new
            report = AgentReport(new)
        } catch { problem = "Nie udało się odczytać danych. \(error.localizedDescription)" }
        self.problem = problem
        isLoading = false
    }

    func makeSnapshot(now: Date = .now, sleep: [TracedSample] = []) throws -> AgentSnapshot {
        let context = workouts.context
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -70, to: calendar.startOfDay(for: now)) ?? now
        let profile = try context.fetch(FetchDescriptor<UserProfile>()).first

        let first = DayKey.key(for: start)
        let meals = try context.fetch(FetchDescriptor<Meal>(predicate: #Predicate { $0.dayKey >= first })).filter { !$0.orderedEntries.isEmpty }
        let food = Dictionary(grouping: meals, by: \.dayKey).compactMap { key, meals in
            DayKey.date(from: key).map { day in
                AgentSnapshot.FoodDay(date: day, meals: meals.map(\.total), unknown: Set(Nutrient.allCases.filter { nutrient in meals.contains { $0.gaps(nutrient) > 0 } }))
            }
        }

        var body: [MeasurementKind: [TracedSample]] = [:]
        for row in try context.fetch(FetchDescriptor<BodyMeasurement>(sortBy: [SortDescriptor(\.date)])) {
            guard let kind = MeasurementKind(rawValue: row.kindRaw) else { continue }
            body[kind, default: []].append(TracedSample(date: row.date, value: row.value, source: row.healthUUID == nil ? .manual : .appleHealth))
        }
        let resting = HealthMetricKind.restingHeartRate.rawValue
        let heart = try context.fetch(FetchDescriptor<HealthMetric>(predicate: #Predicate { $0.typeRaw == resting && $0.startDate >= start }))
        let exercises = try context.fetch(FetchDescriptor<Exercise>())

        var preferences = settings.values.agent
        preferences.favorites = Set(exercises.filter { $0.isFavorite && !$0.isArchived }.map(\.slug))
        var snapshot = AgentSnapshot(
            now: now, sessions: workouts.sessions, goal: profile?.goal ?? .maintenance, weeklyWorkoutGoal: profile?.weeklyWorkoutGoal ?? 3,
            weighting: settings.values.weighting, weeklySetTarget: settings.values.weeklySetTarget, weightUnit: settings.values.weightUnit,
            food: food, target: profile?.targets ?? Macros(), weight: body[.weight] ?? [], waist: body[.waist] ?? [], bodyFat: body[.bodyFat] ?? [],
            circumferences: [MeasurementKind.chest, .hips, .arm, .thigh, .calf, .neck].compactMap { kind in body[kind].map { .init(name: kind.title, samples: $0) } },
            sleep: sleep, restingHeartRate: heart.map { TracedSample(date: $0.startDate, value: $0.value, source: .appleHealth) }, preferences: preferences,
            ownEquipment: Dictionary(exercises.filter(\.isCustom).map { ($0.slug, $0.equipment) }, uniquingKeysWith: { a, _ in a }),
            plan: try context.fetch(FetchDescriptor<PlanDay>(sortBy: [SortDescriptor(\.order)])).map(\.record), planned: workouts.planned)
        snapshot.weightSteps = settings.values.weightSteps
        snapshot.ownMuscleGoals = settings.values.muscleGoals
        (snapshot.defaultRest, snapshot.restByExercise, snapshot.liftGoals) = (settings.values.defaultRest, settings.values.restByExercise, settings.values.liftGoals)
        snapshot.ownMuscles = Dictionary(exercises.filter(\.isCustom).map { ($0.slug, $0.involvements) }, uniquingKeysWith: { a, _ in a })
        return snapshot
    }

    // MARK: Questions

    /// Exercises that a typed question can name.
    private var known: [AgentAnswers.KnownExercise] {
        var seen = Set<String>()
        return workouts.sessions.flatMap(\.exercises).filter { seen.insert($0.exerciseID).inserted }.map { .init(id: $0.exerciseID, name: $0.name) }
    }
    var trainedExercises: [AgentAnswers.KnownExercise] { known.sorted { $0.name.localizedCompare($1.name) == .orderedAscending } }

    func answer(_ question: AgentQuestion, exerciseID: String? = nil) -> AgentAnswer? {
        snapshot.map { AgentAnswers.answer(question, exerciseID: exerciseID, $0) }
    }
    func answer(text: String) -> AgentAnswer? {
        snapshot.map { AgentAnswers.answer(AgentAnswers.route(text, exercises: known), text: text, $0) }
    }

    // MARK: Tips and decisions

    /// The one tip for the start screen.
    func tip(now: Date = .now) -> Insight? {
        guard let report else { return nil }
        return TipPolicy.tip(from: report.candidates, decisions: settings.values.decisions, now: now, isOn: settings.values.agent.showsTips, isWorkoutRunning: workouts.active != nil)
    }
    func markShown(_ tip: Insight, now: Date = .now) {
        if TipPolicy.isNew(tip, in: settings.values.decisions, now: now) { record(tip, .shown, now: now) }
    }
    func decide(_ insight: Insight, _ action: InsightDecision.Action, now: Date = .now) { record(insight, action, now: now) }
    /// The answer to this finding in the last 30 days.
    func decision(for insight: Insight, now: Date = .now) -> InsightDecision? {
        settings.values.decisions.filter { $0.insightID == insight.id && $0.action != .shown && $0.date > now.addingTimeInterval(-30 * 86_400) }.max { $0.date < $1.date }
    }
    func forget(_ ids: Set<UUID>) { settings.update { $0.decisions.removeAll { ids.contains($0.id) } } }

    private func record(_ insight: Insight, _ action: InsightDecision.Action, now: Date) {
        settings.update { values in
            // The newest answer counts. An older one would only contradict it.
            if action != .shown { values.decisions.removeAll { $0.insightID == insight.id && $0.action != .shown } }
            values.decisions = TipPolicy.cleaned(values.decisions, now: now) + [InsightDecision(insight, action, date: now)]
        }
    }
}
