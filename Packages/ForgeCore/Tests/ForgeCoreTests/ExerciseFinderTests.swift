import Foundation
import Testing
@testable import ForgeCore

@Suite struct ExerciseFinderTests {
    /// The built-in exercises for a search, best first.
    private func find(_ query: String) -> [String] {
        ExerciseCatalog.all.compactMap { e in
            ExerciseFinder.score(query, slug: e.id, name: e.name, extra: [e.equipment.title, e.category.title] + e.muscles.filter { $0.role == .primary }.map(\.muscle.name))
                .map { (e.id, $0) }
        }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    @Test(arguments: [
        ("butterfly", "pec-fly-machine"), ("suwnica", "leg-press"), ("maszyna na klatkę", "machine-chest-press"), ("maszyna na klatke", "machine-chest-press"),
        ("wyciąg górny", "lat-pulldown"), ("leg press", "leg-press"), ("mlotki", "hammer-curl"), ("OHP", "overhead-press"), ("ławka płaska", "barbell-bench-press"),
        ("maszyna na pośladki", "hip-thrust"), ("gravitron", "assisted-pull-up"), ("łydki siedząc", "seated-calf-raise"),
        ("chest press", "machine-chest-press"), ("Lat Pulldown", "lat-pulldown"), ("low row", "seated-cable-row"), ("leg extension", "leg-extension"), ("reverse pec deck", "rear-delt-machine"),
        ("seated triceps press", "machine-triceps-press"), ("iso lateral front lat pulldown", "iso-lateral-pulldown"), ("arm down", "straight-arm-pulldown"), ("maszyna na biceps", "machine-biceps-curl"),
    ])
    func everydayNames(_ query: String, _ expected: String) { #expect(find(query).first == expected, "\(query): \(find(query).prefix(4))") }

    @Test func bicepsCurlFindsOnlyBicepsCurls() {
        #expect(Set(find("biceps curl").prefix(4)) == ["barbell-curl", "dumbbell-curl", "cable-curl", "machine-biceps-curl"])
    }

    @Test func searchStillFindsMusclesAndRejectsNonsense() {
        #expect(find("triceps").contains("triceps-pushdown") && find("triceps hantle").count < find("triceps").count)
        #expect(find("qwerty").isEmpty && find("!!").isEmpty && find("").count == ExerciseCatalog.all.count)
    }

    @Test(arguments: [
        ("Wyciskanie na skosie Hammer Strength", MuscleGroup.chest), ("Butterfly Technogym", .chest), ("Suwnica 45 stopni", .quads),
        ("Wiosłowanie na maszynie", .lats), ("Uginanie na modlitewniku na biceps", .biceps), ("Maszyna na triceps", .triceps),
        ("Przysiad bułgarski", .quads), ("Odwodzenie nogi na wyciągu, pośladki", .glutes), ("Prostowanie nóg jednonóż", .quads),
        ("Biceps Curl", .biceps), ("Technogym Chest Press", .chest), ("Seated Leg Curl", .hamstrings), ("Vertical Traction", .lats), ("Incline chest press", .chest),
    ])
    func suggestsMuscles(_ name: String, _ muscle: MuscleGroup) {
        let found = ExerciseFinder.suggestion(for: name)
        #expect(found?.muscles.contains(MuscleInvolvement(muscle, .primary)) == true, "\(name): \(String(describing: found?.model?.name)) \(found?.muscles ?? [])")
    }

    @Test(arguments: ["Wyciskanie", "Hantle", "Maszyna Technogym", "Press", "Machine", "Moje ćwiczenie", "", "Rozgrzewka"])
    func saysNothingWhenUnsure(_ name: String) {
        #expect(ExerciseFinder.suggestion(for: name) == nil, "\(String(describing: ExerciseFinder.suggestion(for: name)?.model?.name))")
    }

    @Test func aliasesBelongToRealExercises() {
        #expect(Set(ExerciseFinder.aliases.keys) == Set(ExerciseCatalog.all.map(\.id)) && Set(ExerciseFinder.englishNames.keys) == Set(ExerciseCatalog.all.map(\.id)))
    }
}
