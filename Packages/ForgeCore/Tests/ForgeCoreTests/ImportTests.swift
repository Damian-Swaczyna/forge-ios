import Foundation
import Testing
@testable import ForgeCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Warsaw")!
    return c
}()
private let now = date(2026, 12, 31, 12)
private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }
private func read(_ text: String, unit: WeightUnit = .kg) throws -> WorkoutFile { try WorkoutFile(text, unit: unit, now: now, calendar: calendar) }

private let hevy = """
"title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"
"Góra, A","21 Dec 2026, 18:05","21 Dec 2026, 19:10","dobrze ""poszło""
druga linia","Chest Press (Machine)",,"siodełko 4",0,"warmup",30,12,,,
"Góra, A","21 Dec 2026, 18:05","21 Dec 2026, 19:10","dobrze","Chest Press (Machine)",,"siodełko 4",1,"normal",62.5,10,,,8.5
"Góra, A","21 Dec 2026, 18:05","21 Dec 2026, 19:10","dobrze","Treadmill",,"",0,"normal",,,2.5,1200,
"Dół","18 Dec 2026, 7:00","18 Dec 2026, 7:45","","My Curl Thing",,"",0,"failure",20,8,,,
"Dół","18 Dec 2026, 7:00","18 Dec 2026, 7:45","","My Curl Thing",,"",1,"normal",20,,,,

"""

