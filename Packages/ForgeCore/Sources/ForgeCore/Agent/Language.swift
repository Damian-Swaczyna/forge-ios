import Foundation

/// The only way from FORGE's data to a language model. A `LanguageRequest` can't be made anywhere else.
/// Nothing sends one yet: FORGE has no external model, and `isSendingAllowed` is off by default.
public enum PrivacyFilter {
    public struct Policy: Codable, Hashable, Sendable {
        /// The user's explicit consent to send the filtered text outside of the phone.
        public var isSendingAllowed = false
        public init(isSendingAllowed: Bool = false) { self.isSendingAllowed = isSendingAllowed }
    }

    /// Findings that may leave the phone: not one number in them comes from Apple Health, directly or through a calculation.
    /// There is no setting that lets Apple Health data through.
    public static func shareable(_ insights: [Insight]) -> [Insight] { insights.filter { !$0.dependsOnAppleHealth } }

    /// Nil without consent, or when nothing is left to explain. The question itself is not included,
    /// because people write personal things into it; only its topic is.
    public static func request(topic: AgentQuestion, insights: [Insight], policy: Policy) -> LanguageRequest? {
        guard policy.isSendingAllowed else { return nil }
        let allowed = shareable(insights)
        guard !allowed.isEmpty else { return nil }
        return LanguageRequest(topic: topic.title, facts: allowed.map { insight in
            LanguageRequest.Fact(title: insight.title, evidence: insight.evidence.map(\.text), confidence: insight.confidence.title, limitations: insight.limitations, suggestion: insight.suggestion)
        })
    }
}

/// What a language model gets: finished findings as text. No database, no photos, no names, no Apple Health data.
/// It can be encoded, but not decoded, so `PrivacyFilter` stays the only source.
public struct LanguageRequest: Encodable, Hashable, Sendable {
    public struct Fact: Encodable, Hashable, Sendable {
        public let title: String
        public let evidence: [String]
        public let confidence: String
        public let limitations: [String]
        public let suggestion: String?
        fileprivate init(title: String, evidence: [String], confidence: String, limitations: [String], suggestion: String?) {
            self.title = title
            self.evidence = evidence
            self.confidence = confidence
            self.limitations = limitations
            self.suggestion = suggestion
        }
    }
    public let topic: String
    public let facts: [Fact]
    fileprivate init(topic: String, facts: [Fact]) {
        self.topic = topic
        self.facts = facts
    }

    /// Numbers a reply may contain. Anything else was made up by the model.
    public var allowedNumbers: Set<String> {
        Set(facts.flatMap { [$0.title, $0.suggestion ?? ""] + $0.evidence + $0.limitations }.flatMap(Self.numbers))
    }
    static func numbers(in text: String) -> [String] {
        text.split { !($0.isNumber || $0 == "," || $0 == ".") }.map { $0.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: ["."]) }.filter { !$0.isEmpty }
    }
    /// A reply is only shown when it brings no number of its own.
    public func accepts(_ reply: String) -> Bool { Self.numbers(in: reply).allSatisfy(allowedNumbers.contains) }
}

/// A future language model, on Apple's side, on the phone or from another provider. It rewords findings and calculates nothing.
/// FORGE works fully without one, and none is connected.
public protocol LanguageProvider: Sendable {
    func explain(_ request: LanguageRequest) async throws -> String
}

/// A change that an agent would like to make. It changes nothing by itself: the caller applies `current` or `proposed` after a decision.
public struct ChangeProposal<Value: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    public enum Status: String, Codable, Sendable { case waiting, approved, rejected, undone }
    public let title: String
    public let current: Value
    public let proposed: Value
    public let reason: String
    public private(set) var status = Status.waiting

    public init(title: String, current: Value, proposed: Value, reason: String) {
        self.title = title
        self.current = current
        self.proposed = proposed
        self.reason = reason
    }

    /// The value that should be in force now.
    public var effective: Value { status == .approved ? proposed : current }
    public mutating func approve() { if status == .waiting { status = .approved } }
    public mutating func reject() { if status == .waiting { status = .rejected } }
    public mutating func undo() { if status == .approved { status = .undone } }
}
