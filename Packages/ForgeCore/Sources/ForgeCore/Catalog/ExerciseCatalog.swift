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
            id: "straight-arm-pulldown", name: "Ściąganie prostymi rękami", category: .back, equipment: .cable, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.triceps, .secondary, contribution: 0.4), .init(.rearDelts, .secondary, contribution: 0.4)],
            instructions: [
                "Stań przodem do górnego wyciągu i lekko się pochyl.",
                "Ściągnij drążek do ud prawie prostymi rękami.",
                "Wracaj powoli, aż dłonie będą na wysokości głowy.",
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
            id: "barbell-row", name: "Wiosłowanie sztangą", category: .back, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.lats, .primary), .init(.rhomboids, .primary), .init(.traps, .secondary), .init(.rearDelts, .secondary), .init(.biceps, .secondary), .init(.lowerBack, .secondary), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Pochyl się w biodrach z prostymi plecami.",
                "Przyciągnij sztangę do dolnych żeber.",
                "Opuść ją, nie ruszając tułowiem.",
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
            id: "dumbbell-shoulder-press", name: "Wyciskanie hantli nad głowę", category: .shoulders, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.frontDelts, .primary), .init(.sideDelts, .secondary), .init(.triceps, .secondary)],
            instructions: [
                "Usiądź prosto z hantlami na wysokości uszu.",
                "Wyciśnij, aż ręce będą prawie proste.",
                "Opuść powoli.",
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
            id: "barbell-curl", name: "Uginanie ze sztangą", category: .arms, equipment: .barbell, kind: .weighted, difficulty: .beginner,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .secondary)],
            instructions: [
                "Trzymaj łokcie przy tułowiu.",
                "Ugnij ręce bez odchylania się.",
                "Opuść do prostych rąk.",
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
            id: "hammer-curl", name: "Uginanie młotkowe", category: .arms, equipment: .dumbbell, kind: .weighted, difficulty: .beginner,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.biceps, .primary), .init(.forearms, .primary)],
            instructions: [
                "Trzymaj hantle z dłońmi skierowanymi do siebie.",
                "Ugnij ręce bez bujania.",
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
            id: "overhead-triceps-extension", name: "Prostowanie rąk nad głową", category: .arms, equipment: .cable, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.triceps, .primary)],
            instructions: [
                "Stań tyłem do wyciągu z linką za głową.",
                "Wyprostuj ręce nad głową.",
                "Ugnij powoli, aż poczujesz rozciągnięcie.",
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
            id: "romanian-deadlift", name: "Rumuński martwy ciąg", category: .legs, equipment: .barbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.hamstrings, .primary), .init(.glutes, .primary), .init(.lowerBack, .secondary), .init(.forearms, .secondary, contribution: 0.6), .init(.adductors, .secondary, contribution: 0.5)],
            instructions: [
                "Stań prosto z miękkimi kolanami.",
                "Cofnij biodra i prowadź sztangę wzdłuż ud.",
                "Zatrzymaj, gdy tył ud będzie w pełni rozciągnięty, i wstań.",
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
            id: "walking-lunge", name: "Wykroki", category: .legs, equipment: .dumbbell, kind: .weighted, difficulty: .intermediate,
            isPerSide: true, bodyweightFraction: 0,
            muscles: [.init(.quads, .primary), .init(.glutes, .primary), .init(.hamstrings, .secondary), .init(.adductors, .secondary)],
            instructions: [
                "Trzymaj hantel w każdej ręce.",
                "Zrób krok i opuść tylne kolano w stronę podłogi.",
                "Odepchnij się przednią nogą. Licz powtórzenia jednej nogi.",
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
            id: "hanging-leg-raise", name: "Unoszenie nóg w zwisie", category: .core, equipment: .bodyweight, kind: .bodyweight, difficulty: .intermediate,
            isPerSide: false, bodyweightFraction: 0,
            muscles: [.init(.abs, .primary), .init(.obliques, .secondary), .init(.forearms, .secondary, contribution: 0.5)],
            instructions: [
                "Zwiśnij na drążku bez bujania.",
                "Unieś nogi, podwijając biodra.",
                "Opuść powoli.",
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
    ]

    public static func definition(_ id: String) -> ExerciseDefinition? { all.first { $0.id == id } }
}
