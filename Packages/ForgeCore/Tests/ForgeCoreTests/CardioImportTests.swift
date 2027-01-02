import Foundation
import Testing
@testable import ForgeCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .iso8601)
    c.timeZone = TimeZone(identifier: "Europe/Warsaw")!
    return c
}()
private func at(_ text: String) -> Date { ISO8601DateFormatter().date(from: "\(text):00+01:00")! }
private let now = at("2027-01-02T10:00")
private func read(_ lines: [(String, Double, Double)]) -> WorkoutScreenshot { WorkoutScreenshot(lines: lines.map { .init($0.0, x: $0.1, y: $0.2) }, now: now, calendar: calendar) }

@Suite struct ScreenshotLayoutTests {
    @Test func labelsAboveAndADateWithAnHour() {
        let s = read([("Morning Run", 0.1, 0.1), ("30 grudnia 2026 o 18:05", 0.1, 0.13), ("Dystans", 0.1, 0.2), ("Śr. tempo", 0.5, 0.2), ("5,02 km", 0.1, 0.23), ("5:37 /km", 0.5, 0.23),
                      ("Czas ruchu", 0.1, 0.3), ("Całkowity czas", 0.5, 0.3), ("28:14", 0.1, 0.33), ("31:40", 0.5, 0.33), ("Kalorie", 0.1, 0.4), ("Śr. tętno", 0.5, 0.4), ("312 Cal", 0.1, 0.43), ("148 bpm", 0.5, 0.43), ("1 km", 0.1, 0.6), ("2 km", 0.1, 0.65)])
        #expect(s.exerciseID == "outdoor-run" && s.seconds == 1694 && s.meters == 5020 && s.heartRate == 148 && s.activeKcal == 312)
        #expect(s.start == at("2026-12-30T18:05") && s.hasTime && s.uncertain == [.activeKcal], "\(s.uncertain)")
    }
    @Test func valuesAboveTheirLabels() {
        let s = read([("Kolarstwo", 0.3, 0.05), ("31.12.2026 17:20", 0.3, 0.08), ("21,40 km", 0.1, 0.2), ("Dystans", 0.1, 0.23), ("58:09", 0.6, 0.2), ("Czas", 0.6, 0.23),
                      ("171 bpm", 0.1, 0.4), ("Maks. tętno", 0.1, 0.43), ("139 bpm", 0.6, 0.4), ("Średnie tętno", 0.6, 0.43)])
        #expect(s.exerciseID == "outdoor-cycling" && s.meters == 21_400 && s.seconds == 3489 && s.heartRate == 139 && s.start == at("2026-12-31T17:20"), "\(s)")
        #expect(s.uncertain.isEmpty, "\(s.uncertain)")
    }
    @Test func timesInWords() {
        #expect(WorkoutScreenshot.spoken("1 h 02 min") == 3720 && WorkoutScreenshot.spoken("28m 14s") == 1694 && WorkoutScreenshot.spoken("45 min") == 2700 && WorkoutScreenshot.spoken("1 godz. 5 min") == 3900)
        #expect(WorkoutScreenshot.spoken("750 m") == nil && WorkoutScreenshot.spoken("148 ud./min") == nil && WorkoutScreenshot.spoken("12 km/h") == nil && WorkoutScreenshot.spoken("0 min") == nil)
        let s = read([("Orbitrek", 0.1, 0.1), ("wczoraj", 0.1, 0.13), ("28m 14s", 0.1, 0.3)])
        #expect(s.seconds == 1694 && s.meters == nil && s.uncertain == [.start])
    }
    @Test func whatHasNoLabelIsMarked() {
        let s = read([("0:28:14", 0.1, 0.3), ("0:35:02", 0.5, 0.3), ("3,1 km", 0.1, 0.5), ("1,0 km", 0.1, 0.7), ("150 bpm", 0.1, 0.8)])
        #expect(s.uncertain == [.exercise, .start, .seconds, .meters, .heartRate])
        // The highest heart rate alone is not an average.
        #expect(read([("Maks. tętno", 0.1, 0.4), ("171 bpm", 0.1, 0.43)]).heartRate == nil)
    }
}

