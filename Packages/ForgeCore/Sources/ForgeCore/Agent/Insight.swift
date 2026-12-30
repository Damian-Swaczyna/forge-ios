import Foundation

/// Where a number was first written down. It follows the number through every calculation.
public enum DataSource: String, Codable, CaseIterable, Hashable, Sendable {
    /// Logged in FORGE: sets, meals, ticks.
    case forge
    /// Typed in by hand, such as a body weight or a goal.
    case manual
    case appleHealth
    /// Calculated from other values. `Evidence.inputs` then says which.
    case derived

    public var title: String {
        switch self {
        case .forge: "zapisane w FORGE"
        case .manual: "wpisane ręcznie"
        case .appleHealth: "Apple Zdrowie"
        case .derived: "wyliczone"
        }
    }
}

/// A value that remembers its source.
public struct TracedSample: Codable, Hashable, Sendable {
    public var date: Date
    public var value: Double
    public var source: DataSource
    public init(date: Date, value: Double, source: DataSource) {
        self.date = date
        self.value = value
        self.source = source
    }
    public var sample: Sample { Sample(date: date, value: value) }
}

/// One number behind an insight.
public struct Evidence: Codable, Hashable, Sendable {
    public enum Nature: String, Codable, Hashable, Sendable {
        case measured, calculated, estimated
        public var title: String {
            switch self {
            case .measured: "zmierzone"
            case .calculated: "wyliczone"
            case .estimated: "szacowane"
            }
        }
    }

    public var metric: String
    public var value: Double
    public var unit: String
    public var period: String
    public var sampleCount: Int
    public var nature: Nature
    /// The value's own source: `derived` unless it was measured directly.
    public private(set) var source: DataSource
    /// The sources of everything it was made from. An average of five weights, two of them from Apple Health, depends on Apple Health.
    public private(set) var inputs: Set<DataSource>

    public init(_ metric: String, _ value: Double, _ unit: String, period: String, samples: Int, nature: Nature, inputs: Set<DataSource>) {
        self.metric = metric
        self.value = value
        self.unit = unit
        self.period = period
        sampleCount = samples
        self.nature = nature
        self.inputs = inputs
        source = nature == .measured && inputs.count == 1 ? inputs.first ?? .derived : .derived
    }

    /// Unknown origin counts as private: it is safer to hold back too much.
    public var dependsOnAppleHealth: Bool { inputs.contains(.appleHealth) || inputs.isEmpty || inputs == [.derived] }

    public var text: String {
        let number = unit == "min:s" ? NumberText.duration(Int(value)) : "\(NumberText.short(value))\(unit.isEmpty ? "" : " \(unit)")"
        return "\(metric): \(number) (\(period))"
    }
}

/// How sure a rule is. Set by the rule, never guessed, and separate from how complete the data is.
public enum Confidence: String, Codable, CaseIterable, Comparable, Sendable {
    case low, medium, high
    public static func < (a: Self, b: Self) -> Bool { allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)! }
    public var title: String {
        switch self {
        case .low: "niska pewność"
        case .medium: "średnia pewność"
        case .high: "wysoka pewność"
        }
    }
}

public enum AgentModule: String, Codable, CaseIterable, Sendable, Identifiable {
    case training, diet, body, recovery
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .training: "Trening"
        case .diet: "Dieta"
        case .body: "Ciało"
        case .recovery: "Regeneracja"
        }
    }
}

/// The coordinator's order: safety, the user's goal, sure findings, unsure findings.
public enum InsightPriority: Int, Codable, Comparable, Sendable {
    case safety = 0, goal = 1, confident = 2, tentative = 3
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// One finding of one rule. Screens, reports, answers and a future language model all use this and nothing else,
/// so a number is worked out in one place only.
public struct Insight: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        // Training
        case comeback, nextStep, strengthGrowing, strengthStalled, strengthFalling, strengthUnclear
        case neglectedMuscles, volumeChange, patternBalance, planAdherence, planFulfillment, effort, muscles
        // Diet
        case protein, calories, dietAverage, proteinShare, dietRegularity, dietUnclear
        // Body
        case weightTrend, waistTrend, bodyFatTrend, circumferenceTrend, recomposition, relativeStrength, bodyUnclear
        // Recovery
        case sleep, sleepAverage, restDay, loadSpike, restingHeartRate, recoveryUnclear

        /// Plain statements of missing data. They answer questions, but are never a tip.
        public var isGap: Bool { [.strengthUnclear, .dietUnclear, .bodyUnclear, .recoveryUnclear].contains(self) }
    }

    /// Stable for the same finding, such as `strengthStalled.leg-press`, so that a rejected one can be recognised.
    public var id: String
    public var module: AgentModule
    public var kind: Kind
    /// The finding in a few words.
    public var title: String
    /// The numbers behind it, in one or two sentences.
    public var reason: String
    public var evidence: [Evidence]
    public var confidence: Confidence
    /// 0...1: how much of the data that the rule wanted was there.
    public var dataCompleteness: Double
    /// What would make the finding better.
    public var missing: [String]
    /// What the finding can't say.
    public var limitations: [String]
    public var priority: InsightPriority
    /// What to do. Nil for a plain fact.
    public var suggestion: String?
    /// Goes up when the rule changes, so that old decisions can be told from new ones.
    public var ruleVersion: Int

    public init(id: String, module: AgentModule, kind: Kind, title: String, reason: String, evidence: [Evidence], confidence: Confidence,
                dataCompleteness: Double = 1, missing: [String] = [], limitations: [String] = [], priority: InsightPriority? = nil,
                suggestion: String? = nil, ruleVersion: Int = 1) {
        self.id = id
        self.module = module
        self.kind = kind
        self.title = title
        self.reason = reason
        self.evidence = evidence
        self.confidence = confidence
        self.dataCompleteness = min(max(dataCompleteness, 0), 1)
        self.missing = missing
        self.limitations = limitations
        self.priority = priority ?? (confidence == .high ? .confident : .tentative)
        self.suggestion = suggestion
        self.ruleVersion = ruleVersion
    }

    /// An insight without evidence can't prove where it comes from, so it counts as private too.
    public var dependsOnAppleHealth: Bool { evidence.isEmpty || evidence.contains(where: \.dependsOnAppleHealth) }
}
