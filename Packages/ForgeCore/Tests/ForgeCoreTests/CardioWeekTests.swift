import Foundation
import Testing
@testable import ForgeCore

private var warsaw: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Warsaw")!
    c.firstWeekday = 2
    return c
}
private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date { warsaw.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }
private func ride(_ date: Date, _ seconds: Int, _ meters: Double? = nil, done: Bool = true) -> SessionRecord {
    SessionRecord(date: date, exercises: [ExerciseRecord(exerciseID: "stationary-bike", name: "Rower", kind: .cardio, muscles: [], sets: [SetRecord(seconds: seconds, isCompleted: done, distanceMeters: meters)])])
}
private func lift(_ date: Date) -> ExerciseRecord { ExerciseRecord(exerciseID: "leg-press", name: "Suwnica", kind: .weighted, muscles: [], sets: [SetRecord(weightKg: 100, reps: 10)]) }

@Suite struct CardioWeekTests {
    @Test func countsOnlyThisWeek() {
        let now = at(2026, 12, 30, 20)
        let week = CardioWeek(sessions: [ride(at(2026, 12, 28), 1920, 8500), ride(at(2026, 12, 29, 18), 1920, 5200), ride(at(2026, 12, 27, 23, 59), 3600), ride(at(2026, 12, 30), 600, done: false)], goalMinutes: 90, now: now, calendar: warsaw)
        #expect(week.minutes == 64 && week.workouts == 2 && week.meters == 13_700 && week.minutesLeft == 26)
        #expect(week.days.count == 7 && week.days.map { $0.seconds / 60 } == [32, 32, 0, 0, 0, 0, 0])
        #expect(abs(week.level - 64.0 / 90) < 0.0001 && !week.isReached)
    }
    @Test func goalIsNeverReachedTooEarlyAndNeverOverflows() {
        let now = at(2026, 12, 30)
        let almost = CardioWeek(sessions: [ride(now, 90 * 60 - 1)], goalMinutes: 90, now: now, calendar: warsaw)
        #expect(!almost.isReached && almost.minutes == 89 && almost.minutesLeft == 1 && almost.level < 1)
        let more = CardioWeek(sessions: [ride(now, 9000)], goalMinutes: 90, now: now, calendar: warsaw)
        #expect(more.isReached && more.level == 1 && more.minutes == 150 && more.minutesLeft == 0)
        #expect(CardioWeek(sessions: [], goalMinutes: 0, now: now, calendar: warsaw).level == 0)
    }
    @Test func cardioOnlyIsNoStrengthWorkout() {
        let now = at(2026, 12, 30)
        var both = ride(now, 600)
        #expect(both.isCardioOnly)
        both.exercises.append(lift(now))
        #expect(!both.isCardioOnly)
        #expect(!SessionRecord(date: now, exercises: []).isCardioOnly)
    }
    @Test func timerKeepsTimeOverBreaksAndClosing() throws {
        let t = at(2026, 12, 30)
        var timer = CardioTimer(setID: UUID(), goalSeconds: 1200, now: t)
        #expect(timer.elapsed(at: t + 794) == 794)
        timer.pause(at: t + 600)
        #expect(!timer.isRunning && timer.elapsed(at: t + 9999) == 600 && timer.startedAt == nil)
        timer.resume(at: t + 1000)
        #expect(timer.elapsed(at: t + 1100) == 700 && timer.startedAt == t + 400)
        let back = try JSONDecoder().decode(CardioTimer.self, from: JSONEncoder().encode(timer))
        #expect(back == timer && back.progress(at: t + 1600) == 1)
        var shown = RestCountdown(startedAt: t, endsAt: t + 90, exercise: "Wyciskanie", detail: "Seria 2 z 3")
        shown.show(timer, exercise: "Rower stacjonarny", now: t + 1100)
        #expect(shown.isCardio && shown.cardioSince == t + 400 && shown.cardioPausedAt == nil && shown.interval == nil && shown.exercise == "Rower stacjonarny" && shown.detail == "Cel 20:00")
        // An activity started by 0.7.1 has none of the new fields.
        #expect(try JSONDecoder().decode(RestCountdown.self, from: Data(#"{"exercise":"A","detail":"B"}"#.utf8)).isCardio == false)
        // The clock was moved back, or the stopwatch was forgotten.
        #expect(timer.elapsed(at: t) == 600 && timer.elapsed(at: t + 1_000_000) == 36_000)
    }
}

@Suite struct WorkoutScreenshotTests {
    private let now = at(2026, 12, 30, 21)
    private func read(_ lines: [(String, Double, Double)], now: Date? = nil) -> WorkoutScreenshot {
        WorkoutScreenshot(lines: lines.map { .init($0.0, x: $0.1, y: $0.2) }, now: now ?? self.now, calendar: warsaw)
    }

