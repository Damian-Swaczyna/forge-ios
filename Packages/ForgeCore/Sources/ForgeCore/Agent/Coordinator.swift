import Foundation

/// Two findings that point in different directions. Both stay visible, and FORGE doesn't pretend to know the cause.
public struct InsightConflict: Hashable, Sendable, Identifiable {
    public var first: Insight
    public var second: Insight
    public var text: String
    public var id: String { "\(first.id)|\(second.id)" }
}

/// Puts the findings of all modules in order. It calculates nothing itself.
public struct AgentReport: Sendable {
    /// Most important first.
    public let insights: [Insight]
    public let conflicts: [InsightConflict]

    public static let tipLimit = 3

    public init(_ snapshot: AgentSnapshot) {
        self.init(insights: TrainingAnalyst.insights(snapshot) + DietAnalyst.insights(snapshot) + BodyAnalyst.insights(snapshot) + RecoveryAnalyst.insights(snapshot))
    }
    init(insights: [Insight]) {
        self.insights = Self.sorted(insights)
        conflicts = Self.conflicts(self.insights)
    }

    /// Safety, then the user's goal, then sure findings, then unsure ones. The id makes the order the same every time.
    static func sorted(_ list: [Insight]) -> [Insight] {
        list.sorted { a, b in
            if a.kind.isGap != b.kind.isGap { return !a.kind.isGap }
            if a.priority != b.priority { return a.priority < b.priority }
            if a.confidence != b.confidence { return a.confidence > b.confidence }
            if a.dataCompleteness != b.dataCompleteness { return a.dataCompleteness > b.dataCompleteness }
            return a.id < b.id
        }
    }

    /// Findings with something to do, most important first. Unsure ones only appear when asked for.
    public var candidates: [Insight] { insights.filter { $0.suggestion != nil && !$0.kind.isGap && $0.confidence > .low } }
    /// At most three, for a report.
    public var tips: [Insight] { Array(candidates.prefix(Self.tipLimit)) }
    public func insights(of module: AgentModule) -> [Insight] { insights.filter { $0.module == module } }
    public func first(_ kind: Insight.Kind) -> Insight? { insights.first { $0.kind == kind } }

    private static func conflicts(_ list: [Insight]) -> [InsightConflict] {
        func first(_ kind: Insight.Kind) -> Insight? { list.first { $0.kind == kind } }
        func value(_ insight: Insight?, _ metric: String) -> Double? { insight?.evidence.first { $0.metric == metric }?.value }
        var out: [InsightConflict] = []
        if let weight = first(.weightTrend), let food = first(.dietAverage), weight.evidence.count == 2, let kcal = value(food, "Średnie kalorie"), let target = value(food, "Cel kalorii") {
            let change = weight.evidence[1].value - weight.evidence[0].value
            if (change > 0.3 && kcal < target * 0.9) || (change < -0.3 && kcal > target * 1.1) {
                out.append(InsightConflict(first: weight, second: food, text: "Masa zmienia się inaczej, niż wynikałoby z zapisanych kalorii. Przyczyny nie znam: mogą to być niezapisane posiłki, woda albo niedokładny cel."))
            }
        }
        if let volume = first(.volumeChange), let falling = first(.strengthFalling), volume.evidence.count == 2, volume.evidence[1].value > volume.evidence[0].value * 1.1 {
            out.append(InsightConflict(first: volume, second: falling, text: "Serii jest więcej, a wynik spada. Oba fakty są pewne, ale ich związek nie jest udowodniony."))
        }
        if let growing = first(.strengthGrowing), let sleep = first(.sleepAverage), sleep.suggestion != nil {
            out.append(InsightConflict(first: growing, second: sleep, text: "Siła rośnie mimo krótkiego snu. Nie wiadomo, czy z dłuższym rosłaby szybciej."))
        }
        return out
    }
}

/// What happened to a tip. Kept apart from measurements, findings and preferences.
public struct InsightDecision: Codable, Hashable, Sendable, Identifiable {
    public enum Action: String, Codable, Sendable { case shown, accepted, rejected }
    public var id: UUID
    public var insightID: String
    public var title: String
    public var action: Action
    public var date: Date
    /// The main number at that time, to notice that the data has changed since.
    public var value: Double?
    /// The title and the number then tell something from Apple Health, so the decision stays on the phone, also out of backups.
    public private(set) var dependsOnAppleHealth: Bool
    public init(_ insight: Insight, _ action: Action, date: Date, id: UUID = UUID()) {
        dependsOnAppleHealth = insight.dependsOnAppleHealth
        self.id = id
        insightID = insight.id
        title = insight.title
        self.action = action
        self.date = date
        value = insight.evidence.last?.value
    }
}

/// Keeps the agent quiet: one tip a week, none twice in 14 days, a rejected one not for 30.
public enum TipPolicy {
    static let weekly = 7, repeated = 14, rejected = 30
    /// A main number that moved by this share is news.
    static let newsShare = 0.1

    /// The one tip for the start screen, or nil. During a workout there is never one.
    public static func tip(from candidates: [Insight], decisions: [InsightDecision], now: Date, isOn: Bool = true, isWorkoutRunning: Bool = false, calendar: Calendar = .current) -> Insight? {
        guard isOn, !isWorkoutRunning else { return nil }
        func age(_ d: InsightDecision) -> Int { AgentMath.days(from: d.date, to: now, calendar) }
        let candidates = candidates.filter { $0.confidence > .low && $0.suggestion != nil }
        if let current = decisions.filter({ $0.action == .shown && age($0) < weekly }).max(by: { $0.date < $1.date }) {
            // This week's tip stays until it is answered. After that it's quiet for the rest of the week.
            let isAnswered = decisions.contains { $0.insightID == current.insightID && $0.action != .shown && $0.date >= current.date }
            return isAnswered ? nil : candidates.first { $0.id == current.insightID }
        }
        return candidates.first { insight in
            let own = decisions.filter { $0.insightID == insight.id }
            if own.contains(where: { $0.action == .rejected && age($0) < rejected }) { return false }
            guard let last = own.filter({ age($0) < repeated }).max(by: { $0.date < $1.date }) else { return true }
            guard let old = last.value, let new = insight.evidence.last?.value else { return false }
            return abs(new - old) > max(abs(old) * newsShare, 0.001)
        }
    }

    /// Whether showing it has to be written down: once per tip and week.
    public static func isNew(_ tip: Insight, in decisions: [InsightDecision], now: Date, calendar: Calendar = .current) -> Bool {
        !decisions.contains { $0.insightID == tip.id && $0.action == .shown && AgentMath.days(from: $0.date, to: now, calendar) < weekly }
    }

    /// Old decisions no longer change anything.
    public static func cleaned(_ decisions: [InsightDecision], now: Date) -> [InsightDecision] { decisions.filter { $0.date > now.addingTimeInterval(-366 * 86_400) } }
}
