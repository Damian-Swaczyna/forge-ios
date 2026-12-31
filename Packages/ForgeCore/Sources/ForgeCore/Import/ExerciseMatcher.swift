import Foundation

/// Finds the built-in exercise for a name from another app. Rather none than a wrong one: the user picks what is left.
public enum ExerciseMatcher {
    /// Names that say it differently than FORGE. The way those apps write them: movement, then equipment in brackets.
    static let known: [String: String] = [
        "bench press": "barbell-bench-press", "bench press (smith machine)": "smith-bench-press", "bench press (machine)": "machine-chest-press",
        "chest press": "machine-chest-press", "iso-lateral chest press (machine)": "machine-chest-press", "incline chest press (machine)": "incline-chest-press-machine",
        "chest fly (machine)": "pec-fly-machine", "chest fly": "pec-fly-machine", "pec deck": "pec-fly-machine", "pec deck (machine)": "pec-fly-machine", "butterfly (pec deck)": "pec-fly-machine",
        "chest fly (dumbbell)": "dumbbell-fly", "chest fly (cable)": "cable-fly", "cable crossover": "cable-fly", "cable fly crossovers": "cable-fly", "low cable fly crossovers": "low-cable-fly",
        "pullover (dumbbell)": "dumbbell-pullover", "pullover (machine)": "pullover-machine",
        "push up": "push-up", "chest dip": "chest-dip", "chest dip (assisted)": "assisted-dip", "triceps dip": "chest-dip", "triceps dip (assisted)": "assisted-dip",
        "lat pulldown (machine)": "lat-pulldown", "lat pulldown - close grip (cable)": "close-grip-pulldown", "straight arm lat pulldown (cable)": "straight-arm-pulldown",
        "seated row (cable)": "seated-cable-row", "seated cable row - v grip (cable)": "seated-cable-row", "seated cable row - bar grip": "seated-cable-row", "seated cable row - bar wide grip": "seated-cable-row",
        "seated row (machine)": "seated-row-machine", "iso-lateral row (machine)": "seated-row-machine", "single arm cable row": "one-arm-cable-row",
        "bent over row (barbell)": "barbell-row", "bent over row (dumbbell)": "dumbbell-row", "bent over one arm row (dumbbell)": "dumbbell-row", "chest supported incline row (dumbbell)": "incline-dumbbell-row",
        "pull up": "pull-up", "pull up (assisted)": "assisted-pull-up", "chin up": "chin-up",
        "face pull (cable)": "face-pull", "back extension (hyperextension)": "back-extension", "deadlift (barbell)": "deadlift",
        "overhead press (barbell)": "overhead-press", "strict military press (barbell)": "overhead-press", "standing military press (barbell)": "overhead-press", "seated overhead press (barbell)": "overhead-press",
        "overhead press (dumbbell)": "dumbbell-shoulder-press", "seated overhead press (dumbbell)": "dumbbell-shoulder-press", "shoulder press (dumbbell)": "dumbbell-shoulder-press",
        "shoulder press (machine)": "shoulder-press-machine", "seated shoulder press (machine)": "shoulder-press-machine", "shoulder press (machine plates)": "shoulder-press-machine",
        "front raise (dumbbell)": "front-raise", "lateral raise (dumbbell)": "lateral-raise", "rear delt reverse fly (dumbbell)": "rear-delt-fly", "reverse fly (dumbbell)": "rear-delt-fly",
        "rear delt reverse fly (cable)": "cable-rear-delt-fly", "reverse fly (cable)": "cable-rear-delt-fly", "rear delt reverse fly (machine)": "rear-delt-machine", "reverse fly (machine)": "rear-delt-machine",
        "shrug (dumbbell)": "shrug", "shrug (barbell)": "barbell-shrug", "upright row (barbell)": "upright-row",
        "bicep curl (barbell)": "barbell-curl", "bicep curl (dumbbell)": "dumbbell-curl", "bicep curl (cable)": "cable-curl", "bicep curl (machine)": "machine-biceps-curl",
        "preacher curl (barbell)": "preacher-curl", "reverse curl (barbell)": "reverse-curl", "concentration curl (dumbbell)": "concentration-curl", "seated incline curl (dumbbell)": "incline-dumbbell-curl",
        "incline curl (dumbbell)": "incline-dumbbell-curl", "hammer curl (dumbbell)": "hammer-curl", "hammer curl (cable)": "rope-hammer-curl", "rope cable curl": "rope-hammer-curl",
        "triceps pushdown (cable)": "triceps-pushdown", "triceps pushdown (cable - straight bar)": "triceps-pushdown", "triceps rope pushdown": "triceps-pushdown", "triceps pushdown": "triceps-pushdown",
        "triceps extension (machine)": "machine-triceps-extension", "seated triceps press (machine)": "machine-triceps-press", "seated dip machine": "machine-triceps-press",
        "triceps extension (cable)": "overhead-triceps-extension", "overhead triceps extension (cable)": "overhead-triceps-extension", "triceps extension (dumbbell)": "dumbbell-triceps-extension",
        "skullcrusher (barbell)": "skull-crusher", "triceps kickback (dumbbell)": "triceps-kickback", "bench press - close grip (barbell)": "close-grip-bench-press", "bench dip": "bench-dip",
        "squat (barbell)": "back-squat", "full squat": "back-squat", "front squat (barbell)": "front-squat", "squat (smith machine)": "smith-squat", "goblet squat (dumbbell)": "goblet-squat",
        "leg press": "leg-press", "leg press (machine)": "leg-press", "leg press horizontal (machine)": "horizontal-leg-press", "seated leg press (machine)": "horizontal-leg-press",
        "hack squat (machine)": "hack-squat", "leg extension (machine)": "leg-extension", "seated leg curl (machine)": "leg-curl", "lying leg curl (machine)": "lying-leg-curl",
        "romanian deadlift (barbell)": "romanian-deadlift", "romanian deadlift (dumbbell)": "dumbbell-romanian-deadlift", "sumo deadlift (barbell)": "sumo-deadlift",
        "hip thrust (barbell)": "hip-thrust", "hip thrust (machine)": "hip-thrust-machine", "glute kickback (machine)": "glute-kickback-machine",
        "lunge (dumbbell)": "walking-lunge", "walking lunge (dumbbell)": "walking-lunge", "bulgarian split squat": "bulgarian-split-squat", "bulgarian split squat (dumbbell)": "bulgarian-split-squat",
        "step up": "step-up", "dumbbell step up": "step-up", "kettlebell swing": "kettlebell-swing",
        "hip adduction (machine)": "hip-adduction", "hip adductor (machine)": "hip-adduction", "hip abduction (machine)": "hip-abduction", "hip abductor (machine)": "hip-abduction",
        "standing calf raise (machine)": "standing-calf-raise", "seated calf raise (machine)": "seated-calf-raise", "seated calf raise (plate loaded)": "seated-calf-raise", "calf press on leg press": "leg-press-calf-raise", "calf press (machine)": "leg-press-calf-raise",
        "crunch (machine)": "ab-crunch-machine", "crunch (cable)": "cable-crunch", "hanging leg raise": "hanging-leg-raise", "hanging knee raise": "hanging-leg-raise",
        "leg raise parallel bars": "captains-chair-leg-raise", "knee raise (captain's chair)": "captains-chair-leg-raise", "lying leg raise": "lying-leg-raise", "ab wheel": "ab-wheel",
        "torso rotation (machine)": "rotary-torso-machine", "cable twist": "cable-woodchop",
        "treadmill": "treadmill-run", "running (treadmill)": "treadmill-run", "running": "outdoor-run", "walking": "outdoor-walk", "cycling": "outdoor-cycling", "cycling (indoor)": "stationary-bike",
        "elliptical machine": "elliptical", "elliptical trainer": "elliptical", "rowing (machine)": "rowing-ergometer", "rowing machine": "rowing-ergometer", "stair machine": "stair-climber", "stair machine (steps)": "stair-climber",
        "air bike": "air-bike", "jump rope": "jump-rope", "jumping rope": "jump-rope", "swimming": "swimming",
    ]
    private static let equipment: [String: Set<Equipment>] = ["barbell": [.barbell], "dumbbell": [.dumbbell], "cable": [.cable], "machine": [.machine], "kettlebell": [.kettlebell]]

