import Foundation

/// Finds exercises by the names people use in a gym, and suggests muscles for an exercise that isn't in the catalog.
/// Everything is decided on the phone from the built-in catalog.
public enum ExerciseFinder {
    /// The usual English name, as printed on gym machines. Shown next to the Polish one.
    public static let englishNames: [String: String] = [
        "machine-chest-press": "Machine Chest Press",
        "barbell-bench-press": "Barbell Bench Press",
        "incline-bench-press": "Incline Bench Press",
        "dumbbell-bench-press": "Dumbbell Bench Press",
        "incline-dumbbell-press": "Incline Dumbbell Press",
        "pec-fly-machine": "Pec Fly",
        "cable-fly": "Cable Fly",
        "push-up": "Push-Up",
        "chest-dip": "Dips",
        "assisted-dip": "Assisted Dip",
        "lat-pulldown": "Lat Pulldown",
        "iso-lateral-pulldown": "Iso-Lateral Pulldown",
        "straight-arm-pulldown": "Straight-Arm Pulldown",
        "seated-cable-row": "Seated Cable Row",
        "barbell-row": "Barbell Row",
        "dumbbell-row": "Dumbbell Row",
        "pull-up": "Pull-Up",
        "assisted-pull-up": "Assisted Pull-Up",
        "chin-up": "Chin-Up",
        "face-pull": "Face Pull",
        "back-extension": "Back Extension",
        "deadlift": "Deadlift",
        "overhead-press": "Overhead Press",
        "shoulder-press-machine": "Machine Shoulder Press",
        "dumbbell-shoulder-press": "Dumbbell Shoulder Press",
        "lateral-raise": "Lateral Raise",
        "cable-lateral-raise": "Cable Lateral Raise",
        "rear-delt-fly": "Rear Delt Fly",
        "rear-delt-machine": "Rear Delt Machine",
        "shrug": "Shrug",
        "barbell-curl": "Barbell Biceps Curl",
        "dumbbell-curl": "Dumbbell Biceps Curl",
        "hammer-curl": "Hammer Curl",
        "cable-curl": "Cable Biceps Curl",
        "machine-biceps-curl": "Machine Biceps Curl",
        "triceps-pushdown": "Triceps Pushdown",
        "machine-triceps-press": "Seated Triceps Press",
        "overhead-triceps-extension": "Overhead Triceps Extension",
        "skull-crusher": "Skull Crusher",
        "wrist-curl": "Wrist Curl",
        "back-squat": "Back Squat",
        "goblet-squat": "Goblet Squat",
        "leg-press": "Leg Press",
        "hack-squat": "Hack Squat",
        "leg-extension": "Leg Extension",
        "leg-curl": "Leg Curl",
        "romanian-deadlift": "Romanian Deadlift",
        "hip-thrust": "Hip Thrust",
        "walking-lunge": "Walking Lunge",
        "hip-adduction": "Hip Adduction",
        "hip-abduction": "Hip Abduction",
        "standing-calf-raise": "Standing Calf Raise",
        "seated-calf-raise": "Seated Calf Raise",
        "tibialis-raise": "Tibialis Raise",
        "crunch": "Crunch",
        "cable-crunch": "Cable Crunch",
        "hanging-leg-raise": "Hanging Leg Raise",
        "russian-twist": "Russian Twist",
        "plank": "Plank",
        "side-plank": "Side Plank",
    ]

