import Foundation

/// Built-in exercises. Names and muscle data can change between versions; `id` must not.
public enum ExerciseCatalog {
    public static let all: [ExerciseDefinition] = [
        ExerciseDefinition(
            id: "machine-chest-press", name: "Wyciskanie na maszynie", category: .chest, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Ustaw siedzisko tak, aby uchwyty były na wysokości środka klatki.",
                "Ściągnij łopatki i trzymaj je przy oparciu.",
                "Wypchnij, aż ręce będą prawie proste, i wróć powoli.",
            ]),
        ExerciseDefinition(
            id: "incline-chest-press-machine", name: "Wyciskanie na maszynie na skosie", category: .chest, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Ustaw siedzisko tak, aby uchwyty były na wysokości górnej części klatki.",
                "Wypchnij uchwyty w górę i do przodu, nie odrywając łopatek od oparcia.",
                "Wracaj powoli, aż poczujesz rozciągnięcie klatki.",
            ]),
        ExerciseDefinition(
            id: "decline-chest-press-machine", name: "Wyciskanie na maszynie w dół", category: .chest, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.triceps, .secondary), .init(.frontDelts, .secondary, contribution: 0.6)],
            instructions: [
                "Ustaw siedzisko tak, aby uchwyty były na wysokości dolnej części klatki.",
                "Wypchnij uchwyty do przodu i lekko w dół.",
                "Wracaj powoli, trzymając barki nisko.",
            ]),
        ExerciseDefinition(
            id: "barbell-bench-press", name: "Wyciskanie sztangi leżąc", category: .chest, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Połóż się z oczami pod sztangą i stopami płasko na podłodze.",
                "Ściągnij łopatki i opuść sztangę na środek klatki.",
                "Wyciśnij w górę i lekko w tył, aż ręce będą proste.",
            ]),
        ExerciseDefinition(
            id: "incline-bench-press", name: "Wyciskanie sztangi na skosie", category: .chest, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Ustaw ławkę pod kątem około 30 stopni.",
                "Opuść sztangę na górę klatki, łokcie trzymaj pod sztangą.",
                "Wyciśnij bez wysuwania barków do przodu.",
            ]),
        ExerciseDefinition(
            id: "decline-bench-press", name: "Wyciskanie sztangi głową w dół", category: .chest, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.triceps, .secondary), .init(.frontDelts, .secondary, contribution: 0.6)],
            instructions: [
                "Zablokuj nogi pod wałkami i połóż się głową w dół.",
                "Opuść sztangę na dolną część klatki.",
                "Wyciśnij, aż ręce będą proste.",
            ]),
        ExerciseDefinition(
            id: "smith-bench-press", name: "Wyciskanie leżąc na suwnicy Smitha", category: .chest, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Ustaw ławkę tak, aby sztanga schodziła na środek klatki.",
                "Obróć sztangę, żeby zwolnić zaczepy, i opuść ją powoli.",
                "Wyciśnij w górę, a po ostatnim powtórzeniu zaczep sztangę.",
            ]),
        ExerciseDefinition(
            id: "dumbbell-bench-press", name: "Wyciskanie hantli leżąc", category: .chest, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Zacznij z hantlami nad klatką, dłonie skierowane do przodu.",
                "Opuść, aż łokcie będą tuż poniżej ławki.",
                "Wyciśnij w górę i lekko do środka.",
            ]),
        ExerciseDefinition(
            id: "incline-dumbbell-press", name: "Wyciskanie hantli na skosie", category: .chest, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Ustaw ławkę pod kątem około 30 stopni.",
                "Opuść hantle po bokach górnej części klatki.",
                "Wyciśnij bez odrywania pleców od ławki.",
            ]),
        ExerciseDefinition(
            id: "dumbbell-fly", name: "Rozpiętki z hantlami", category: .chest, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary, contribution: 0.6)],
            instructions: [
                "Połóż się z hantlami nad klatką, dłonie skierowane do siebie.",
                "Opuść ręce szerokim łukiem z lekko ugiętymi łokciami.",
                "Złącz hantle nad klatką tym samym łukiem.",
            ]),
        ExerciseDefinition(
            id: "dumbbell-pullover", name: "Przenoszenie hantla za głowę", category: .chest, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.lats, .primary), .init(.triceps, .secondary, contribution: 0.4)],
            instructions: [
                "Połóż się na ławce i trzymaj jeden hantel oburącz nad klatką.",
                "Opuść go za głowę prawie prostymi rękami.",
                "Wróć nad klatkę, nie unosząc bioder.",
            ]),
        ExerciseDefinition(
            id: "pec-fly-machine", name: "Rozpiętki na maszynie", category: .chest, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary, contribution: 0.6)],
            instructions: [
                "Ustaw uchwyty na wysokości klatki i lekko ugnij łokcie.",
                "Złącz uchwyty, napinając klatkę.",
                "Otwieraj powoli, aż poczujesz rozciągnięcie.",
            ]),
        ExerciseDefinition(
            id: "cable-fly", name: "Rozpiętki na wyciągu", category: .chest, equipment: .cable, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary, contribution: 0.6)],
            instructions: [
                "Stań między wyciągami z jedną nogą z przodu.",
                "Złącz dłonie szerokim łukiem.",
                "Wracaj powoli, nie zmieniając ugięcia łokci.",
            ]),
        ExerciseDefinition(
            id: "low-cable-fly", name: "Rozpiętki na wyciągu od dołu", category: .chest, equipment: .cable, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary)],
            instructions: [
                "Ustaw oba wyciągi nisko i zrób krok do przodu.",
                "Unieś dłonie łukiem przed klatkę, z lekko ugiętymi łokciami.",
                "Wracaj powoli w dół i na boki.",
            ]),
        ExerciseDefinition(
            id: "push-up", name: "Pompki", category: .chest, equipment: .bodyweight, kind: .bodyweight, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0.64,
            muscles: [.init(.chest, .primary), .init(.frontDelts, .secondary), .init(.triceps, .secondary), .init(.abs, .secondary, contribution: 0.4)],
            instructions: [
                "Ustaw dłonie nieco szerzej niż barki.",
                "Trzymaj ciało w linii prostej i opuść klatkę do podłogi.",
                "Wypchnij się w górę, nie opuszczając bioder.",
            ]),
        ExerciseDefinition(
            id: "chest-dip", name: "Dipy na poręczach", category: .chest, equipment: .bodyweight, kind: .bodyweight, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 1,
            muscles: [.init(.chest, .primary), .init(.triceps, .primary), .init(.frontDelts, .secondary)],
            instructions: [
                "Oprzyj się na poręczach na prostych rękach i lekko pochyl się do przodu.",
                "Opuść się, aż ramiona będą równoległe do podłogi.",
                "Wróć w górę bez bujania.",
            ]),
        ExerciseDefinition(
            id: "assisted-dip", name: "Dipy ze wspomaganiem", category: .chest, equipment: .machine, kind: .assisted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 1,
            muscles: [.init(.chest, .primary), .init(.triceps, .primary), .init(.frontDelts, .secondary)],
            instructions: [
                "Wybierz ciężar wspomagania. Większy ciężar ułatwia ruch.",
                "Uklęknij na podkładce i opuść się, aż ramiona będą równoległe do podłogi.",
                "Wróć w górę pod kontrolą.",
            ]),
        ExerciseDefinition(
            id: "lat-pulldown", name: "Ściąganie drążka do klatki", category: .back, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.biceps, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rhomboids, .secondary), .init(.rearDelts, .secondary, contribution: 0.6), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Zablokuj uda pod wałkiem i chwyć drążek szeroko.",
                "Ściągnij drążek do góry klatki, prowadząc łokciami.",
                "Wracaj powoli, aż ręce będą proste.",
            ]),
        ExerciseDefinition(
            id: "iso-lateral-pulldown", name: "Ściąganie na maszynie, ręce niezależnie", category: .back, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.biceps, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rhomboids, .secondary), .init(.rearDelts, .secondary, contribution: 0.6), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Zablokuj uda pod wałkiem i chwyć oba uchwyty.",
                "Ściągnij je do wysokości barków, prowadząc łokciami.",
                "Wracaj powoli, aż ręce będą proste.",
            ]),
        ExerciseDefinition(
            id: "close-grip-pulldown", name: "Ściąganie wąskim uchwytem", category: .back, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.biceps, .secondary), .init(.rhomboids, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rearDelts, .secondary, contribution: 0.6), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Zablokuj uda pod wałkiem i chwyć wąski uchwyt.",
                "Ściągnij go do góry klatki, prowadząc łokcie przy tułowiu.",
                "Wracaj powoli, aż ręce będą proste.",
            ]),
        ExerciseDefinition(
            id: "straight-arm-pulldown", name: "Ściąganie prostymi rękami", category: .back, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.triceps, .secondary, contribution: 0.4), .init(.rearDelts, .secondary, contribution: 0.4)],
            instructions: [
                "Stań przodem do górnego wyciągu i lekko się pochyl.",
                "Ściągnij drążek do ud prawie prostymi rękami.",
                "Wracaj powoli, aż dłonie będą na wysokości głowy.",
            ]),
        ExerciseDefinition(
            id: "pullover-machine", name: "Pullover na maszynie", category: .back, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.chest, .secondary, contribution: 0.4), .init(.triceps, .secondary, contribution: 0.4)],
            instructions: [
                "Usiądź, zapnij pas i oprzyj łokcie na poduszkach.",
                "Pociągnij drążek łukiem do brzucha.",
                "Wracaj powoli, aż ręce będą nad głową.",
            ]),
        ExerciseDefinition(
            id: "seated-cable-row", name: "Wiosłowanie siedząc na wyciągu", category: .back, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.rhomboids, .primary), .init(.traps, .secondary), .init(.rearDelts, .secondary), .init(.biceps, .secondary), .init(.forearms, .secondary, contribution: 0.5), .init(.lowerBack, .secondary, contribution: 0.4)],
            instructions: [
                "Usiądź prosto z lekko ugiętymi kolanami.",
                "Przyciągnij uchwyt do brzucha i ściągnij łopatki.",
                "Wyprostuj ręce bez zaokrąglania pleców.",
            ]),
        ExerciseDefinition(
            id: "seated-row-machine", name: "Wiosłowanie na maszynie", category: .back, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.rhomboids, .primary), .init(.traps, .secondary), .init(.rearDelts, .secondary), .init(.biceps, .secondary), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Ustaw podpórkę tak, aby klatka się o nią opierała, a ręce były proste.",
                "Przyciągnij uchwyty do tułowia i ściągnij łopatki.",
                "Wracaj powoli, nie odrywając klatki od podpórki.",
            ]),
        ExerciseDefinition(
            id: "one-arm-cable-row", name: "Wiosłowanie jednorącz na wyciągu", category: .back, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.rhomboids, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rearDelts, .secondary), .init(.biceps, .secondary), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Usiądź przodem do dolnego wyciągu i chwyć uchwyt jedną ręką.",
                "Przyciągnij go do boku tułowia, nie skręcając pleców.",
                "Wyprostuj rękę powoli. Zapisz ciężar jednej strony.",
            ]),
        ExerciseDefinition(
            id: "barbell-row", name: "Wiosłowanie sztangą", category: .back, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.rhomboids, .primary), .init(.traps, .secondary), .init(.rearDelts, .secondary), .init(.biceps, .secondary), .init(.lowerBack, .secondary), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Pochyl się w biodrach z prostymi plecami.",
                "Przyciągnij sztangę do dolnych żeber.",
                "Opuść ją, nie ruszając tułowiem.",
            ]),
        ExerciseDefinition(
            id: "t-bar-row", name: "Wiosłowanie półsztangą", category: .back, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.rhomboids, .primary), .init(.traps, .secondary), .init(.rearDelts, .secondary), .init(.biceps, .secondary), .init(.lowerBack, .secondary), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Stań nad sztangą i pochyl się w biodrach z prostymi plecami.",
                "Przyciągnij uchwyt do brzucha.",
                "Opuść ciężar, nie zaokrąglając pleców.",
            ]),
        ExerciseDefinition(
            id: "dumbbell-row", name: "Wiosłowanie hantlem", category: .back, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.rhomboids, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rearDelts, .secondary), .init(.biceps, .secondary), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Oprzyj jedną rękę i kolano na ławce.",
                "Przyciągnij hantel w stronę biodra.",
                "Opuść, aż ręka będzie prosta.",
            ]),
        ExerciseDefinition(
            id: "incline-dumbbell-row", name: "Wiosłowanie hantlami na ławce skośnej", category: .back, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.rhomboids, .primary), .init(.traps, .secondary), .init(.rearDelts, .secondary), .init(.biceps, .secondary), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Połóż się klatką na ławce ustawionej pod kątem około 30 stopni.",
                "Przyciągnij hantle do bioder i ściągnij łopatki.",
                "Opuść, aż ręce będą proste.",
            ]),
        ExerciseDefinition(
            id: "pull-up", name: "Podciąganie nachwytem", category: .back, equipment: .bodyweight, kind: .bodyweight, difficulty: .advanced,
            isPerSide: false, bodyweightFraction: 1,
            muscles: [.init(.lats, .primary), .init(.biceps, .secondary), .init(.rhomboids, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rearDelts, .secondary, contribution: 0.6), .init(.forearms, .secondary)],
            instructions: [
                "Zwiśnij z chwytem nieco szerszym niż barki, dłonie od siebie.",
                "Podciągnij się, aż broda będzie nad drążkiem.",
                "Opuść się do prostych rąk.",
            ]),
        ExerciseDefinition(
            id: "assisted-pull-up", name: "Podciąganie ze wspomaganiem", category: .back, equipment: .machine, kind: .assisted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 1,
            muscles: [.init(.lats, .primary), .init(.biceps, .secondary), .init(.rhomboids, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rearDelts, .secondary, contribution: 0.6), .init(.forearms, .secondary)],
            instructions: [
                "Wybierz ciężar wspomagania. Większy ciężar ułatwia ruch.",
                "Podciągnij się, aż broda będzie nad drążkiem.",
                "Opuść się powoli do prostych rąk.",
            ]),
        ExerciseDefinition(
            id: "chin-up", name: "Podciąganie podchwytem", category: .back, equipment: .bodyweight, kind: .bodyweight, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 1,
            muscles: [.init(.lats, .primary), .init(.biceps, .primary), .init(.rhomboids, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rearDelts, .secondary, contribution: 0.5), .init(.forearms, .secondary)],
            instructions: [
                "Zwiśnij z chwytem na szerokość barków, dłonie do siebie.",
                "Podciągnij się, aż broda będzie nad drążkiem.",
                "Opuść się do prostych rąk.",
            ]),
        ExerciseDefinition(
            id: "face-pull", name: "Face pull", category: .back, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.rearDelts, .primary), .init(.rotatorCuff, .secondary), .init(.rhomboids, .secondary), .init(.traps, .secondary)],
            instructions: [
                "Ustaw linkę na wysokości twarzy.",
                "Przyciągnij ją do czoła, rozsuwając końce.",
                "Zatrzymaj z wysoko uniesionymi łokciami i wróć powoli.",
            ]),
        ExerciseDefinition(
            id: "back-extension", name: "Wyprosty tułowia", category: .back, equipment: .bodyweight, kind: .bodyweight, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lowerBack, .primary), .init(.glutes, .secondary), .init(.hamstrings, .secondary)],
            instructions: [
                "Ustaw podkładkę tuż poniżej bioder.",
                "Opuść tułów z prostymi plecami.",
                "Unieś się do linii prostej z nogami.",
            ]),
        ExerciseDefinition(
            id: "back-extension-machine", name: "Prostowanie grzbietu na maszynie", category: .back, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lowerBack, .primary), .init(.glutes, .secondary, contribution: 0.6), .init(.hamstrings, .secondary, contribution: 0.4)],
            instructions: [
                "Usiądź głęboko i oprzyj górę pleców o wałek.",
                "Odchyl tułów w tył, prostując plecy.",
                "Wracaj powoli do lekkiego skłonu.",
            ]),
        ExerciseDefinition(
            id: "deadlift", name: "Martwy ciąg", category: .back, equipment: .barbell, kind: .weighted, difficulty: .advanced,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary), .init(.hamstrings, .primary), .init(.lowerBack, .primary), .init(.quads, .secondary), .init(.traps, .secondary), .init(.lats, .secondary, contribution: 0.5), .init(.forearms, .secondary), .init(.adductors, .secondary, contribution: 0.6)],
            instructions: [
                "Stań tak, aby sztanga była nad środkiem stóp.",
                "Napnij brzuch, trzymaj proste plecy i odepchnij podłogę.",
                "Wyprostuj się i odłóż sztangę, cofając biodra.",
            ]),
        ExerciseDefinition(
            id: "overhead-press", name: "Wyciskanie sztangi nad głowę", category: .shoulders, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.frontDelts, .primary), .init(.sideDelts, .secondary), .init(.triceps, .secondary), .init(.traps, .secondary, contribution: 0.6)],
            instructions: [
                "Trzymaj sztangę przy obojczykach, przedramiona pionowo.",
                "Napnij pośladki i wyciśnij nad głowę.",
                "Zakończ ze sztangą nad środkiem stóp.",
            ]),
        ExerciseDefinition(
            id: "shoulder-press-machine", name: "Wyciskanie na barki na maszynie", category: .shoulders, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.frontDelts, .primary), .init(.sideDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Ustaw uchwyty na wysokości barków.",
                "Wyciśnij bez odrywania pleców od oparcia.",
                "Opuść, aż dłonie będą na wysokości uszu.",
            ]),
        ExerciseDefinition(
            id: "smith-shoulder-press", name: "Wyciskanie nad głowę na suwnicy Smitha", category: .shoulders, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.frontDelts, .primary), .init(.sideDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Ustaw ławkę z pionowym oparciem pod sztangą.",
                "Opuść sztangę przed twarzą do wysokości brody.",
                "Wyciśnij w górę, nie odrywając pleców od oparcia.",
            ]),
        ExerciseDefinition(
            id: "dumbbell-shoulder-press", name: "Wyciskanie hantli nad głowę", category: .shoulders, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.frontDelts, .primary), .init(.sideDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Usiądź prosto z hantlami na wysokości uszu.",
                "Wyciśnij, aż ręce będą prawie proste.",
                "Opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "arnold-press", name: "Wyciskanie Arnolda", category: .shoulders, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.frontDelts, .primary), .init(.sideDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Trzymaj hantle przed barkami, dłonie skierowane do siebie.",
                "Wyciskając, rozchyl łokcie i obróć dłonie do przodu.",
                "Wróć tą samą drogą.",
            ]),
        ExerciseDefinition(
            id: "front-raise", name: "Wznosy przodem", category: .shoulders, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.frontDelts, .primary), .init(.sideDelts, .secondary, contribution: 0.6), .init(.chest, .secondary, contribution: 0.4)],
            instructions: [
                "Stań prosto z hantlami przed udami.",
                "Unieś ręce przed siebie do wysokości barków.",
                "Opuść powoli, bez bujania.",
            ]),
        ExerciseDefinition(
            id: "lateral-raise", name: "Wznosy bokiem", category: .shoulders, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.sideDelts, .primary), .init(.frontDelts, .secondary, contribution: 0.6), .init(.traps, .secondary, contribution: 0.6)],
            instructions: [
                "Stań z lekko ugiętymi łokciami.",
                "Unieś ręce do wysokości barków, prowadząc łokciami.",
                "Opuść powoli, bez bujania.",
            ]),
        ExerciseDefinition(
            id: "lateral-raise-machine", name: "Wznosy bokiem na maszynie", category: .shoulders, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.sideDelts, .primary), .init(.frontDelts, .secondary, contribution: 0.6), .init(.traps, .secondary, contribution: 0.6)],
            instructions: [
                "Usiądź prosto i oprzyj ramiona o poduszki.",
                "Unieś ramiona na boki do wysokości barków.",
                "Opuść powoli, nie puszczając ciężaru.",
            ]),
        ExerciseDefinition(
            id: "cable-lateral-raise", name: "Wznosy bokiem na wyciągu", category: .shoulders, equipment: .cable, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.sideDelts, .primary), .init(.frontDelts, .secondary, contribution: 0.6), .init(.traps, .secondary, contribution: 0.6)],
            instructions: [
                "Stań bokiem do dolnego wyciągu.",
                "Unieś rękę do wysokości barku.",
                "Opuść ją powoli przed ciałem.",
            ]),
        ExerciseDefinition(
            id: "rear-delt-fly", name: "Odwrotne rozpiętki", category: .shoulders, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.rearDelts, .primary), .init(.rhomboids, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rotatorCuff, .secondary)],
            instructions: [
                "Pochyl się z prostymi plecami.",
                "Unieś ręce na boki z miękkimi łokciami.",
                "Opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "cable-rear-delt-fly", name: "Odwrotne rozpiętki na wyciągu", category: .shoulders, equipment: .cable, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.rearDelts, .primary), .init(.rhomboids, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rotatorCuff, .secondary)],
            instructions: [
                "Chwyć lewą linkę prawą ręką, a prawą lewą, na wysokości barków.",
                "Rozłóż ręce na boki z miękkimi łokciami.",
                "Wracaj powoli, aż dłonie się miną.",
            ]),
        ExerciseDefinition(
            id: "rear-delt-machine", name: "Odwrotne rozpiętki na maszynie", category: .shoulders, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.rearDelts, .primary), .init(.rhomboids, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.rotatorCuff, .secondary)],
            instructions: [
                "Usiądź przodem do oparcia i oprzyj o nie klatkę.",
                "Rozłóż ręce na boki z miękkimi łokciami.",
                "Wracaj powoli, nie puszczając ciężaru.",
            ]),
        ExerciseDefinition(
            id: "shrug", name: "Szrugsy", category: .shoulders, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.traps, .primary), .init(.forearms, .secondary)],
            instructions: [
                "Trzymaj ciężary po bokach.",
                "Unieś barki prosto w górę.",
                "Zatrzymaj i opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "barbell-shrug", name: "Szrugsy ze sztangą", category: .shoulders, equipment: .barbell, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.traps, .primary), .init(.forearms, .secondary)],
            instructions: [
                "Trzymaj sztangę przed udami na prostych rękach.",
                "Unieś barki prosto w górę.",
                "Zatrzymaj i opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "upright-row", name: "Podciąganie sztangi wzdłuż tułowia", category: .shoulders, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.sideDelts, .primary), .init(.traps, .primary), .init(.biceps, .secondary, contribution: 0.5), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Chwyć sztangę na szerokość barków.",
                "Podciągnij ją wzdłuż tułowia, prowadząc łokciami, najwyżej do wysokości barków.",
                "Opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "cable-external-rotation", name: "Rotacja zewnętrzna na wyciągu", category: .shoulders, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.rotatorCuff, .primary), .init(.rearDelts, .secondary, contribution: 0.5)],
            instructions: [
                "Stań bokiem do wyciągu, łokieć przy tułowiu zgięty pod kątem prostym.",
                "Obróć przedramię na zewnątrz, nie odrywając łokcia.",
                "Wracaj powoli. Wybierz lekki ciężar.",
            ]),
        ExerciseDefinition(
            id: "barbell-curl", name: "Uginanie ze sztangą", category: .arms, equipment: .barbell, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .secondary)],
            instructions: [
                "Trzymaj łokcie przy tułowiu.",
                "Ugnij ręce bez odchylania się.",
                "Opuść do prostych rąk.",
            ]),
        ExerciseDefinition(
            id: "preacher-curl", name: "Uginanie na modlitewniku", category: .arms, equipment: .barbell, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .secondary)],
            instructions: [
                "Oprzyj ramiona na poduszce modlitewnika.",
                "Ugnij ręce, nie odrywając łokci.",
                "Opuść powoli prawie do prostych rąk.",
            ]),
        ExerciseDefinition(
            id: "reverse-curl", name: "Uginanie nachwytem", category: .arms, equipment: .barbell, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.forearms, .primary), .init(.biceps, .primary)],
            instructions: [
                "Chwyć sztangę nachwytem na szerokość barków.",
                "Ugnij ręce z nieruchomymi łokciami.",
                "Opuść powoli do prostych rąk.",
            ]),
        ExerciseDefinition(
            id: "dumbbell-curl", name: "Uginanie z hantlami", category: .arms, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .secondary)],
            instructions: [
                "Trzymaj hantle z dłońmi do przodu.",
                "Ugnij ręce, nie ruszając łokciami.",
                "Opuść do prostych rąk.",
            ]),
        ExerciseDefinition(
            id: "incline-dumbbell-curl", name: "Uginanie z hantlami na skosie", category: .arms, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .secondary)],
            instructions: [
                "Usiądź na ławce odchylonej o około 45 stopni, ręce zwisają.",
                "Ugnij ręce, nie wysuwając łokci do przodu.",
                "Opuść do pełnego rozciągnięcia.",
            ]),
        ExerciseDefinition(
            id: "concentration-curl", name: "Uginanie w podporze o udo", category: .arms, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .secondary, contribution: 0.6)],
            instructions: [
                "Usiądź i oprzyj łokieć o wewnętrzną stronę uda.",
                "Ugnij rękę, nie ruszając ramieniem.",
                "Opuść powoli i powtórz drugą ręką.",
            ]),
        ExerciseDefinition(
            id: "hammer-curl", name: "Uginanie młotkowe", category: .arms, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .primary)],
            instructions: [
                "Trzymaj hantle z dłońmi skierowanymi do siebie.",
                "Ugnij ręce bez bujania.",
                "Opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "rope-hammer-curl", name: "Uginanie młotkowe z liną", category: .arms, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .primary)],
            instructions: [
                "Zaczep linę na dolnym wyciągu i chwyć ją dłońmi do siebie.",
                "Ugnij ręce z nieruchomymi łokciami.",
                "Opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "cable-curl", name: "Uginanie na wyciągu", category: .arms, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .secondary)],
            instructions: [
                "Stań przodem do dolnego wyciągu.",
                "Ugnij ręce z nieruchomymi łokciami.",
                "Opuść powoli, utrzymując napięcie linki.",
            ]),
        ExerciseDefinition(
            id: "machine-biceps-curl", name: "Uginanie na maszynie", category: .arms, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .secondary)],
            instructions: [
                "Oprzyj ramiona na poduszce i chwyć uchwyty.",
                "Ugnij ręce, nie odrywając łokci.",
                "Opuść powoli prawie do prostych rąk.",
            ]),
        ExerciseDefinition(
            id: "triceps-pushdown", name: "Prostowanie rąk na wyciągu", category: .arms, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.triceps, .primary), .init(.forearms, .secondary, contribution: 0.4)],
            instructions: [
                "Trzymaj łokcie przy tułowiu.",
                "Wypchnij w dół, aż ręce będą proste.",
                "Wróć, aż przedramiona będą tuż powyżej poziomu.",
            ]),
        ExerciseDefinition(
            id: "machine-triceps-press", name: "Wyciskanie na triceps na maszynie", category: .arms, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.triceps, .primary), .init(.chest, .secondary, contribution: 0.4), .init(.frontDelts, .secondary, contribution: 0.4)],
            instructions: [
                "Usiądź z plecami na oparciu i chwyć uchwyty po bokach.",
                "Wypchnij je w dół, aż ręce będą proste.",
                "Wracaj powoli, trzymając łokcie blisko tułowia.",
            ]),
        ExerciseDefinition(
            id: "machine-triceps-extension", name: "Prostowanie rąk na maszynie", category: .arms, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.triceps, .primary)],
            instructions: [
                "Usiądź i oprzyj ramiona na poduszce.",
                "Wyprostuj ręce, nie odrywając łokci.",
                "Wracaj powoli, aż poczujesz rozciągnięcie.",
            ]),
        ExerciseDefinition(
            id: "overhead-triceps-extension", name: "Prostowanie rąk nad głową", category: .arms, equipment: .cable, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.triceps, .primary)],
            instructions: [
                "Stań tyłem do wyciągu z linką za głową.",
                "Wyprostuj ręce nad głową.",
                "Ugnij powoli, aż poczujesz rozciągnięcie.",
            ]),
        ExerciseDefinition(
            id: "dumbbell-triceps-extension", name: "Prostowanie rąk z hantlem nad głową", category: .arms, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.triceps, .primary)],
            instructions: [
                "Trzymaj jeden hantel oburącz nad głową.",
                "Ugnij łokcie i opuść go za głowę.",
                "Wyprostuj ręce, trzymając łokcie wąsko.",
            ]),
        ExerciseDefinition(
            id: "triceps-kickback", name: "Prostowanie rąk w opadzie", category: .arms, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.triceps, .primary), .init(.rearDelts, .secondary, contribution: 0.3)],
            instructions: [
                "Pochyl się z prostymi plecami i trzymaj ramiona przy tułowiu.",
                "Wyprostuj ręce do tyłu.",
                "Ugnij powoli, nie opuszczając łokci.",
            ]),
        ExerciseDefinition(
            id: "skull-crusher", name: "Wyciskanie francuskie", category: .arms, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.triceps, .primary)],
            instructions: [
                "Połóż się na ławce ze sztangą nad barkami.",
                "Zginaj tylko łokcie i opuść sztangę za głowę.",
                "Wyprostuj ręce.",
            ]),
        ExerciseDefinition(
            id: "close-grip-bench-press", name: "Wyciskanie wąskim chwytem", category: .arms, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.triceps, .primary), .init(.chest, .secondary), .init(.frontDelts, .secondary)],
            instructions: [
                "Chwyć sztangę na szerokość barków.",
                "Opuść ją na dolną część klatki, łokcie blisko tułowia.",
                "Wyciśnij do prostych rąk.",
            ]),
        ExerciseDefinition(
            id: "bench-dip", name: "Pompki tyłem na ławce", category: .arms, equipment: .bodyweight, kind: .bodyweight, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.triceps, .primary), .init(.frontDelts, .secondary), .init(.chest, .secondary, contribution: 0.5)],
            instructions: [
                "Oprzyj dłonie o krawędź ławki za sobą i wysuń stopy do przodu.",
                "Opuść biodra, aż łokcie będą zgięte pod kątem prostym.",
                "Wróć do prostych rąk.",
            ]),
        ExerciseDefinition(
            id: "wrist-curl", name: "Uginanie nadgarstków", category: .arms, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.forearms, .primary)],
            instructions: [
                "Oprzyj przedramiona na ławce, dłonie w górę.",
                "Ugnij nadgarstki.",
                "Opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "back-squat", name: "Przysiad ze sztangą", category: .legs, equipment: .barbell, kind: .weighted, difficulty: .advanced,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.adductors, .secondary), .init(.hamstrings, .secondary, contribution: 0.6), .init(.lowerBack, .secondary)],
            instructions: [
                "Ułóż sztangę na górze pleców i napnij brzuch.",
                "Zejdź między biodra, kolana prowadź w linii stóp.",
                "Wstań, naciskając całą stopą.",
            ]),
        ExerciseDefinition(
            id: "front-squat", name: "Przysiad ze sztangą z przodu", category: .legs, equipment: .barbell, kind: .weighted, difficulty: .advanced,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.adductors, .secondary), .init(.lowerBack, .secondary), .init(.abs, .secondary, contribution: 0.4)],
            instructions: [
                "Ułóż sztangę na przednich barkach, łokcie wysoko.",
                "Zejdź między biodra z wyprostowanym tułowiem.",
                "Wstań, naciskając całą stopą.",
            ]),
        ExerciseDefinition(
            id: "smith-squat", name: "Przysiad na suwnicy Smitha", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.adductors, .secondary), .init(.hamstrings, .secondary, contribution: 0.5)],
            instructions: [
                "Ułóż sztangę na górze pleców, stopy lekko przed nią.",
                "Zejdź pod kontrolą, kolana prowadź w linii stóp.",
                "Wstań i po ostatnim powtórzeniu zaczep sztangę.",
            ]),
        ExerciseDefinition(
            id: "goblet-squat", name: "Przysiad goblet", category: .legs, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.adductors, .secondary), .init(.abs, .secondary, contribution: 0.5)],
            instructions: [
                "Trzymaj jeden hantel przy klatce.",
                "Zejdź, aż łokcie znajdą się między kolanami.",
                "Wstań z wyprostowaną klatką.",
            ]),
        ExerciseDefinition(
            id: "leg-press", name: "Wypychanie nogami na suwnicy", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.hamstrings, .secondary, contribution: 0.6), .init(.adductors, .secondary, contribution: 0.8)],
            instructions: [
                "Ustaw stopy na szerokość barków na środku platformy.",
                "Opuść, aż kolana będą zgięte pod kątem około 90 stopni, a biodra zostaną na oparciu.",
                "Wypchnij bez gwałtownego blokowania kolan.",
            ]),
        ExerciseDefinition(
            id: "horizontal-leg-press", name: "Wypychanie nogami siedząc", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.hamstrings, .secondary, contribution: 0.6), .init(.adductors, .secondary, contribution: 0.6)],
            instructions: [
                "Ustaw siedzisko tak, aby kolana były zgięte pod kątem około 90 stopni.",
                "Wypchnij platformę całymi stopami.",
                "Wracaj powoli, nie blokując gwałtownie kolan.",
            ]),
        ExerciseDefinition(
            id: "hack-squat", name: "Hack przysiad", category: .legs, equipment: .machine, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .secondary), .init(.adductors, .secondary)],
            instructions: [
                "Oprzyj plecy płasko o oparcie.",
                "Zejdź pod kontrolą tak nisko, jak możesz, z piętami na platformie.",
                "Wypchnij całą stopą.",
            ]),
        ExerciseDefinition(
            id: "leg-extension", name: "Prostowanie nóg na maszynie", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary)],
            instructions: [
                "Ustaw kolana w osi obrotu maszyny.",
                "Wyprostuj nogi i zatrzymaj.",
                "Opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "leg-curl", name: "Uginanie nóg na maszynie", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.hamstrings, .primary), .init(.calves, .secondary, contribution: 0.4)],
            instructions: [
                "Ustaw kolana w osi obrotu maszyny.",
                "Ugnij nogi jak najdalej bez odrywania bioder.",
                "Wróć powoli.",
            ]),
        ExerciseDefinition(
            id: "lying-leg-curl", name: "Uginanie nóg leżąc", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.hamstrings, .primary), .init(.calves, .secondary, contribution: 0.4)],
            instructions: [
                "Połóż się na brzuchu z kolanami tuż za krawędzią ławki.",
                "Ugnij nogi, nie odrywając bioder.",
                "Opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "romanian-deadlift", name: "Rumuński martwy ciąg", category: .legs, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.hamstrings, .primary), .init(.glutes, .primary), .init(.lowerBack, .secondary), .init(.forearms, .secondary, contribution: 0.6), .init(.adductors, .secondary, contribution: 0.5)],
            instructions: [
                "Stań prosto z miękkimi kolanami.",
                "Cofnij biodra i prowadź sztangę wzdłuż ud.",
                "Zatrzymaj, gdy tył ud będzie w pełni rozciągnięty, i wstań.",
            ]),
        ExerciseDefinition(
            id: "dumbbell-romanian-deadlift", name: "Rumuński martwy ciąg z hantlami", category: .legs, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.hamstrings, .primary), .init(.glutes, .primary), .init(.lowerBack, .secondary), .init(.forearms, .secondary, contribution: 0.6), .init(.adductors, .secondary, contribution: 0.5)],
            instructions: [
                "Stań prosto z hantlami przed udami.",
                "Cofnij biodra i opuść hantle wzdłuż nóg z prostymi plecami.",
                "Wstań, wypychając biodra do przodu.",
            ]),
        ExerciseDefinition(
            id: "sumo-deadlift", name: "Martwy ciąg sumo", category: .legs, equipment: .barbell, kind: .weighted, difficulty: .advanced,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary), .init(.quads, .primary), .init(.adductors, .primary), .init(.hamstrings, .secondary), .init(.lowerBack, .secondary), .init(.traps, .secondary, contribution: 0.6), .init(.forearms, .secondary)],
            instructions: [
                "Stań szeroko, stopy na zewnątrz, i chwyć sztangę między nogami.",
                "Napnij brzuch, trzymaj proste plecy i odepchnij podłogę.",
                "Wyprostuj się i odłóż sztangę pod kontrolą.",
            ]),
        ExerciseDefinition(
            id: "hip-thrust", name: "Hip thrust", category: .legs, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary), .init(.hamstrings, .secondary), .init(.quads, .secondary, contribution: 0.4)],
            instructions: [
                "Oprzyj górę pleców o ławkę, sztangę ułóż na biodrach.",
                "Unieś biodra, aż ciało będzie proste od barków do kolan.",
                "Zatrzymaj i opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "hip-thrust-machine", name: "Hip thrust na maszynie", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary), .init(.hamstrings, .secondary), .init(.quads, .secondary, contribution: 0.4)],
            instructions: [
                "Oprzyj górę pleców o wałek i zapnij pas na biodrach.",
                "Unieś biodra, aż tułów i uda będą w jednej linii.",
                "Zatrzymaj i opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "glute-kickback-machine", name: "Wypychanie nogi w tył na maszynie", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary), .init(.hamstrings, .secondary)],
            instructions: [
                "Oprzyj tułów o podpórkę i ustaw jedną stopę na platformie.",
                "Wypchnij nogę do tyłu, nie wyginając pleców.",
                "Wracaj powoli. Zapisz ciężar jednej nogi.",
            ]),
        ExerciseDefinition(
            id: "cable-glute-kickback", name: "Odwodzenie nogi w tył na wyciągu", category: .legs, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary), .init(.hamstrings, .secondary, contribution: 0.6)],
            instructions: [
                "Zaczep linkę dolnego wyciągu przy kostce i chwyć się stojaka.",
                "Odwiedź prostą nogę do tyłu.",
                "Wracaj powoli, nie kołysząc tułowiem.",
            ]),
        ExerciseDefinition(
            id: "walking-lunge", name: "Wykroki", category: .legs, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.hamstrings, .secondary), .init(.adductors, .secondary)],
            instructions: [
                "Trzymaj hantel w każdej ręce.",
                "Zrób krok i opuść tylne kolano w stronę podłogi.",
                "Odepchnij się przednią nogą. Licz powtórzenia jednej nogi.",
            ]),
        ExerciseDefinition(
            id: "bulgarian-split-squat", name: "Przysiad bułgarski", category: .legs, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.hamstrings, .secondary), .init(.adductors, .secondary)],
            instructions: [
                "Oprzyj tylną stopę o ławkę i trzymaj hantle po bokach.",
                "Zejdź, aż udo przedniej nogi będzie prawie poziomo.",
                "Wstań przednią nogą. Licz powtórzenia jednej nogi.",
            ]),
        ExerciseDefinition(
            id: "step-up", name: "Wejścia na skrzynię", category: .legs, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.hamstrings, .secondary, contribution: 0.6), .init(.calves, .secondary, contribution: 0.4)],
            instructions: [
                "Postaw całą stopę na skrzyni.",
                "Wejdź na nią, naciskając przednią nogą.",
                "Zejdź powoli. Licz powtórzenia jednej nogi.",
            ]),
        ExerciseDefinition(
            id: "kettlebell-swing", name: "Swing z kettlebell", category: .legs, equipment: .kettlebell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary), .init(.hamstrings, .primary), .init(.lowerBack, .secondary), .init(.abs, .secondary, contribution: 0.4), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Stań szeroko i cofnij biodra, prowadząc kettlebell między nogami.",
                "Wyprostuj biodra dynamicznie, a ciężar uniesie się do wysokości klatki.",
                "Pozwól mu wrócić, trzymając proste plecy.",
            ]),
        ExerciseDefinition(
            id: "hip-adduction", name: "Przywodzenie nóg na maszynie", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.adductors, .primary)],
            instructions: [
                "Usiądź prosto z podkładkami po wewnętrznej stronie ud.",
                "Złącz nogi.",
                "Otwieraj powoli.",
            ]),
        ExerciseDefinition(
            id: "hip-abduction", name: "Odwodzenie nóg na maszynie", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary)],
            instructions: [
                "Usiądź z podkładkami po zewnętrznej stronie ud.",
                "Rozsuń nogi.",
                "Wróć powoli.",
            ]),
        ExerciseDefinition(
            id: "standing-calf-raise", name: "Wspięcia na palce stojąc", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.calves, .primary)],
            instructions: [
                "Stań tak, aby pięty były poza krawędzią.",
                "Wspnij się jak najwyżej i zatrzymaj.",
                "Opuść, aż poczujesz rozciągnięcie.",
            ]),
        ExerciseDefinition(
            id: "seated-calf-raise", name: "Wspięcia na palce siedząc", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.calves, .primary)],
            instructions: [
                "Ustaw wałek tuż nad kolanami.",
                "Unieś pięty i zatrzymaj.",
                "Opuść, aż poczujesz rozciągnięcie.",
            ]),
        ExerciseDefinition(
            id: "leg-press-calf-raise", name: "Wspięcia na palce na suwnicy", category: .legs, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.calves, .primary)],
            instructions: [
                "Ustaw przodostopie na dolnej krawędzi platformy i wyprostuj nogi.",
                "Wypchnij platformę palcami.",
                "Wracaj powoli, aż poczujesz rozciągnięcie łydek.",
            ]),
        ExerciseDefinition(
            id: "tibialis-raise", name: "Unoszenie palców stóp", category: .legs, equipment: .bodyweight, kind: .bodyweight, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.tibialis, .primary)],
            instructions: [
                "Oprzyj plecy o ścianę, stopy wysuń przed siebie.",
                "Unieś palce stóp jak najwyżej.",
                "Opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "crunch", name: "Brzuszki", category: .core, equipment: .bodyweight, kind: .bodyweight, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.abs, .primary), .init(.obliques, .secondary, contribution: 0.6)],
            instructions: [
                "Połóż się na plecach z ugiętymi kolanami.",
                "Oderwij łopatki od podłogi.",
                "Opuść powoli, nie ciągnąc za szyję.",
            ]),
        ExerciseDefinition(
            id: "cable-crunch", name: "Brzuszki na wyciągu", category: .core, equipment: .cable, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.abs, .primary), .init(.obliques, .secondary, contribution: 0.6)],
            instructions: [
                "Uklęknij pod górnym wyciągiem z linką przy głowie.",
                "Zbliż żebra do bioder.",
                "Wróć powoli.",
            ]),
        ExerciseDefinition(
            id: "ab-crunch-machine", name: "Brzuszki na maszynie", category: .core, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.abs, .primary), .init(.obliques, .secondary, contribution: 0.5)],
            instructions: [
                "Usiądź i chwyć uchwyty przy głowie.",
                "Zwiń tułów, zbliżając żebra do bioder.",
                "Wracaj powoli, nie puszczając ciężaru.",
            ]),
        ExerciseDefinition(
            id: "hanging-leg-raise", name: "Unoszenie nóg w zwisie", category: .core, equipment: .bodyweight, kind: .bodyweight, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.abs, .primary), .init(.obliques, .secondary), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Zwiśnij na drążku bez bujania.",
                "Unieś nogi, podwijając biodra.",
                "Opuść powoli.",
            ]),
        ExerciseDefinition(
            id: "captains-chair-leg-raise", name: "Unoszenie nóg w podporze", category: .core, equipment: .bodyweight, kind: .bodyweight, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.abs, .primary), .init(.obliques, .secondary)],
            instructions: [
                "Oprzyj przedramiona na poręczach i plecy o oparcie.",
                "Unieś kolana do klatki, podwijając biodra.",
                "Opuść powoli bez bujania.",
            ]),
        ExerciseDefinition(
            id: "lying-leg-raise", name: "Unoszenie nóg leżąc", category: .core, equipment: .bodyweight, kind: .bodyweight, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.abs, .primary), .init(.obliques, .secondary, contribution: 0.5)],
            instructions: [
                "Połóż się na plecach z rękami przy biodrach.",
                "Unieś proste nogi do pionu.",
                "Opuść powoli, nie odrywając dolnej części pleców.",
            ]),
        ExerciseDefinition(
            id: "ab-wheel", name: "Kółko do brzucha", category: .core, equipment: .other, kind: .bodyweight, difficulty: .advanced,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.abs, .primary), .init(.obliques, .secondary), .init(.lats, .secondary, contribution: 0.4)],
            instructions: [
                "Uklęknij i trzymaj kółko pod barkami.",
                "Wytocz je do przodu z napiętym brzuchem i prostymi plecami.",
                "Wróć, zanim biodra opadną.",
            ]),
        ExerciseDefinition(
            id: "russian-twist", name: "Russian twist", category: .core, equipment: .bodyweight, kind: .bodyweight, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.obliques, .primary), .init(.abs, .secondary)],
            instructions: [
                "Usiądź z tułowiem odchylonym do tyłu.",
                "Skręcaj barki z boku na bok.",
                "Każda strona to jedno powtórzenie.",
            ]),
        ExerciseDefinition(
            id: "rotary-torso-machine", name: "Skręty tułowia na maszynie", category: .core, equipment: .machine, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.obliques, .primary), .init(.abs, .secondary, contribution: 0.5)],
            instructions: [
                "Usiądź prosto i zablokuj kolana lub klatkę między poduszkami.",
                "Obróć tułów powoli w jedną stronę.",
                "Wróć pod kontrolą, a potem zmień stronę.",
            ]),
        ExerciseDefinition(
            id: "cable-woodchop", name: "Skręty tułowia na wyciągu", category: .core, equipment: .cable, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.obliques, .primary), .init(.abs, .secondary), .init(.frontDelts, .secondary, contribution: 0.3)],
            instructions: [
                "Stań bokiem do wyciągu i chwyć uchwyt oburącz.",
                "Przeciągnij go na drugą stronę, obracając tułów na prostych rękach.",
                "Wracaj powoli i powtórz na drugą stronę.",
            ]),
        ExerciseDefinition(
            id: "plank", name: "Deska", category: .core, equipment: .bodyweight, kind: .timed, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.abs, .primary), .init(.obliques, .secondary), .init(.lowerBack, .secondary, contribution: 0.6)],
            instructions: [
                "Oprzyj się na przedramionach, łokcie pod barkami.",
                "Utrzymuj linię prostą od głowy do pięt.",
                "Napnij pośladki i oddychaj.",
            ]),
        ExerciseDefinition(
            id: "side-plank", name: "Deska bokiem", category: .core, equipment: .bodyweight, kind: .timed, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.obliques, .primary), .init(.abs, .secondary), .init(.glutes, .secondary, contribution: 0.4)],
            instructions: [
                "Oprzyj się na jednym przedramieniu, stopy jedna na drugiej.",
                "Unieś biodra do linii prostej.",
                "Każdą stronę zapisz jako osobną serię.",
            ]),
        ExerciseDefinition(
            id: "treadmill-run", name: "Bieżnia, bieg", category: .cardio, equipment: .machine, kind: .cardio, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.hamstrings, .primary), .init(.calves, .primary), .init(.glutes, .secondary)],
            instructions: [
                "Zepnij klips bezpieczeństwa i zacznij od kilku minut marszu.",
                "Biegnij blisko środka pasa, nie trzymając się poręczy.",
                "Zwalniaj stopniowo na koniec.",
            ]),
        ExerciseDefinition(
            id: "treadmill-walk", name: "Bieżnia, marsz", category: .cardio, equipment: .machine, kind: .cardio, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary), .init(.calves, .primary), .init(.quads, .secondary), .init(.hamstrings, .secondary)],
            instructions: [
                "Ustaw prędkość, przy której możesz mówić pełnymi zdaniami.",
                "Dla większego wysiłku zwiększ nachylenie zamiast prędkości.",
                "Idź wyprostowany, nie wisząc na poręczach.",
            ]),
        ExerciseDefinition(
            id: "elliptical", name: "Orbitrek", category: .cardio, equipment: .machine, kind: .cardio, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.hamstrings, .secondary), .init(.calves, .secondary), .init(.chest, .secondary, contribution: 0.3), .init(.lats, .secondary, contribution: 0.3)],
            instructions: [
                "Stań całymi stopami na platformach i chwyć ruchome drążki.",
                "Pracuj płynnie nogami i rękami, plecy trzymaj prosto.",
                "Reguluj wysiłek oporem.",
            ]),
        ExerciseDefinition(
            id: "stationary-bike", name: "Rower stacjonarny", category: .cardio, equipment: .machine, kind: .cardio, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .secondary), .init(.hamstrings, .secondary), .init(.calves, .secondary)],
            instructions: [
                "Ustaw siodełko tak, aby noga na dole była lekko ugięta.",
                "Pedałuj płynnie, z prostymi plecami.",
                "Reguluj wysiłek oporem i tempem.",
            ]),
        ExerciseDefinition(
            id: "recumbent-bike", name: "Rower poziomy", category: .cardio, equipment: .machine, kind: .cardio, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .secondary), .init(.hamstrings, .secondary), .init(.calves, .secondary)],
            instructions: [
                "Ustaw siedzisko tak, aby noga z przodu była lekko ugięta.",
                "Oprzyj plecy i pedałuj równym tempem.",
                "Reguluj wysiłek oporem.",
            ]),
        ExerciseDefinition(
            id: "air-bike", name: "Rower powietrzny", category: .cardio, equipment: .machine, kind: .cardio, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.hamstrings, .secondary), .init(.calves, .secondary), .init(.chest, .secondary, contribution: 0.4), .init(.lats, .secondary, contribution: 0.4), .init(.triceps, .secondary, contribution: 0.3)],
            instructions: [
                "Ustaw siodełko jak w zwykłym rowerze.",
                "Pedałuj i jednocześnie pracuj rękami.",
                "Opór rośnie razem z tempem, więc zacznij spokojnie.",
            ]),
        ExerciseDefinition(
            id: "rowing-ergometer", name: "Ergometr wioślarski", category: .cardio, equipment: .machine, kind: .cardio, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.lats, .primary), .init(.glutes, .primary), .init(.hamstrings, .secondary), .init(.rhomboids, .secondary), .init(.lowerBack, .secondary), .init(.biceps, .secondary, contribution: 0.4)],
            instructions: [
                "Odepchnij się nogami, potem odchyl tułów, a na końcu przyciągnij uchwyt.",
                "Wracaj w odwrotnej kolejności: ręce, tułów, nogi.",
                "Trzymaj proste plecy przez cały ruch.",
            ]),
        ExerciseDefinition(
            id: "stair-climber", name: "Schody", category: .cardio, equipment: .machine, kind: .cardio, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary), .init(.quads, .primary), .init(.calves, .secondary), .init(.hamstrings, .secondary)],
            instructions: [
                "Ustaw tempo, przy którym nie musisz trzymać się poręczy.",
                "Stawiaj całą stopę i prostuj biodra przy każdym kroku.",
                "Trzymaj tułów prosto.",
            ]),
        ExerciseDefinition(
            id: "ski-ergometer", name: "Ergometr narciarski", category: .cardio, equipment: .machine, kind: .cardio, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.triceps, .primary), .init(.abs, .primary), .init(.glutes, .secondary), .init(.hamstrings, .secondary)],
            instructions: [
                "Chwyć uchwyty nad głową, stopy na szerokość bioder.",
                "Pociągnij w dół, pochylając tułów i lekko uginając kolana.",
                "Wróć do wyprostu i powtarzaj rytmicznie.",
            ]),
        ExerciseDefinition(
            id: "jump-rope", name: "Skakanka", category: .cardio, equipment: .other, kind: .cardio, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.calves, .primary), .init(.quads, .secondary), .init(.forearms, .secondary, contribution: 0.4)],
            instructions: [
                "Trzymaj łokcie przy tułowiu i kręć skakanką z nadgarstków.",
                "Skacz nisko, lądując na przodostopiu.",
                "Zapisuj tylko czas skakania, bez przerw.",
            ]),
        ExerciseDefinition(
            id: "outdoor-run", name: "Bieg w terenie", category: .cardio, equipment: .other, kind: .cardio, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.hamstrings, .primary), .init(.calves, .primary), .init(.glutes, .secondary)],
            instructions: [
                "Zacznij od kilku minut spokojnego truchtu.",
                "Utrzymuj tempo, które dasz radę trzymać do końca.",
                "Wpisz czas i dystans po biegu.",
            ]),
        ExerciseDefinition(
            id: "outdoor-walk", name: "Marsz", category: .cardio, equipment: .other, kind: .cardio, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.glutes, .primary), .init(.calves, .primary), .init(.quads, .secondary), .init(.hamstrings, .secondary)],
            instructions: [
                "Idź równym, żwawym tempem.",
                "Trzymaj wyprostowaną sylwetkę i pracuj rękami.",
                "Wpisz czas i dystans po marszu.",
            ]),
        ExerciseDefinition(
            id: "outdoor-cycling", name: "Rower w terenie", category: .cardio, equipment: .other, kind: .cardio, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .secondary), .init(.hamstrings, .secondary), .init(.calves, .secondary)],
            instructions: [
                "Ustaw siodełko tak, aby noga na dole była lekko ugięta.",
                "Utrzymuj równe tempo pedałowania.",
                "Wpisz czas i dystans po jeździe.",
            ]),
        ExerciseDefinition(
            id: "swimming", name: "Pływanie", category: .cardio, equipment: .other, kind: .cardio, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.frontDelts, .primary), .init(.triceps, .secondary), .init(.chest, .secondary), .init(.glutes, .secondary, contribution: 0.5), .init(.abs, .secondary, contribution: 0.4)],
            instructions: [
                "Zacznij od kilku spokojnych długości.",
                "Oddychaj regularnie i trzymaj ciało blisko powierzchni.",
                "Wpisz łączny czas i dystans.",
            ]),
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    public static func definition(_ id: String) -> ExerciseDefinition? { byID[id] }

    /// Main muscles as one text, by exercise.
    public static let primaryMuscleNames: [String: String] = byID.mapValues { e in
        e.muscles.filter { $0.role == .primary }.sorted { ($0.contribution, $1.muscle.name) > ($1.contribution, $0.muscle.name) }.map(\.muscle.name).joined(separator: ", ")
    }

    /// Movements that don't go there and back, or need more than the figure can show.
    static let withoutMotion: Set<String> = ["treadmill-run", "treadmill-walk", "stationary-bike", "recumbent-bike", "air-bike", "outdoor-run", "outdoor-walk", "outdoor-cycling", "swimming", "jump-rope"]
    /// Whether the figure can show this exercise.
    public static func hasMotion(_ id: String) -> Bool { byID[id] != nil && !withoutMotion.contains(id) }
}
