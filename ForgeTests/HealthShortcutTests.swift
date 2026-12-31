import Foundation
import SwiftData
import Testing
import ForgeCore
@testable import Forge

/// Apple Health brought by the Shortcuts app.
@MainActor
@Suite(.serialized)
struct HealthShortcutTests {
    private let file = URL.temporaryDirectory.appending(path: "skrot-\(UUID().uuidString).json")
    private let today = Calendar.current.startOfDay(for: .now)
    private func day(_ back: Int) -> Date { Calendar.current.date(byAdding: .day, value: -back, to: today)! }

    private func services() throws -> AppServices {
        let s = try AppServices(container: Database.container(inMemory: true), settings: AppSettings(defaults: #require(UserDefaults(suiteName: "forge.skrot.\(UUID().uuidString)"))),
                                health: FakeHealth(), inbox: HealthInbox(file: file))
        s.health.open = { _ in true }
        return s
    }
    private func line(_ kind: String, _ start: Date, _ value: String, _ unit: String, end: Date? = nil) -> String {
        let dates = ISO8601DateFormatter()
        return "\(kind)|\(dates.string(from: start))|\(dates.string(from: end ?? start))|\(value)|\(unit)"
    }
    private func link(_ code: String, _ lines: [String]) throws -> URL {
        var link = try #require(URLComponents(string: "forge://zdrowie"))
        link.queryItems = [.init(name: "k", value: code), .init(name: "d", value: lines.joined(separator: "\n"))]
        return try #require(link.url)
    }
    private func run(_ s: AppServices, _ lines: [String]) async throws {
        await s.health.runShortcut()
        await s.health.receive(try link(#require(s.settings.values.healthShortcutCode?.text), lines))
    }
    private func steps(_ s: AppServices) throws -> [Double] {
        let raw = HealthMetricKind.steps.rawValue
        return try s.container.mainContext.fetch(FetchDescriptor<HealthMetric>(predicate: #Predicate { $0.typeRaw == raw }, sortBy: [SortDescriptor(\.startDate)])).map(\.value)
    }

    @Test func bringsNumbersOnceAndUpdatesThem() async throws {
        let s = try services()
        let lines = [line("steps", day(1), "5000", "count"), line("steps", day(0), "1200", "count"), line("weight", day(2).addingTimeInterval(25_200), "80.5", "kg"),
                     line("sleep", day(1).addingTimeInterval(82_800), "Core", "", end: day(0).addingTimeInterval(25_200))]
        try await run(s, lines)
        #expect(s.health.errorMessage == nil)
        #expect(s.health.isConnected && s.health.usesShortcut && !s.health.readsWorkouts)
        #expect(try steps(s) == [5000, 1200])
        let hours = try #require(try await s.health.sleepHours(before: .now))
        #expect(abs(hours - 8) < 1.01)

        try await run(s, [line("steps", day(1), "5000", "count"), line("steps", day(0), "3400", "count")] + lines[2...])
        #expect(try steps(s) == [5000, 3400])
        let weights = try s.container.mainContext.fetch(FetchDescriptor<BodyMeasurement>())
        #expect(weights.map(\.value) == [80.5])
    }

    @Test func keepsWeightTypedByHand() async throws {
        let s = try services()
        let context = s.container.mainContext
        context.insert(BodyMeasurement(kind: .weight, value: 82, date: day(2).addingTimeInterval(30_000)))
        try context.save()
        try await run(s, [line("weight", day(2).addingTimeInterval(25_200), "80.5", "kg"), line("weight", day(1).addingTimeInterval(25_200), "80", "kg")])
        #expect(try context.fetch(FetchDescriptor<BodyMeasurement>(sortBy: [SortDescriptor(\.date)])).map(\.value) == [82, 80])
    }

    @Test func ignoresLinksItDidNotAskFor() async throws {
        let s = try services()
        let lines = [line("steps", day(0), "99999", "count")]
        await s.health.receive(try link("obcy", lines))
        #expect(try steps(s).isEmpty && !s.health.isConnected)
        await s.health.runShortcut()
        await s.health.receive(try link("obcy", lines))
        #expect(try steps(s).isEmpty)
        // A code works once.
        let code = try #require(s.settings.values.healthShortcutCode?.text)
        await s.health.receive(try link(code, [line("steps", day(0), "100", "count")]))
        await s.health.receive(try link(code, lines))
        #expect(try steps(s) == [100])
    }

    @Test func anEmptyAnswerChangesNothingAndDisconnectingForgetsAll() async throws {
        let s = try services()
        try await run(s, [line("steps", day(0), "100", "count")])
        try await run(s, [])
        #expect(s.health.errorMessage != nil)
        #expect(try steps(s) == [100])
        s.health.disconnect()
        #expect(try steps(s).isEmpty && !s.health.isConnected && !s.health.usesShortcut)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func theShortcutGetsTheCode() throws {
        let link = try #require(HealthInbox.runLink(code: "A-1"))
        #expect(link.absoluteString == "shortcuts://run-shortcut?name=FORGE%20Zdrowie&input=text&text=A-1")
    }
}
