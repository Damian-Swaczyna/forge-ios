import Foundation

/// A calendar day as a number, such as 20261229. Unlike a moment in time it stays the same day in every time zone.
public enum DayKey {
    public static func key(for date: Date, calendar: Calendar = .current) -> Int {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }

    /// Start of that day in the calendar's time zone. Nil when the number isn't a day.
    public static func date(from key: Int, calendar: Calendar = .current) -> Date? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        guard key > 0, let noon = gregorian.date(from: DateComponents(year: key / 10_000, month: key / 100 % 100, day: key % 100, hour: 12)),
              self.key(for: noon, calendar: calendar) == key else { return nil }
        // Some places skip midnight when the clocks change.
        return gregorian.startOfDay(for: noon)
    }

    /// The day meant by a stored start of day, also when it was written in a time zone up to 12 hours away.
    public static func key(forStoredMidnight date: Date, calendar: Calendar = .current) -> Int {
        key(for: date.addingTimeInterval(12 * 3600), calendar: calendar)
    }
}
