import Foundation
import Testing
@testable import ForgeCore

struct HealthPostTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        return c
    }
    private let now = ISO8601DateFormatter().date(from: "2026-12-31T12:00:00+01:00")!
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    private func post(_ text: String) -> HealthPost { HealthPost(text: text, decimalSeparator: ",", calendar: calendar, now: now) }

    @Test func readsEveryKindInItsUnit() {
        let p = post("""
        steps|2026-12-30T00:00:00+01:00|2026-12-31T00:00:00+01:00|8\u{a0}412|count
        activeEnergy|2026-12-30T00:00:00+01:00|2026-12-31T00:00:00+01:00|512,5|kcal
        basalEnergy|2026-12-30T00:00:00+01:00|2026-12-31T00:00:00+01:00|4184|kJ
        distance|2026-12-30T00:00:00+01:00|2026-12-31T00:00:00+01:00|6,2|km
        restingHeartRate|2026-12-30T00:00:00+01:00|2026-12-31T00:00:00+01:00|57|count/min
        weight|2026-12-30T07:10:00+01:00|2026-12-30T07:10:00+01:00|81.4|kg
        bodyFat|2026-12-30T07:10:00+01:00|2026-12-30T07:10:00+01:00|0,18|%

        """)
        #expect(p.skipped == 0)
        let values = p.readings.mapValues { $0.map { ($0.value * 100).rounded() / 100 } }
        #expect(values == [.steps: [8412], .activeEnergy: [512.5], .basalEnergy: [1000], .distance: [6200], .restingHeartRate: [57], .weight: [81.4], .bodyFat: [18]])
    }

    @Test(arguments: [("72,5", ",", 72.5), ("72.5", ",", 72.5), ("5 432", ",", 5432), ("5,432", ".", 5432), ("5.432", ",", 5.432), ("1.234,5", ",", 1234.5), ("1,234.5", ".", 1234.5), ("1,234,567", ".", 1_234_567), ("0,432", ",", 0.432)])
    func readsNumbersInBothNotations(text: String, separator: String, expected: Double) {
        #expect(HealthPost.number(text, decimalSeparator: separator) == expected)
    }

    @Test func leavesOutWhatItCannotUnderstand() {
        let p = post("""
        steps|2026-12-30T00:00:00+01:00||abc|count
        steps|wczoraj||100|count
        weight|2026-12-30T07:10:00+01:00||81|kamienie
        weight|2027-03-01T07:10:00+01:00||81|kg
        glucose|2026-12-30T07:10:00+01:00||81|mg
        śmieci
        """)
        #expect(p.isEmpty)
        #expect(p.skipped == 6)
    }

    /// Two totals for one day mean that Shortcuts did not add them up. Adding them here could count the iPhone and the watch twice.
    @Test func neverAddsUpSeparateSamples() {
        let p = post("""
        steps|2026-12-30T08:00:00+01:00||400|count
        steps|2026-12-30T09:00:00+01:00||500|count
        steps|2026-12-29T00:00:00+01:00||7000|count
        """)
        #expect(p.readings[.steps]?.map(\.value) == [7000])
        #expect(p.skipped == 2)
    }

    @Test func countsOnlySleepItself() {
        let p = post("""
        sleep|2026-12-29T23:00:00+01:00|2026-12-30T07:00:00+01:00|In Bed|
        sleep|2026-12-29T23:10:00+01:00|2026-12-30T01:00:00+01:00|Core|
        sleep|2026-12-30T01:00:00+01:00|2026-12-30T01:10:00+01:00|Awake|
        sleep|2026-12-30T01:10:00+01:00|2026-12-30T03:00:00+01:00|Głęboki|
        sleep|2026-12-30T03:00:00+01:00|2026-12-30T07:00:00+01:00|W łóżku|
        """)
        #expect(p.readings[.sleep]?.map(\.start) == [date("2026-12-29T23:10:00+01:00"), date("2026-12-30T01:10:00+01:00")])
        #expect(p.skipped == 0)
    }

    @Test func aNewerPostReplacesItsOwnDaysOnly() {
        var stored = post("""
        steps|2026-11-01T00:00:00+01:00||1000|count
        steps|2026-12-28T00:00:00+01:00||2000|count
        steps|2026-12-29T00:00:00+01:00||3000|count
        steps|2026-12-30T00:00:00+01:00||4000|count
        weight|2026-12-28T07:00:00+01:00||80|kg
        """)
        stored.merge(post("""
        steps|2026-12-29T00:00:00+01:00||3500|count
        steps|2026-12-31T00:00:00+01:00||100|count
        """), keepingFrom: date("2026-12-01T00:00:00+01:00"))
        // The 30th is gone in Apple Health, the first of November is too old to keep.
        #expect(stored.readings[.steps]?.map(\.value) == [2000, 3500, 100])
        #expect(stored.readings[.weight]?.map(\.value) == [80])
    }
}