    /// Everyday Polish names and other labels found on machines.
    static let aliases: [String: [String]] = [
        "machine-chest-press": ["seated chest press", "vertical press", "chest press", "maszyna na klatkę", "wyciskanie siedząc na klatkę", "hammer strength klatka"],
        "barbell-bench-press": ["bench press", "ławka płaska", "wyciskanie na ławce", "klata na ławce"],
        "incline-bench-press": ["incline bench press", "skos dodatni sztanga", "góra klatki"],
        "dumbbell-bench-press": ["dumbbell press", "hantle na ławce płaskiej"],
        "incline-dumbbell-press": ["incline press", "incline dumbbell press", "skos hantle"],
        "pec-fly-machine": ["pectoral machine", "chest fly", "butterfly", "pec deck", "pec fly", "motylek", "motyl"],
        "cable-fly": ["brama", "cable fly", "cable crossover", "krzyżowanie linek", "rozpiętki w bramie"],
        "push-up": ["push up", "pushup"],
        "chest-dip": ["dips", "pompki na poręczach"],
        "assisted-dip": ["assisted dip", "maszyna do dipów"],
        "lat-pulldown": ["vertical traction", "lat machine", "lat pulldown", "wyciąg górny", "ściąganie drążka wyciągu górnego", "maszyna na plecy"],
        "iso-lateral-pulldown": ["iso lateral front lat pulldown", "iso lateral wide pulldown", "hammer strength pulldown", "ściąganie hammer"],
        "straight-arm-pulldown": ["arm down", "straight arm pulldown", "narciarz", "pullover na wyciągu", "ściąganie drążka prostymi rękami"],
        "seated-cable-row": ["low row", "row machine", "rowing machine", "seated row", "cable row", "wyciąg dolny", "przyciąganie drążka do brzucha"],
        "barbell-row": ["barbell row", "wiosło sztangą w opadzie"],
        "dumbbell-row": ["dumbbell row", "wiosło hantlem"],
        "pull-up": ["pull up", "pullup", "drążek"],
        "assisted-pull-up": ["assisted pull up", "gravitron", "podciąganie na maszynie", "podciąganie z gumą"],
        "chin-up": ["chin up"],
        "face-pull": ["facepull", "przyciąganie liny do twarzy"],
        "back-extension": ["lower back", "back extension", "ławka rzymska", "prostowniki grzbietu", "hyperextension"],
        "deadlift": ["deadlift", "ciąg klasyczny"],
        "overhead-press": ["ohp", "overhead press", "military press", "wyciskanie żołnierskie"],
        "shoulder-press-machine": ["seated shoulder press", "shoulder press", "maszyna na barki"],
        "dumbbell-shoulder-press": ["dumbbell shoulder press", "wyciskanie hantli na barki"],
        "lateral-raise": ["lateral raise", "wznosy hantli bokiem", "unoszenie hantli bokiem"],
        "cable-lateral-raise": ["cable lateral raise"],
        "rear-delt-fly": ["reverse fly", "rear delt", "tylny bark hantle"],
        "rear-delt-machine": ["reverse pec deck", "reverse fly", "rear delt", "tylny bark maszyna", "odwrotny butterfly"],
        "shrug": ["shrugs", "wzruszanie ramionami", "kaptury"],
        "barbell-curl": ["barbell curl", "biceps sztanga", "uginanie ramion ze sztangą"],
        "dumbbell-curl": ["dumbbell curl", "biceps hantle", "uginanie ramion z hantlami"],
        "hammer-curl": ["hammer curl", "młotki"],
        "cable-curl": ["cable curl", "biceps wyciąg"],
        "machine-biceps-curl": ["arm curl", "biceps curl", "preacher curl machine", "biceps maszyna", "maszyna na biceps", "modlitewnik na maszynie"],
        "machine-triceps-press": ["triceps press", "seated dip", "maszyna na triceps", "triceps maszyna"],
        "triceps-pushdown": ["arm extension", "rope pushdown", "triceps pushdown", "ściąganie liny na triceps", "triceps wyciąg", "prostowanie ramion na wyciągu"],
        "overhead-triceps-extension": ["overhead triceps extension", "triceps nad głową"],
        "skull-crusher": ["skull crusher", "francuz"],
        "wrist-curl": ["wrist curl", "przedramiona"],
        "back-squat": ["squat", "siady"],
        "goblet-squat": ["goblet squat"],
        "leg-press": ["leg press", "prasa na nogi", "wypychanie ciężaru na suwnicy"],
        "hack-squat": ["hack squat", "hak maszyna"],
        "leg-extension": ["quad extension", "leg extension", "wyprosty nóg", "maszyna na czworogłowe"],
        "leg-curl": ["seated leg curl", "lying leg curl", "prone leg curl", "leg curl", "maszyna na dwugłowe"],
        "romanian-deadlift": ["rdl", "romanian deadlift", "martwy ciąg na prostych nogach"],
        "hip-thrust": ["glute machine", "glute press", "unoszenie bioder", "maszyna na pośladki", "glute bridge"],
        "walking-lunge": ["lunges", "zakroki"],
        "hip-adduction": ["adductor", "inner thigh", "adduktor", "hip adduction", "maszyna na przywodziciele"],
        "hip-abduction": ["abductor", "outer thigh", "abduktor", "hip abduction", "maszyna na odwodziciele"],
        "standing-calf-raise": ["calf machine", "calf raise", "łydki stojąc", "maszyna na łydki"],
        "seated-calf-raise": ["seated calf raise", "łydki siedząc"],
        "tibialis-raise": ["tibialis raise"],
        "crunch": ["abdominal crunch", "ab crunch", "sit up", "crunches", "spięcia brzucha"],
        "cable-crunch": ["cable crunch", "allahy", "modlitewnik brzuch"],
        "hanging-leg-raise": ["leg raise", "wznosy nóg na drążku"],
        "russian-twist": ["rotary torso", "skręty tułowia"],
        "plank": ["plank"],
        "side-plank": ["side plank"],
    ]

    private static func names(of slug: String, _ name: String) -> [String] { [name] + (englishNames[slug].map { [$0] } ?? []) + (aliases[slug] ?? []) }

    // MARK: Search

    /// How well an exercise fits the typed text. Nil when a word is missing. Every word has to be found somewhere.
    public static func score(_ query: String, slug: String, name: String, extra: [String]) -> Int? {
        let words = tokens(query)
        guard !words.isEmpty else { return query.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : nil }
        let names = tokens((names(of: slug, name)).joined(separator: " "))
        let others = tokens(extra.joined(separator: " "))
        var total = 0
        for word in words {
            if names.contains(where: { fits(word, $0) }) { total += 2 } else if others.contains(where: { fits(word, $0) }) { total += 1 } else { return nil }
        }
        return total
    }

