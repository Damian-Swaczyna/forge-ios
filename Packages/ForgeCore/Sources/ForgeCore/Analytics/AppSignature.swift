import Foundation

/// How long the installed app may be opened. A free Apple account signs apps for seven days only.
/// An app from the App Store has no such file, and then nothing is shown.
public enum AppSignature {
    /// Reads the end date out of `embedded.mobileprovision`: a property list wrapped in a signature.
    public static func expiration(in profile: Data) -> Date? { list(in: profile)?["ExpirationDate"] as? Date }

    static func list(in profile: Data) -> [String: Any]? {
        guard let start = profile.range(of: Data("<?xml".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex) else { return nil }
        return try? PropertyListSerialization.propertyList(from: Data(profile[start.lowerBound..<end.upperBound]), format: nil) as? [String: Any]
    }

    /// A day before the end, but never at night: the evening before instead. Nil when that moment has passed.
    public static func warning(before expiration: Date, now: Date, calendar: Calendar = .current) -> Date? {
        let day = expiration.addingTimeInterval(-86_400), hour = calendar.component(.hour, from: day)
        let evening = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day) ?? day
        let date = hour < 9 ? calendar.date(byAdding: .day, value: -1, to: evening) ?? day : hour >= 21 ? evening : day
        return date > now ? date : nil
    }

    /// From the warning until the end.
    public static func isEnding(_ expiration: Date, now: Date, calendar: Calendar = .current) -> Bool {
        now < expiration && warning(before: expiration, now: now, calendar: calendar) == nil
    }
}
