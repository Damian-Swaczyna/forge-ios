import Foundation

/// Finds exercises by the names people use in a gym, and suggests muscles for an exercise that isn't in the catalog.
/// Everything is decided on the phone from the built-in catalog.
public enum ExerciseFinder {
    /// The usual English name, as printed on gym machines. Shown next to the Polish one.
    public static let englishNames: [String: String] = [
        "machine-chest-press": "Machine Chest Press",
        "incline-chest-press-machine": "Incline Chest Press Machine",
        "decline-chest-press-machine": "Decline Chest Press Machine",
        "barbell-bench-press": "Barbell Bench Press",
        "incline-bench-press": "Incline Bench Press",
        "decline-bench-press": "Decline Bench Press",
        "smith-bench-press": "Smith Machine Bench Press",
        "dumbbell-bench-press": "Dumbbell Bench Press",
        "incline-dumbbell-press": "Incline Dumbbell Press",
        "dumbbell-fly": "Dumbbell Fly",
        "dumbbell-pullover": "Dumbbell Pullover",
        "pec-fly-machine": "Pec Fly",
        "cable-fly": "Cable Fly",
        "low-cable-fly": "Low Cable Fly",
        "push-up": "Push-Up",
        "chest-dip": "Dips",
        "assisted-dip": "Assisted Dip",
        "lat-pulldown": "Lat Pulldown",
        "iso-lateral-pulldown": "Iso-Lateral Pulldown",
        "close-grip-pulldown": "Close-Grip Pulldown",
        "straight-arm-pulldown": "Straight-Arm Pulldown",
        "pullover-machine": "Pullover Machine",
        "seated-cable-row": "Seated Cable Row",
        "seated-row-machine": "Seated Row Machine",
        "one-arm-cable-row": "One-Arm Cable Row",
        "barbell-row": "Barbell Row",
        "t-bar-row": "T-Bar Row",
        "dumbbell-row": "Dumbbell Row",
        "incline-dumbbell-row": "Chest-Supported Dumbbell Row",
        "pull-up": "Pull-Up",
        "assisted-pull-up": "Assisted Pull-Up",
        "chin-up": "Chin-Up",
        "face-pull": "Face Pull",
        "back-extension": "Back Extension",
        "back-extension-machine": "Back Extension Machine",
        "deadlift": "Deadlift",
        "overhead-press": "Overhead Press",
        "shoulder-press-machine": "Machine Shoulder Press",
        "smith-shoulder-press": "Smith Machine Shoulder Press",
        "dumbbell-shoulder-press": "Dumbbell Shoulder Press",
        "arnold-press": "Arnold Press",
        "front-raise": "Front Raise",
        "lateral-raise": "Lateral Raise",
        "lateral-raise-machine": "Lateral Raise Machine",
        "cable-lateral-raise": "Cable Lateral Raise",
        "rear-delt-fly": "Rear Delt Fly",
        "cable-rear-delt-fly": "Cable Rear Delt Fly",
        "rear-delt-machine": "Rear Delt Machine",
        "shrug": "Shrug",
        "barbell-shrug": "Barbell Shrug",
        "upright-row": "Upright Row",
        "cable-external-rotation": "Cable External Rotation",
        "barbell-curl": "Barbell Biceps Curl",
        "preacher-curl": "Preacher Curl",
        "reverse-curl": "Reverse Curl",
        "dumbbell-curl": "Dumbbell Biceps Curl",
        "incline-dumbbell-curl": "Incline Dumbbell Curl",
        "concentration-curl": "Concentration Curl",
        "hammer-curl": "Hammer Curl",
        "rope-hammer-curl": "Rope Hammer Curl",
        "cable-curl": "Cable Biceps Curl",
        "machine-biceps-curl": "Machine Biceps Curl",
        "triceps-pushdown": "Triceps Pushdown",
        "machine-triceps-press": "Seated Triceps Press",
        "machine-triceps-extension": "Triceps Extension Machine",
        "overhead-triceps-extension": "Overhead Triceps Extension",
        "dumbbell-triceps-extension": "Dumbbell Triceps Extension",
        "triceps-kickback": "Triceps Kickback",
        "skull-crusher": "Skull Crusher",
        "close-grip-bench-press": "Close-Grip Bench Press",
        "bench-dip": "Bench Dip",
        "wrist-curl": "Wrist Curl",
        "back-squat": "Back Squat",
        "front-squat": "Front Squat",
        "smith-squat": "Smith Machine Squat",
        "goblet-squat": "Goblet Squat",
        "leg-press": "Leg Press",
        "horizontal-leg-press": "Seated Leg Press",
        "hack-squat": "Hack Squat",
        "leg-extension": "Leg Extension",
        "leg-curl": "Leg Curl",
        "lying-leg-curl": "Lying Leg Curl",
        "romanian-deadlift": "Romanian Deadlift",
        "dumbbell-romanian-deadlift": "Dumbbell Romanian Deadlift",
        "sumo-deadlift": "Sumo Deadlift",
        "hip-thrust": "Hip Thrust",
        "hip-thrust-machine": "Hip Thrust Machine",
        "glute-kickback-machine": "Glute Kickback Machine",
        "cable-glute-kickback": "Cable Glute Kickback",
        "walking-lunge": "Walking Lunge",
        "bulgarian-split-squat": "Bulgarian Split Squat",
        "step-up": "Step-Up",
        "kettlebell-swing": "Kettlebell Swing",
        "hip-adduction": "Hip Adduction",
        "hip-abduction": "Hip Abduction",
        "standing-calf-raise": "Standing Calf Raise",
        "seated-calf-raise": "Seated Calf Raise",
        "leg-press-calf-raise": "Leg Press Calf Raise",
        "tibialis-raise": "Tibialis Raise",
        "crunch": "Crunch",
        "cable-crunch": "Cable Crunch",
        "ab-crunch-machine": "Ab Crunch Machine",
        "hanging-leg-raise": "Hanging Leg Raise",
        "captains-chair-leg-raise": "Captain’s Chair Leg Raise",
        "lying-leg-raise": "Lying Leg Raise",
        "ab-wheel": "Ab Wheel Rollout",
        "russian-twist": "Russian Twist",
        "rotary-torso-machine": "Rotary Torso Machine",
        "cable-woodchop": "Cable Woodchop",
        "plank": "Plank",
        "side-plank": "Side Plank",
        "treadmill-run": "Treadmill Run",
        "treadmill-walk": "Treadmill Walk",
        "elliptical": "Elliptical Trainer",
        "stationary-bike": "Stationary Bike",
        "recumbent-bike": "Recumbent Bike",
        "air-bike": "Air Bike",
        "rowing-ergometer": "Rowing Ergometer",
        "stair-climber": "Stair Climber",
        "ski-ergometer": "Ski Ergometer",
        "jump-rope": "Jump Rope",
        "outdoor-run": "Outdoor Run",
        "outdoor-walk": "Walk",
        "outdoor-cycling": "Outdoor Cycling",
        "swimming": "Swimming",
    ]

