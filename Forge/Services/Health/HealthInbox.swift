import Foundation
import ForgeCore

/// Goes to the shortcut and has to come back with the numbers.
struct HealthShortcutCode: Codable, Equatable {
    var text: String
    var date: Date
}

/// Apple Health as the Shortcuts app brought it. Used when the signature of FORGE has no HealthKit.
/// Shortcuts can't read recorded workouts, so there are none here.
final class HealthInbox: HealthReading, Sendable {
    static let shortcutName = "FORGE Zdrowie"
    /// The signed shortcut. `tools/skrot/build.py` writes it.
    static var shortcutFile: URL? { Bundle.main.url(forResource: shortcutName, withExtension: "shortcut") }

    /// Opens the shortcut. It gives the code back, so that no other link can put numbers into FORGE.
    static func runLink(code: String) -> URL? {
        var link = URLComponents(string: "shortcuts://run-shortcut")
        link?.queryItems = [.init(name: "name", value: shortcutName), .init(name: "input", value: "text"), .init(name: "text", value: code)]
        return link?.url
    }
    /// The code and the lines of `forge://zdrowie?k=…&d=…`.
    static func parts(of link: URL) -> (code: String, text: String)? {
        guard link.scheme == "forge", link.host() == "zdrowie",
              let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems,
              let code = items.first(where: { $0.name == "k" })?.value else { return nil }
        return (code, items.first { $0.name == "d" }?.value ?? "")
    }

    private let file: URL
    init(file: URL = URL.applicationSupportDirectory.appending(path: "zdrowie-ze-skrotu.json")) { self.file = file }

    func post() throws -> HealthPost {
        guard FileManager.default.fileExists(atPath: file.path) else { return HealthPost() }
        return try JSONDecoder().decode(HealthPost.self, from: Data(contentsOf: file))
    }
    func add(_ new: HealthPost, now: Date = .now) throws {
        // A file that can't be read is only a copy: the next run of the shortcut fills it again.
        var all = (try? post()) ?? HealthPost()
        all.merge(new, keepingFrom: now.addingTimeInterval(-400 * 86_400))
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(all).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func clear() throws {
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }

    let isAvailable = true
    func requestAccess() async throws {}
    func workouts(from start: Date, anchor: Data?) async throws -> HealthWorkoutChanges { HealthWorkoutChanges() }
    func live(since start: Date) async throws -> AppleLiveData { AppleLiveData() }
    func heartRate(from start: Date, to end: Date) async throws -> [Sample] { [] }

    func daily(_ kind: HealthMetricKind, from start: Date) async throws -> [Sample] {
        let source: HealthPost.Kind = switch kind {
        case .steps: .steps
        case .activeEnergy: .activeEnergy
        case .basalEnergy: .basalEnergy
        case .distance: .distance
        case .cycling: .cycling
        case .restingHeartRate: .restingHeartRate
        }
        return try readings(source).filter { $0.start >= start }.map { Sample(date: $0.start, value: $0.value) }
    }
    func body(_ kind: MeasurementKind, from start: Date) async throws -> [HealthBodyData] {
        let source: HealthPost.Kind
        switch kind {
        case .weight: source = .weight
        case .bodyFat: source = .bodyFat
        default: return []
        }
        return try readings(source).filter { $0.start >= start }
            .map { HealthBodyData(id: "skrot-\(source.rawValue)-\(Int($0.start.timeIntervalSince1970))", value: $0.value, date: $0.start) }
    }
    func sleep(from start: Date, to end: Date) async throws -> [DateInterval] {
        try readings(.sleep).filter { $0.end > start && $0.start < end }.map { DateInterval(start: $0.start, end: $0.end) }
    }
    private func readings(_ kind: HealthPost.Kind) throws -> [HealthPost.Reading] { try post().readings[kind] ?? [] }
}
