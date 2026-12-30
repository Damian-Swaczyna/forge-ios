import Foundation
import Testing
@testable import ForgeCore

@Suite struct AppSignatureTests {
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Warsaw")!; return c }
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date { calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute))! }

    @Test func endDateIsReadOutOfTheSignedFile() {
        let list = #"<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>Name</key><string>x</string><key>ExpirationDate</key><date>2027-01-06T12:30:00Z</date><key>TimeToLive</key><integer>7</integer></dict></plist>"#
        let file = Data([0x30, 0x80, 0xFF, 0x00]) + Data(list.utf8) + Data([0x00, 0xA0, 0xFE])
        #expect(AppSignature.expiration(in: file) == ISO8601DateFormatter().date(from: "2027-01-06T12:30:00Z"))
        #expect(AppSignature.expiration(in: Data([1, 2, 3])) == nil && AppSignature.expiration(in: Data()) == nil)
        #expect(AppSignature.expiration(in: Data("<?xml version=\"1.0\"?><plist".utf8)) == nil)
    }

    @Test func warnsADayBeforeButNotAtNight() {
        let now = date(1, 12)
        #expect(AppSignature.warning(before: date(8, 14), now: now, calendar: calendar) == date(7, 14))
        #expect(AppSignature.warning(before: date(8, 2), now: now, calendar: calendar) == date(6, 20))
        #expect(AppSignature.warning(before: date(8, 23), now: now, calendar: calendar) == date(7, 20))
        #expect(AppSignature.warning(before: date(8, 14), now: date(7, 15), calendar: calendar) == nil)
        #expect(!AppSignature.isEnding(date(8, 14), now: now, calendar: calendar) && AppSignature.isEnding(date(8, 14), now: date(7, 15), calendar: calendar))
        #expect(!AppSignature.isEnding(date(8, 14), now: date(8, 15), calendar: calendar))
    }
}