    /// The words of the English name without its equipment. Exercises that share them can only be told apart by the equipment.
    private static let index: [Set<String>: [ExerciseDefinition]] = {
        let ignored = Set(equipment.keys).union(["seated"])
        return Dictionary(grouping: ExerciseCatalog.all) { e in Set(ExerciseFinder.tokens(ExerciseFinder.englishNames[e.id] ?? e.name)).subtracting(ignored) }
    }()

    static func clean(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "’", with: "'").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The slug, or nil when the name isn't clear enough.
    public static func slug(for name: String) -> String? {
        let clean = clean(name)
        if let slug = known[clean] { return slug }
        if let exact = ExerciseCatalog.all.first(where: { self.clean($0.name) == clean || ExerciseFinder.englishNames[$0.id].map(self.clean) == clean }) { return exact.id }
        // "Movement (Equipment)", where the equipment has to agree.
        guard clean.hasSuffix(")"), let open = clean.lastIndex(of: "("), let allowed = equipment[String(clean[clean.index(after: open)...].dropLast())] else { return nil }
        let words = Set(ExerciseFinder.tokens(String(clean[..<open])))
        guard !words.isEmpty else { return nil }
        let found = (index[words] ?? []).filter { allowed.contains($0.equipment) }
        return found.count == 1 ? found[0].id : nil
    }

    /// How an exercise that FORGE doesn't have is logged, read from its sets.
    public static func kind(of sets: [SetRecord]) -> ExerciseKind {
        if sets.contains(where: { $0.reps > 0 }) { return sets.contains { $0.weightKg > 0 } ? .weighted : .bodyweight }
        return sets.contains { ($0.distanceMeters ?? 0) > 0 } ? .cardio : .timed
    }
    public static func equipment(in name: String) -> Equipment {
        let clean = clean(name)
        return equipment.first { clean.contains($0.key) }?.value.first ?? .other
    }
}