    /// Everyday Polish names and other labels found on machines.
    static let aliases: [String: [String]] = [
        "machine-chest-press": ["seated chest press", "vertical press", "chest press", "maszyna na klatkę", "wyciskanie siedząc na klatkę", "hammer strength klatka"],
        "incline-chest-press-machine": ["incline chest press", "incline press machine", "maszyna góra klatki"],
        "decline-chest-press-machine": ["decline chest press", "decline press machine", "maszyna dół klatki"],
        "barbell-bench-press": ["bench press", "ławka płaska", "wyciskanie na ławce", "klata na ławce"],
        "incline-bench-press": ["incline bench press", "skos dodatni sztanga", "góra klatki"],
        "decline-bench-press": ["skos ujemny", "dół klatki sztanga"],
        "smith-bench-press": ["smith bench press", "suwnica smitha klatka"],
        "dumbbell-bench-press": ["dumbbell press", "hantle na ławce płaskiej"],
        "incline-dumbbell-press": ["incline press", "incline dumbbell press", "skos hantle"],
        "dumbbell-fly": ["chest fly hantle", "rozpiętki leżąc"],
        "dumbbell-pullover": ["pullover hantel"],
        "pec-fly-machine": ["pectoral machine", "chest fly", "butterfly", "pec deck", "pec fly", "motylek", "motyl"],
        "cable-fly": ["brama", "cable fly", "cable crossover", "krzyżowanie linek", "rozpiętki w bramie"],
        "low-cable-fly": ["low to high cable fly", "brama od dołu", "góra klatki wyciąg"],
        "push-up": ["push up", "pushup"],
        "chest-dip": ["dips", "pompki na poręczach"],
        "assisted-dip": ["assisted dip", "maszyna do dipów"],
        "lat-pulldown": ["vertical traction", "lat machine", "lat pulldown", "wyciąg górny", "ściąganie drążka wyciągu górnego", "maszyna na plecy"],
        "iso-lateral-pulldown": ["iso lateral front lat pulldown", "iso lateral wide pulldown", "hammer strength pulldown", "ściąganie hammer"],
        "close-grip-pulldown": ["close grip lat pulldown", "v bar pulldown", "ściąganie drążka wąsko"],
        "straight-arm-pulldown": ["arm down", "straight arm pulldown", "narciarz", "pullover na wyciągu", "ściąganie drążka prostymi rękami"],
        "pullover-machine": ["lat pullover", "maszyna pullover"],
        "seated-cable-row": ["low row", "seated row", "cable row", "wyciąg dolny", "przyciąganie drążka do brzucha"],
        "seated-row-machine": ["machine row", "row machine", "chest supported row machine", "iso lateral row", "hammer strength row", "maszyna do wiosłowania"],
        "one-arm-cable-row": ["single arm cable row", "przyciąganie linki jednorącz"],
        "barbell-row": ["barbell row", "wiosło sztangą w opadzie"],
        "t-bar-row": ["t bar row", "wiosłowanie końcem sztangi"],
        "dumbbell-row": ["dumbbell row", "wiosło hantlem"],
        "incline-dumbbell-row": ["chest supported row", "incline row"],
        "pull-up": ["pull up", "pullup", "drążek"],
        "assisted-pull-up": ["assisted pull up", "gravitron", "podciąganie na maszynie", "podciąganie z gumą"],
        "chin-up": ["chin up"],
        "face-pull": ["facepull", "przyciąganie liny do twarzy"],
        "back-extension": ["lower back", "back extension", "ławka rzymska", "prostowniki grzbietu", "hyperextension"],
        "back-extension-machine": ["lower back machine", "seated back extension", "maszyna na prostowniki"],
        "deadlift": ["deadlift", "ciąg klasyczny"],
        "overhead-press": ["ohp", "overhead press", "military press", "wyciskanie żołnierskie"],
        "shoulder-press-machine": ["seated shoulder press", "shoulder press", "maszyna na barki"],
        "smith-shoulder-press": ["smith shoulder press", "suwnica smitha barki"],
        "dumbbell-shoulder-press": ["dumbbell shoulder press", "wyciskanie hantli na barki"],
        "arnold-press": ["arnoldki"],
        "front-raise": ["wznosy hantli przodem", "unoszenie hantli przodem"],
        "lateral-raise": ["lateral raise", "wznosy hantli bokiem", "unoszenie hantli bokiem"],
        "lateral-raise-machine": ["side raise machine", "deltoid raise", "maszyna na boczny bark"],
        "cable-lateral-raise": ["cable lateral raise"],
        "rear-delt-fly": ["reverse fly", "rear delt", "tylny bark hantle"],
        "cable-rear-delt-fly": ["reverse cable fly", "tylny bark wyciąg"],
        "rear-delt-machine": ["reverse pec deck", "reverse fly", "rear delt", "tylny bark maszyna", "odwrotny butterfly"],
        "shrug": ["shrugs", "wzruszanie ramionami", "kaptury"],
        "barbell-shrug": ["kaptury sztanga"],
        "upright-row": ["wiosłowanie stojąc", "podciąganie do brody"],
        "cable-external-rotation": ["external rotation", "stożek rotatorów wyciąg"],
        "barbell-curl": ["barbell curl", "biceps sztanga", "uginanie ramion ze sztangą"],
        "preacher-curl": ["modlitewnik", "scott curl"],
        "reverse-curl": ["uginanie ze sztangą nachwytem"],
        "dumbbell-curl": ["dumbbell curl", "biceps hantle", "uginanie ramion z hantlami"],
        "incline-dumbbell-curl": ["biceps na ławce skośnej"],
        "concentration-curl": ["uginanie skoncentrowane"],
        "hammer-curl": ["hammer curl", "młotki"],
        "rope-hammer-curl": ["cable hammer curl", "młotki na wyciągu"],
        "cable-curl": ["cable curl", "biceps wyciąg"],
        "machine-biceps-curl": ["arm curl", "biceps curl", "preacher curl machine", "biceps maszyna", "maszyna na biceps", "modlitewnik na maszynie"],
        "machine-triceps-press": ["triceps press", "seated dip", "maszyna na triceps", "triceps maszyna"],
        "machine-triceps-extension": ["triceps extension", "seated triceps extension", "triceps maszyna prostowanie"],
        "triceps-pushdown": ["arm extension", "rope pushdown", "triceps pushdown", "ściąganie liny na triceps", "triceps wyciąg", "prostowanie ramion na wyciągu"],
        "overhead-triceps-extension": ["overhead triceps extension", "triceps nad głową"],
        "dumbbell-triceps-extension": ["hantel za głowę triceps", "francuz hantel"],
        "triceps-kickback": ["kickback triceps", "wyprosty w opadzie"],
        "skull-crusher": ["skull crusher", "francuz"],
        "close-grip-bench-press": ["wyciskanie sztangi wąsko"],
        "bench-dip": ["dipy na ławce", "pompki szwedzkie"],
        "wrist-curl": ["wrist curl", "przedramiona"],
        "back-squat": ["squat", "siady"],
        "front-squat": ["przysiad przedni"],
        "smith-squat": ["smith squat", "suwnica smitha nogi"],
        "goblet-squat": ["goblet squat"],
        "leg-press": ["leg press", "suwnica", "prasa na nogi", "wypychanie ciężaru na suwnicy"],
        "horizontal-leg-press": ["horizontal leg press", "prasa pozioma", "suwnica pozioma"],
        "hack-squat": ["hack squat", "hak maszyna"],
        "leg-extension": ["quad extension", "leg extension", "wyprosty nóg", "maszyna na czworogłowe"],
        "leg-curl": ["seated leg curl", "leg curl", "maszyna na dwugłowe"],
        "lying-leg-curl": ["prone leg curl", "uginanie nóg na brzuchu"],
        "romanian-deadlift": ["rdl", "romanian deadlift", "martwy ciąg na prostych nogach"],
        "dumbbell-romanian-deadlift": ["rdl hantle", "martwy ciąg z hantlami"],
        "sumo-deadlift": ["sumo"],
        "hip-thrust": ["glute machine", "glute press", "unoszenie bioder", "maszyna na pośladki", "glute bridge"],
        "hip-thrust-machine": ["glute drive", "booty builder", "maszyna hip thrust"],
        "glute-kickback-machine": ["glute kickback", "rear kick", "maszyna na pośladki stojąc"],
        "cable-glute-kickback": ["cable kickback", "pośladki wyciąg"],
        "walking-lunge": ["lunges", "zakroki"],
        "bulgarian-split-squat": ["split squat", "przysiad wykroczny"],
        "step-up": ["step up", "wejścia na ławkę", "wchodzenie na podest"],
        "kettlebell-swing": ["wymachy kettlebell", "swing kettlem"],
        "hip-adduction": ["adductor", "inner thigh", "adduktor", "hip adduction", "maszyna na przywodziciele"],
        "hip-abduction": ["abductor", "outer thigh", "abduktor", "hip abduction", "maszyna na odwodziciele"],
        "standing-calf-raise": ["calf machine", "calf raise", "łydki stojąc", "maszyna na łydki"],
        "seated-calf-raise": ["seated calf raise", "łydki siedząc"],
        "leg-press-calf-raise": ["calf press", "łydki na suwnicy"],
        "tibialis-raise": ["tibialis raise"],
        "crunch": ["abdominal crunch", "ab crunch", "sit up", "crunches", "spięcia brzucha"],
        "cable-crunch": ["cable crunch", "allahy", "modlitewnik brzuch"],
        "ab-crunch-machine": ["abdominal machine", "ab machine", "maszyna na brzuch"],
        "hanging-leg-raise": ["leg raise", "wznosy nóg na drążku"],
        "captains-chair-leg-raise": ["knee raise", "captains chair", "unoszenie kolan na poręczach"],
        "lying-leg-raise": ["wznosy nóg leżąc"],
        "ab-wheel": ["ab roller", "rollout", "kółko abs"],
        "russian-twist": ["rotary torso", "skręty tułowia"],
        "rotary-torso-machine": ["torso rotation", "maszyna na skośne"],
        "cable-woodchop": ["wood chop", "drwal"],
        "plank": ["plank"],
        "side-plank": ["side plank"],
        "treadmill-run": ["treadmill", "running", "bieganie na bieżni"],
        "treadmill-walk": ["incline walk", "marsz pod górę", "chodzenie na bieżni"],
        "elliptical": ["cross trainer", "crosstrainer", "arc trainer", "eliptyk", "trenażer eliptyczny"],
        "stationary-bike": ["upright bike", "spinning", "indoor cycling", "rowerek"],
        "recumbent-bike": ["rower z oparciem", "rowerek poziomy"],
        "air-bike": ["assault bike", "echo bike", "airbike"],
        "rowing-ergometer": ["rowing machine", "rower erg", "rowerg", "concept2", "wioślarz", "wiosła cardio"],
        "stair-climber": ["stairmaster", "stepper", "stepmill", "maszyna schody"],
        "ski-ergometer": ["ski erg", "skierg", "narty cardio"],
        "jump-rope": ["skipping rope", "skakanie na skakance"],
        "outdoor-run": ["bieganie", "jogging"],
        "outdoor-walk": ["spacer", "chodzenie", "hiking"],
        "outdoor-cycling": ["jazda na rowerze", "kolarstwo"],
        "swimming": ["basen", "kraul", "żabka"],
    ]