    // MARK: Suggestion

    public struct Suggestion: Equatable, Sendable {
        public var muscles: [MuscleInvolvement]
        public var category: ExerciseCategory
        /// The similar built-in exercise. Nil when only a muscle was named.
        public var model: ExerciseDefinition?
    }

    /// Nil when the name says too little. "Wyciskanie" alone can be chest or shoulders, so it gives no suggestion.
    public static func suggestion(for name: String) -> Suggestion? {
        let words = Set(tokens(name))
        // Equipment alone, such as "hantle", doesn't describe a movement.
        let telling = words.filter { word in !equipmentWords.contains { fits(word, $0) } }
        guard !telling.isEmpty else { return nil }

        let ranked = index.map { entry in (entry.exercise, words.filter { w in entry.words.contains { fits(w, $0) } }) }
            .filter { !$0.1.isDisjoint(with: telling) }
            // A name that is typed in full beats one that only shares a word: "butterfly" is not "odwrotny butterfly".
            .map { ($0.0, weight($0.1), weight($0.1) + 0.5 * coverage($0.0, words)) }
            .sorted { $0.2 > $1.2 }
        if let best = ranked.first, best.1 >= weight(words) * 0.6 {
            let equals = ranked.prefix { $0.2 >= best.2 * 0.999 }.map(\.0)
            // Equally good matches have to agree on a main muscle.
            if !equals.map(primary).reduce(primary(best.0), { $0.intersection($1) }).isEmpty {
                return Suggestion(muscles: best.0.muscles, category: best.0.category, model: best.0)
            }
        }
        for (muscle, category, keys) in muscleWords where telling.contains(where: { w in keys.contains { fits(w, $0) } }) {
            return Suggestion(muscles: [MuscleInvolvement(muscle, .primary)], category: category, model: nil)
        }
        return nil
    }

    private static func primary(_ exercise: ExerciseDefinition) -> Set<MuscleGroup> { Set(exercise.muscles.filter { $0.role == .primary }.map(\.muscle)) }

    /// Share of the best matching name that was typed.
    private static func coverage(_ exercise: ExerciseDefinition, _ words: Set<String>) -> Double {
        names(of: exercise.id, exercise.name).map { name in
            let parts = tokens(name)
            return Double(parts.count { part in words.contains { fits($0, part) } }) / Double(max(parts.count, 1))
        }.max() ?? 0
    }

    private static let index: [(exercise: ExerciseDefinition, words: [String])] = ExerciseCatalog.all.map {
        ($0, tokens((names(of: $0.id, $0.name)).joined(separator: " ")))
    }

    /// Rare words say more than common ones. Unknown words, such as a machine's brand, count a little.
    private static func weight(_ words: Set<String>) -> Double {
        words.map { word in
            let hits = index.count { $0.words.contains { fits(word, $0) } }
            return hits == 0 ? 0.7 : log(Double(index.count + 1) / Double(hits))
        }.reduce(0, +)
    }

    private static let equipmentWords = tokens("sztanga hantle hantel maszyna wyciąg masa ciało kettlebell guma machine cable barbell dumbbell stojąc siedząc leżąc ławka ćwiczenie")
    private static let muscleWords: [(MuscleGroup, ExerciseCategory, [String])] = [
        (.triceps, .arms, tokens("triceps")), (.biceps, .arms, tokens("biceps")), (.forearms, .arms, tokens("przedramiona przedramię")),
        (.glutes, .legs, tokens("pośladki pośladkowe glute")), (.calves, .legs, tokens("łydki łydka")), (.quads, .legs, tokens("czworogłowe quad")),
        (.hamstrings, .legs, tokens("dwugłowe hamstring")), (.adductors, .legs, tokens("przywodziciele")),
        (.obliques, .core, tokens("skośne")), (.abs, .core, tokens("brzuch")), (.traps, .back, tokens("kaptury czworoboczny")),
        (.lats, .back, tokens("najszerszy plecy")), (.chest, .chest, tokens("klatka klata chest")), (.sideDelts, .shoulders, tokens("barki bark")),
    ]

    // MARK: Words

    private static let ignored: Set<String> = ["na", "do", "w", "we", "z", "ze", "i", "dla", "po", "od", "the", "on", "of", "with"]

    static func tokens(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "ł", with: "l")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "pl"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && !ignored.contains($0) }
    }

    /// Compares words without their endings, because Polish changes them: klatka, klatkę, klatki.
    static func fits(_ typed: String, _ known: String) -> Bool {
        let ending = typed.count >= 7 ? 2 : typed.count >= 5 ? 1 : 0
        return known.hasPrefix(typed.dropLast(ending))
    }
}