@Suite struct WorkoutFileTests {
    @Test func readsHevy() throws {
        let file = try read(hevy)
        #expect(file.source == .hevy && !file.needsUnit && file.sessions.count == 2 && file.setCount == 4 && file.skippedRows == 1)
        let last = try #require(file.sessions.last)
        #expect(last.name == "Góra, A" && last.start == date(2026, 12, 21, 18, 5) && last.end == date(2026, 12, 21, 19, 10) && last.notes == "dobrze \"poszło\"\ndruga linia")
        #expect(last.items.map(\.name) == ["Chest Press (Machine)", "Treadmill"] && last.items[0].notes == "siodełko 4")
        #expect(last.items[0].sets == [SetRecord(weightKg: 30, reps: 12, isWarmup: true), SetRecord(weightKg: 62.5, reps: 10, rpe: 8.5)])
        #expect(last.items[1].sets == [SetRecord(seconds: 1200, distanceMeters: 2500)])
    }
    @Test func readsTheOlderStrongFileAndAsksForTheUnit() throws {
        let text = """
        Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,Distance,Seconds,Notes,Workout Notes,RPE
        2026-12-14 18:00:00,Push,1h 5m,Bench Press (Barbell),W,100,10,0,0,,,
        2026-12-14 18:00:00,Push,1h 5m,Bench Press (Barbell),1,200,5,0,0,,,9
        2026-12-14 18:00:00,Push,1h 5m,Bench Press (Barbell),Rest Timer,0,0,0,90,,,
        """
        let pounds = try read(text, unit: .lb), kilos = try read(text)
        #expect(pounds.source == .strong && pounds.needsUnit && pounds.setCount == 2 && pounds.skippedRows == 0)
        #expect(abs(pounds.sessions[0].items[0].sets[1].weightKg - 90.718) < 0.001 && kilos.sessions[0].items[0].sets[1].weightKg == 200)
        #expect(pounds.sessions[0].items[0].sets[0].isWarmup && pounds.sessions[0].end == date(2026, 12, 14, 19, 5))
    }
    @Test func readsTheNewerStrongFile() throws {
        let text = "\u{FEFF}\"Workout #\";\"Date\";\"Workout Name\";\"Duration (sec)\";\"Exercise Name\";\"Set Order\";\"Weight (kg)\";\"Reps\";\"RPE\";\"Distance (meters)\";\"Seconds\";\"Notes\";\"Workout Notes\"\r\n\"1\";\"2026-12-14 18:00:00\";\"Nogi\";\"2700\";\"Leg Press\";\"1\";\"82,5\";\"12\";\"\";\"\";\"\";\"\";\"\"\r\n"
        let file = try read(text)
        #expect(!file.needsUnit && file.sessions.count == 1 && file.sessions[0].end == date(2026, 12, 14, 18, 45) && file.sessions[0].items[0].sets == [SetRecord(weightKg: 82.5, reps: 12)])
    }
    @Test func refusesOtherFiles() {
        for text in ["", "hej", "a,b\n1,2", "{\"format\":\"forge\"}", "title,start_time\nx,y"] { #expect(throws: WorkoutFile.Failure.unknownFormat) { try read(text) } }
        #expect(throws: WorkoutFile.Failure.noWorkouts) { try read("title,start_time,exercise_title,reps,weight_kg\nA,31 Feb 2026 10:00,Squat,5,100\nA,1 Jan 2027 10:00,Squat,5,100") }
    }
    @Test func datesDontDependOnThePhone() {
        let table = "title,start_time,exercise_title,reps\n"
        for (text, wanted) in [("2026-12-21T18:05:00", date(2026, 12, 21, 18, 5)), ("2026-12-21T17:05:00Z", date(2026, 12, 21, 18, 5)), ("21 Dec 2026 6:05 PM", date(2026, 12, 21, 18, 5)), ("21 Dec 2026 12:05 AM", date(2026, 12, 21, 0, 5)), ("5 June 2026 7:30", date(2026, 6, 5, 7, 30))] {
            #expect((try? read(table + "A,\(text),Squat,5"))?.sessions.first?.start == wanted, "\(text)")
        }
    }
    @Test func brokenNumbersNeverCrash() throws {
        let text = "title,start_time,end_time,exercise_title,reps,weight_kg,duration_seconds,rpe\nA,21 Dec 2026 18:00,21 Dec 2026 17:00,Squat,99999999999999999999,1e400,5,99\nA,21 Dec 2026 18:00,,Squat,5,-20,,\nA,21 Dec 2026 18:00"
        let file = try read(text)
        #expect(file.sessions[0].items[0].sets == [SetRecord(seconds: 5), SetRecord(weightKg: 20, reps: 5)] && file.skippedRows == 1)
        #expect(file.sessions[0].end == date(2026, 12, 21, 19))
    }
    @Test func knownWorkoutsAreLeftOut() throws {
        let file = try read(hevy), slug = { (name: String) in ExerciseMatcher.slug(for: name) }
        func new(_ start: Date, _ end: Date, _ slugs: Set<String>) -> [String] { file.new(besides: [(start, end, slugs)], resolve: slug, calendar: calendar).map(\.name) }
        // The same time, whatever was in it. The second import of one file adds nothing.
        #expect(new(date(2026, 12, 21, 18, 5), date(2026, 12, 21, 19, 10), []) == ["Dół"])
        #expect(file.new(besides: file.sessions.map { ($0.start, $0.end, []) }, resolve: slug, calendar: calendar).isEmpty)
        // Another hour of the same day with the same exercises, such as a workout typed in later.
        #expect(new(date(2026, 12, 21, 12), date(2026, 12, 21, 13), ["machine-chest-press"]) == ["Dół"])
        #expect(new(date(2026, 12, 21, 12), date(2026, 12, 21, 13), ["swimming"]).count == 2 && new(date(2026, 12, 20, 18, 5), date(2026, 12, 20, 19), ["machine-chest-press"]).count == 2)
        // Past midnight.
        #expect(new(date(2026, 12, 20, 23), date(2026, 12, 21, 18, 30), []) == ["Dół"])
    }
    @Test func aLargeFileIsQuick() throws {
        var text = "title,start_time,end_time,exercise_title,set_type,weight_kg,reps\n"
        for n in 0..<20_000 { text += "T,\(n % 28 + 1) Nov \(2020 + n / 28 % 6) 18:00,,Bench Press (Barbell),normal,\(n % 100),8\n" }
        let start = Date.now
        #expect(try read(text).setCount == 20_000)
        #expect(Date.now.timeIntervalSince(start) < 20)
    }
}

@Suite struct ExerciseMatcherTests {
    @Test func everyKnownNameLeadsToARealExercise() {
        for (name, slug) in ExerciseMatcher.known {
            #expect(ExerciseCatalog.definition(slug) != nil, "\(name)")
            #expect(ExerciseMatcher.clean(name) == name)
        }
    }
    @Test func findsByEquipmentAndNeverGuesses() {
        for (name, slug) in [("Lat Pulldown (Cable)", "lat-pulldown"), ("Bench Press (Dumbbell)", "dumbbell-bench-press"), ("Incline Bench Press (Barbell)", "incline-bench-press"), ("Leg Extension (Machine)", "leg-extension"), ("Hip Thrust", "hip-thrust"), ("Plank", "plank"), ("Deska", "plank"), ("BENCH PRESS (BARBELL)", "barbell-bench-press")] {
            #expect(ExerciseMatcher.slug(for: name) == slug, "\(name)")
        }
        for name in ["My Curl Thing", "", "(Machine)", "Press", "Leg Extension (Cable)", "Zercher Squat (Barbell)"] { #expect(ExerciseMatcher.slug(for: name) == nil, "\(name)") }
    }
    @Test func unknownOnesGetAFittingKind() {
        #expect(ExerciseMatcher.kind(of: [SetRecord(weightKg: 20, reps: 5)]) == .weighted && ExerciseMatcher.kind(of: [SetRecord(reps: 5)]) == .bodyweight)
        #expect(ExerciseMatcher.kind(of: [SetRecord(seconds: 60)]) == .timed && ExerciseMatcher.kind(of: [SetRecord(seconds: 60, distanceMeters: 100)]) == .cardio)
        #expect(ExerciseMatcher.equipment(in: "Curl (Cable)") == .cable && ExerciseMatcher.equipment(in: "Curl") == .other)
    }
}
