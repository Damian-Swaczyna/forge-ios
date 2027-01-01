import Foundation
#if canImport(Security)
import Security
#endif

/// What the widget on the home screen shows. The app writes it, the widget only reads it.
public struct WidgetBoard: Codable, Hashable, Sendable {
    /// The next workout. Nil without a plan and without a history.
    public var next: String?
    public var exercises: [String]
    public var weeklyGoal: Int
    /// Strength workouts of the last two weeks, so that the widget can start a new week by itself.
    public var workouts: [Date]
    public init(next: String? = nil, exercises: [String] = [], weeklyGoal: Int = 3, workouts: [Date] = []) {
        self.next = next
        self.exercises = exercises
        self.weeklyGoal = max(1, weeklyGoal)
        self.workouts = workouts
    }

    public func count(inWeekOf date: Date, calendar: Calendar = .current) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        return workouts.count { $0 >= week.start && $0 < week.end }
    }
    /// The seven days of the week, and whether there was a workout.
    public func days(ofWeekOf date: Date, calendar: Calendar = .current) -> [(day: Date, isDone: Bool)] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        return (0..<7).compactMap { n in calendar.date(byAdding: .day, value: n, to: week.start) }.map { day in (day, workouts.contains { calendar.isDate($0, inSameDayAs: day) }) }
    }
}

/// The way from the app to the widget. A tool such as Sideloadly signs FORGE anew and may change or drop the shared folder,
/// so the name of the folder is read from the signature, and the keychain is the second way.
public enum WidgetBoardStore {
    public static let group = "group.app.forge.fitness"
    static let file = "widget.json"

    /// Shared folders that this installation may open, read from `embedded.mobileprovision`.
    public static func groups(in profile: Data) -> [String] {
        ((AppSignature.list(in: profile)?["Entitlements"] as? [String: Any])?["com.apple.security.application-groups"] as? [String]) ?? []
    }

    static var folders: [URL] {
        #if canImport(Darwin)
        let signed = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision").flatMap { try? Data(contentsOf: $0) }.map(groups) ?? []
        return ([group] + signed.filter { $0 != group }).compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
        #else
        return []
        #endif
    }

    /// False when neither way worked, and the widget can only open the app.
    @discardableResult
    public static func save(_ board: WidgetBoard) -> Bool {
        guard let data = try? JSONEncoder().encode(board) else { return false }
        let files = folders.count { (try? data.write(to: $0.appending(path: file), options: .atomic)) != nil }
        return saveToKeychain(data) || files > 0
    }
    public static func load() -> WidgetBoard? {
        let data = folders.lazy.compactMap { try? Data(contentsOf: $0.appending(path: file)) }.first ?? loadFromKeychain()
        return data.flatMap { try? JSONDecoder().decode(WidgetBoard.self, from: $0) }
    }

    #if canImport(Security)
    // Without a group in the query, iOS looks into every group that the app and the widget have in common.
    private static var query: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "forge.widget", kSecAttrAccount: "board"] }
    private static func saveToKeychain(_ data: Data) -> Bool {
        // The widget also draws itself while the phone is locked.
        let values: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        return SecItemAdd(query.merging(values) { $1 } as CFDictionary, nil) == errSecSuccess
    }
    private static func loadFromKeychain() -> Data? {
        var found: CFTypeRef?
        guard SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess else { return nil }
        return found as? Data
    }
    #else
    private static func saveToKeychain(_ data: Data) -> Bool { false }
    private static func loadFromKeychain() -> Data? { nil }
    #endif
}