    private static func names(of slug: String, _ name: String) -> [String] { [name] + (englishNames[slug].map { [$0] } ?? []) + (aliases[slug] ?? []) }

    // MARK: Search

    /// The words of a built-in exercise, split once. Splitting them again for every typed letter made the list slow.
    private struct Words: Sendable {
        /// Every name on its own, because words of two names don't make a better match.
        let names: [[String]]
        let others: [String]
    }
    private static let known: [String: Words] = Dictionary(uniqueKeysWithValues: ExerciseCatalog.all.map { e in
        (e.id, Words(names: names(of: e.id, e.name).map(tokens), others: tokens(([e.equipment.title, e.category.title] + e.muscles.filter { $0.role == .primary }.map(\.muscle.name)).joined(separator: " "))))
    })

    /// The typed text, ready to be compared with many exercises.
    public struct Search: Sendable {
        private let words: [String]
        private let isBlank: Bool
        public init(_ query: String) {
            words = ExerciseFinder.tokens(query)
            isBlank = query.allSatisfy(\.isWhitespace)
        }

        /// How well an exercise fits. Nil when a word is missing: every word has to be found somewhere.
        /// `words` counts the found words, twice in a name. `closeness` says how much of one name was typed, from 0 to 1.
        /// `extra` is only read for exercises that aren't in the catalog.
        public func fit(slug: String, name: String, extra: @autoclosure () -> [String]) -> (words: Int, closeness: Double)? {
            guard !words.isEmpty else { return isBlank ? (0, 0) : nil }
            let entry = known[slug] ?? Words(names: [tokens(name)], others: tokens(extra().joined(separator: " ")))
            var total = 0
            for word in words {
                if entry.names.contains(where: { $0.contains { fits(word, $0) } }) { total += 2 } else if entry.others.contains(where: { fits(word, $0) }) { total += 1 } else { return nil }
            }
            let closeness = entry.names.map { parts in Double(parts.count { part in words.contains { fits($0, part) } }) / Double(max(parts.count, 1)) }.max() ?? 0
            return (total, closeness)
        }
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