    @Test func polishSummary() {
        let s = read([("21:14", 0.1, 0.02), ("śr., 30 gru", 0.4, 0.06), ("Bieg na zewnątrz", 0.3, 0.14), ("18:05–18:35", 0.3, 0.17), ("Szczegóły treningu", 0.05, 0.25),
                      ("Czas treningu", 0.05, 0.30), ("Czas, który upłynął", 0.55, 0.30), ("0:28:14", 0.05, 0.33), ("0:30:02", 0.55, 0.33),
                      ("Dystans", 0.05, 0.38), ("Kalorie aktywne", 0.55, 0.38), ("4,10KM", 0.05, 0.41), ("312KCAL", 0.55, 0.41),
                      ("Suma kalorii", 0.05, 0.46), ("Śr. tempo", 0.55, 0.46), ("361KCAL", 0.05, 0.49), ("6'53''/KM", 0.55, 0.49),
                      ("Śr. tętno", 0.05, 0.54), ("148UD./MIN", 0.05, 0.57)])
        #expect(s.exerciseID == "outdoor-run" && s.seconds == 28 * 60 + 14 && s.meters == 4100 && s.heartRate == 148 && s.activeKcal == 312)
        #expect(s.start == at(2026, 12, 30, 18, 5) && s.hasTime && !s.isStrength)
    }
    @Test func englishSummary() {
        let s = read([("Tue, Dec 29", 0.4, 0.06), ("Indoor Cycle", 0.3, 0.14), ("5:05 PM - 5:37 PM", 0.3, 0.17), ("Workout Time", 0.05, 0.3), ("0:32:00", 0.05, 0.33),
                      ("Active Calories", 0.05, 0.38), ("Total Calories", 0.55, 0.38), ("250CAL", 0.05, 0.41), ("290CAL", 0.55, 0.41), ("Avg. Heart Rate", 0.05, 0.46), ("139BPM", 0.05, 0.49)])
        #expect(s.exerciseID == "stationary-bike" && s.seconds == 1920 && s.meters == nil && s.activeKcal == 250 && s.heartRate == 139)
        #expect(s.start == at(2026, 12, 29, 17, 5))
    }
    @Test func paceClockAndCadenceAreNoResults() {
        let s = read([("21:14", 0.1, 0.02), ("6'53\"/KM", 0.1, 0.3), ("6:53 /km", 0.1, 0.4), ("18:05-18:33", 0.3, 0.17)])
        #expect(s.meters == nil && s.start == at(2026, 12, 30, 18, 5))
        #expect(WorkoutScreenshot.duration("18:05-18:33") == nil && WorkoutScreenshot.duration("6:53 /km") == nil && WorkoutScreenshot.duration("28:14") == 1694)
        #expect(WorkoutScreenshot.distance("21,3 km/h") == nil && WorkoutScreenshot.distance("148 ud./min") == nil && WorkoutScreenshot.distance(WorkoutScreenshot.plain("1,00MI")) == 1609.344 && WorkoutScreenshot.distance("750 m") == 750)
    }
    @Test func datesOfLastYearAndNoFuture() {
        let january = at(2027, 1, 2, 10)
        #expect(WorkoutScreenshot.day("sr., 30 gru", now: january, calendar: warsaw) == at(2026, 12, 30, 0))
        #expect(WorkoutScreenshot.day("30 grudnia 2025", now: january, calendar: warsaw) == at(2025, 12, 30, 0))
        #expect(WorkoutScreenshot.day("30.12.2026", now: january, calendar: warsaw) == at(2026, 12, 30, 0))
        #expect(WorkoutScreenshot.day("wczoraj", now: january, calendar: warsaw) == at(2027, 1, 1, 0))
        #expect(WorkoutScreenshot.day("marsz 30", now: january, calendar: warsaw) == nil)
        #expect(read([("23:10-23:40", 0.3, 0.1)], now: at(2026, 12, 30, 9)).start == at(2026, 12, 29, 23, 10))
        #expect(read([("30 gru", 0.3, 0.1), ("23:10-23:40", 0.3, 0.2)], now: at(2026, 12, 30, 9)).start == nil)
    }
    @Test(arguments: [("Bieganie w pomieszczeniu", "treadmill-run"), ("Marsz na zewnątrz", "outdoor-walk"), ("Spacer w pomieszczeniu", "treadmill-walk"), ("Rower na zewnątrz", "outdoor-cycling"),
                      ("Rower w pomieszczeniu", "stationary-bike"), ("Wioślarz", "rowing-ergometer"), ("Rower", "outdoor-cycling"), ("Orbitrek", "elliptical"), ("Pływanie w basenie", "swimming"), ("Outdoor Run", "outdoor-run"), ("Skakanka", "jump-rope"), ("Stair Stepper", "stair-climber")])
    func kinds(_ text: String, _ id: String) {
        #expect(WorkoutScreenshot.exercise(WorkoutScreenshot.plain(text)) == id)
        #expect(ExerciseCatalog.all.contains { $0.id == id && $0.kind == .cardio })
    }
    @Test func strengthAndNonsense() {
        #expect(read([("Trening siłowy tradycyjny", 0.3, 0.1), ("1:02:03", 0.1, 0.3)]).isStrength)
        let empty = read([("Lista zakupów", 0.1, 0.1), ("mleko 2", 0.1, 0.2)])
        #expect(empty.isEmpty && empty.exerciseID == nil && empty.start == nil && !empty.isStrength)
        #expect(read([]).isEmpty)
    }
}