@Suite struct CardioDraftTests {
    private func draft(_ start: String, _ seconds: Int? = 1800, _ meters: Double? = 5000, hasTime: Bool = true, uncertain: Set<CardioDraft.Field> = []) -> CardioDraft {
        CardioDraft(exerciseID: "outdoor-run", start: at(start), hasTime: hasTime, seconds: seconds, meters: meters, uncertain: uncertain)
    }

    @Test func uncertainValuesNeedAYes() {
        var d = draft("2027-01-01T18:00", uncertain: [.seconds])
        #expect(d.problem(now: now) == .unconfirmed)
        d.isConfirmed = true
        #expect(d.problem(now: now) == nil)
        d.seconds = nil
        #expect(d.problem(now: now) == .noTime)
        d.exerciseID = nil
        #expect(d.problem(now: now) == .noExercise)
        #expect(draft("2027-01-02T09:45").problem(now: now) == .inTheFuture)
        #expect(draft("2027-01-02T09:45", hasTime: false).problem(now: now) == nil && draft("2027-01-02T10:45", hasTime: false).problem(now: now) == .inTheFuture)
    }
    @Test func theSameActivityIsFoundButNeverJoined() {
        let run = draft("2027-01-01T18:00"), again = draft("2027-01-01T18:02", 1790, 5010), walk = draft("2027-01-01T20:00", 1800, 2500), other = draft("2026-12-30T18:00")
        #expect(CardioDraft.likeness(run, again, calendar: calendar) == .same)
        #expect(CardioDraft.likeness(run, walk, calendar: calendar) == nil && CardioDraft.likeness(run, other, calendar: calendar) == nil, "The same length on another day is another run")
        #expect(CardioDraft.likeness(run, draft("2027-01-01T18:10", 600, 1000), calendar: calendar) == .possible, "Nobody runs twice at once")
        #expect(CardioDraft.likeness(run, draft("2027-01-01T12:00", 1800, nil, hasTime: false), calendar: calendar) == .possible)
        let all = [run, walk, again]
        #expect(again.twin(in: all, calendar: calendar)?.draft.id == run.id && run.twin(in: all, calendar: calendar) == nil && walk.twin(in: all, calendar: calendar) == nil && all.count == 3)
    }
    @Test func savedCardioIsFound() {
        let d = ExerciseCatalog.definition("outdoor-run")!
        let saved = SessionRecord(date: at("2027-01-01T18:05"), exercises: [ExerciseRecord(exerciseID: d.id, name: d.name, kind: .cardio, muscles: [], sets: [SetRecord(seconds: 1805, distanceMeters: 5000)])])
        let strength = SessionRecord(date: at("2027-01-01T18:05"), exercises: [ExerciseRecord(exerciseID: "plank", name: "Plank", kind: .timed, muscles: [], sets: [SetRecord(seconds: 1800)])])
        #expect(draft("2027-01-01T18:00").saved(in: [strength, saved], calendar: calendar)?.session.id == saved.id)
        #expect(draft("2027-01-01T18:00").saved(in: [strength], calendar: calendar) == nil)
    }
    @Test func joiningTakesOnlyWhatIsAskedFor() {
        var a = draft("2027-01-01T18:00", 1800, nil), b = draft("2027-01-01T18:02", 1790, 5010, uncertain: [.meters])
        (a.heartRate, b.heartRate, b.activeKcal) = (140, 150, 300)
        #expect(a.differences(from: b) == [.start, .seconds, .heartRate])
        let plain = a.joined(with: b)
        #expect(plain.id == a.id && plain.seconds == 1800 && plain.heartRate == 140 && plain.meters == 5010 && plain.activeKcal == 300 && plain.start == a.start)
        #expect(plain.uncertain == [.meters] && !plain.isConfirmed)
        let picked = a.joined(with: b, taking: [.heartRate, .start])
        #expect(picked.heartRate == 150 && picked.start == b.start && picked.seconds == 1800)
    }
}
