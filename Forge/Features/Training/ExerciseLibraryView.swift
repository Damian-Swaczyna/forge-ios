import SwiftUI
import SwiftData
import PhotosUI
import ForgeCore

/// Search and filters shared by the library and the picker.
struct ExerciseList<Row: View>: View {
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var category: ExerciseCategory?
    @State private var gear: Gear?
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    /// Off while the user looks at everything in spite of the gym.
    @State private var usesGym = true
    /// The whole library, whatever the gym has.
    var showsAll = false
    /// Offered when nothing matches the search, with the typed name.
    var onCreate: ((String) -> Void)?
    /// The text is what was done last time, for the recent exercises.
    @ViewBuilder let row: (Exercise, String?) -> Row

    private enum Gear: String, CaseIterable, Identifiable {
        case machine = "Maszyna", cable = "Wyciąg", dumbbell = "Hantle", barbell = "Sztanga", other = "Inne"
        var id: String { rawValue }
        func has(_ equipment: Equipment) -> Bool {
            switch self {
            case .machine: equipment == .machine
            case .cable: equipment == .cable
            case .dumbbell: equipment == .dumbbell
            case .barbell: equipment == .barbell
            case .other: ![.machine, .cable, .dumbbell, .barbell].contains(equipment)
            }
        }
    }
    private struct Recent: Identifiable {
        let exercise: Exercise, note: String
        var id: String { "recent-\(exercise.slug)" }
    }
    private var gym: GymProfile? { showsAll || !usesGym ? nil : settings.gym }
    private func fits(_ e: Exercise) -> Bool { (category == nil || e.category == category) && gear?.has(e.equipment) != false && gym?.has(e.slug, e.equipment) != false }

    /// What was trained lately, as long as nothing is typed.
    private var recents: [Recent] {
        guard search.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        let known = Dictionary(exercises.map { ($0.slug, $0) }) { first, _ in first }
        return RecentExercise.list(store.sessions, limit: 60).compactMap { last in
            guard let exercise = known[last.id], fits(exercise) else { return nil }
            return Recent(exercise: exercise, note: "\(last.date.formatted(.dateTime.day().month())) · \(settings.describe(last.best, kind: last.kind))")
        }
        .prefix(5).map { $0 }
    }

    private var results: [Exercise] {
        let finder = ExerciseFinder.Search(search)
        return exercises.compactMap { e -> (exercise: Exercise, words: Int, closeness: Double)? in
            guard fits(e),
                  let fit = finder.fit(slug: e.slug, name: e.name, extra: [e.equipment.title, e.category.title, e.primaryMuscleNames]) else { return nil }
            return (e, fit.words, fit.closeness)
        }
        .sorted { a, b in
            if a.words != b.words { return a.words > b.words }
            if a.exercise.isFavorite != b.exercise.isFavorite { return a.exercise.isFavorite }
            // The query already sorts by name, and this sort keeps the order of equals.
            return a.closeness > b.closeness
        }
        .map(\.exercise)
    }

    var body: some View {
        let recents = recents, results = results
        List {
            Section {
                chips {
                    Chip(title: "Wszystkie", isOn: category == nil) { category = nil }
                    ForEach(ExerciseCategory.allCases) { c in Chip(title: c.title, isOn: category == c) { category = c } }
                }
                chips {
                    if !showsAll {
                        // A second tap on the gym in use shows everything.
                        ForEach(settings.values.gyms) { place in
                            Chip(title: place.name, isOn: gym?.id == place.id) {
                                usesGym = gym?.id != place.id
                                if usesGym { settings.update { $0.gymID = place.id } }
                            }
                            .accessibilityHint("Pokazuje tylko to, co jest w tej siłowni")
                        }
                    }
                    // A second tap shows all the equipment again.
                    ForEach(Gear.allCases) { g in Chip(title: g.rawValue, isOn: gear == g) { gear = gear == g ? nil : g } }
                }
            }
            if !recents.isEmpty {
                Section("Ostatnio robione") {
                    ForEach(recents) { row($0.exercise, $0.note).listRowBackground(Color.forgeCard) }
                }
            }
            Section {
                ForEach(results) { row($0, nil).listRowBackground(Color.forgeCard) }
            } header: { if !recents.isEmpty { Text("Wszystkie ćwiczenia") } }
            if results.isEmpty {
                let name = search.trimmingCharacters(in: .whitespaces)
                ContentUnavailableView {
                    Label("Nie ma takiego ćwiczenia", systemImage: "magnifyingglass")
                } description: {
                    Text(name.isEmpty ? "Wybierz inną partię albo inny sprzęt." : "Możesz dodać je jako własne. FORGE podpowie mięśnie, jeśli rozpozna nazwę.")
                } actions: {
                    if gym != nil { Button("Szukaj poza siłownią") { usesGym = false }.buttonStyle(.forgeSecondary) }
                    if !name.isEmpty, let onCreate { Button("Dodaj „\(name)”") { onCreate(name) }.buttonStyle(.forgeSecondary).accessibilityIdentifier("createFromSearch") }
                }
                .listRowBackground(Color.clear)
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ćwiczenie, mięsień lub sprzęt")
        .forgeScreen()
    }

    private func chips(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: Space.s, content: content) }
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

struct ExerciseLabel: View {
    let exercise: Exercise
    /// Replaces the muscles and the equipment.
    var note: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(exercise.name).font(.body.weight(.medium))
                if exercise.isFavorite { Image(systemName: "star.fill").font(.caption).foregroundStyle(Color.forgeAccentText).accessibilityLabel("Ulubione") }
            }
            if note == nil, let english = ExerciseFinder.englishNames[exercise.slug] { Text(english).font(.footnote) }
            Text(note ?? "\(exercise.primaryMuscleNames) · \(exercise.equipment.title)").font(.footnote).foregroundStyle(Color.forgeSecondary)
        }
        .foregroundStyle(Color.forgeText)
        .padding(.vertical, 2)
    }
}

/// Own exercises that were removed from the list. Their workouts were never touched.
private struct ArchivedExercisesView: View {
    @Query(filter: #Predicate<Exercise> { $0.isArchived && $0.isCustom }, sort: \Exercise.name) private var exercises: [Exercise]
    @Environment(\.modelContext) private var context
    var body: some View {
        List {
            if exercises.isEmpty { Text("Brak usuniętych ćwiczeń.").foregroundStyle(Color.forgeSecondary).listRowBackground(Color.forgeCard) }
            ForEach(exercises) { exercise in
                HStack {
                    ExerciseLabel(exercise: exercise)
                    Spacer()
                    Button("Przywróć") {
                        exercise.isArchived = false
                        context.commit()
                    }.buttonStyle(.borderless).tint(Color.forgeAccentText)
                }
                .listRowBackground(Color.forgeCard)
            }
        }
        .forgeScreen()
        .navigationTitle("Usunięte ćwiczenia")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ExerciseLibraryView: View {
    @State private var creating: NewExercise?
    @Query(filter: #Predicate<Exercise> { $0.isArchived && $0.isCustom }) private var archived: [Exercise]
    var body: some View {
        ExerciseList(onCreate: { creating = NewExercise(name: $0) }) { exercise, note in
            NavigationLink { ExerciseDetailView(exercise: exercise) } label: { ExerciseLabel(exercise: exercise, note: note) }
        }
        .navigationTitle("Ćwiczenia")
        .toolbar {
            if !archived.isEmpty { ToolbarItem { NavigationLink { ArchivedExercisesView() } label: { Label("Usunięte ćwiczenia", systemImage: "archivebox") } } }
            ToolbarItem { Button("Nowe ćwiczenie", systemImage: "plus") { creating = NewExercise() } }
        }
        .sheet(item: $creating) { ExerciseEditor(exercise: nil, initialName: $0.name) }
    }
}

struct NewExercise: Identifiable {
    let id = UUID()
    var name = ""
}

struct ExercisePicker: View {
    let onAdd: ([Exercise]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [Exercise] = []
    @State private var creating: NewExercise?

    var body: some View {
        NavigationStack {
            ExerciseList(onCreate: { creating = NewExercise(name: $0) }) { exercise, note in
                Button {
                    if let index = picked.firstIndex(of: exercise) { picked.remove(at: index) } else { picked.append(exercise) }
                } label: {
                    HStack {
                        ExerciseLabel(exercise: exercise, note: note)
                        Spacer()
                        if let index = picked.firstIndex(of: exercise) {
                            Text("\(index + 1)").font(.subheadline.bold()).foregroundStyle(Color.forgeOnAccent)
                                .frame(width: 28, height: 28).background(Color.forgeAccent, in: .circle)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(picked.contains(exercise) ? .isSelected : [])
            }
            .navigationTitle("Dodaj ćwiczenia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("Nowe ćwiczenie", systemImage: "plus") { creating = NewExercise() } }
            }
            .safeAreaInset(edge: .bottom) {
                if !picked.isEmpty {
                    Button("Dodaj (\(picked.count))") {
                        onAdd(picked)
                        dismiss()
                    }
                    .buttonStyle(.forgePrimary)
                    .padding(Space.l)
                    .accessibilityIdentifier("addPicked")
                }
            }
            .sheet(item: $creating) { ExerciseEditor(exercise: nil, initialName: $0.name) { picked.append($0) } }
        }
        .tint(Color.forgeAccentText)
    }
}

/// Creates a custom exercise or edits one. Built-in exercises are not editable.
struct ExerciseEditor: View {
    let exercise: Exercise?
    var initialName = ""
    var onSave: (Exercise) -> Void = { _ in }
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var category = ExerciseCategory.chest
    @State private var equipment = Equipment.machine
    @State private var kind = ExerciseKind.weighted
    @State private var difficulty = Difficulty.beginner
    @State private var isPerSide = false
    @State private var liftsBody = true
    /// Share of the body weight that is lifted, for example 0.64 in a push-up.
    @State private var bodyFraction = 1.0
    @State private var instructions = ""
    @State private var roles: [MuscleGroup: MuscleRole] = [:]
    /// How strongly a muscle works in its role. Kept as long as the role stays the same.
    @State private var shares: [MuscleInvolvement] = []
    @State private var changesHistory = false
    @State private var photo: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var error: String?
    @State private var applied: ExerciseFinder.Suggestion?

    private var suggestion: ExerciseFinder.Suggestion? { exercise == nil ? ExerciseFinder.suggestion(for: name) : nil }
    private var isValid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && roles.values.contains(.primary) }

    var body: some View {
        NavigationStack {
            ForgeForm {
                Section {
                    TextField("Nazwa, na przykład maszyny", text: $name).accessibilityIdentifier("exerciseName")
                    if let suggestion, suggestion != applied {
                        Button { apply(suggestion) } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Użyj podpowiedzi: \(suggestion.muscles.map(\.muscle.name).joined(separator: ", "))")
                                    if let model = suggestion.model { Text("Jak w ćwiczeniu „\(model.name)”").font(.footnote).foregroundStyle(Color.forgeSecondary) }
                                }
                            } icon: { Image(systemName: "sparkles") }
                        }
                        .accessibilityIdentifier("useSuggestion")
                    }
                    Picker("Partia", selection: $category) { ForEach(ExerciseCategory.allCases) { Text($0.title).tag($0) } }
                    Picker("Sprzęt", selection: $equipment) { ForEach(Equipment.allCases) { Text($0.title).tag($0) } }
                    Picker("Poziom", selection: $difficulty) { ForEach(Difficulty.allCases) { Text($0.title).tag($0) } }
                }
                Section {
                    Picker("Sposób zapisu", selection: $kind) { ForEach(ExerciseKind.allCases) { Text($0.title).tag($0) } }
                        .disabled(exercise != nil)
                    if kind == .weighted { Toggle("Ciężar na jedną stronę", isOn: $isPerSide) }
                    if kind == .bodyweight { Toggle("Wliczaj masę ciała do objętości", isOn: $liftsBody) }
                } footer: {
                    Text(kind == .bodyweight ? "Włącz dla podciągania i dipów. Wyłącz dla brzuszków, gdzie unosisz tylko część ciała." : exercise == nil ? "Na jedną stronę: wpisujesz ciężar jednego hantla, a objętość liczy oba." : "Sposobu zapisu nie można zmienić, bo historia przestałaby być porównywalna.")
                }
                Section {
                    MuscleStage(intensities: roles.mapValues { $0 == .primary ? 1 : 0.45 }, height: 320, onTap: { cycle($0) })
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                    ForEach(MuscleGroup.allCases) { muscle in
                        Picker(muscle.name, selection: $roles[muscle]) {
                            Text("Nie pracuje").tag(MuscleRole?.none)
                            ForEach(MuscleRole.allCases) { Text($0.title).tag(MuscleRole?.some($0)) }
                        }
                    }
                    if exercise?.uses?.isEmpty == false { Toggle("Zastosuj też do zapisanych treningów", isOn: $changesHistory) }
                } header: { Text("Mięśnie") } footer: { Text("Dotykaj mięśni na rysunku, aby zmieniać ich rolę. Potrzebny jest co najmniej jeden główny. Zapisane treningi zachowują mięśnie z dnia treningu, chyba że włączysz przełącznik.") }
                Section("Technika") { TextField("Opis, każdy krok w nowej linii", text: $instructions, axis: .vertical).lineLimit(3...8) }
                Section("Zdjęcie") {
                    if let imageData, let image = UIImage(data: imageData) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 200).accessibilityLabel("Zdjęcie ćwiczenia")
                        Button("Usuń zdjęcie", role: .destructive) { self.imageData = nil }.foregroundStyle(Color.forgeDanger)
                    }
                    PhotosPicker("Wybierz zdjęcie", selection: $photo, matching: .images)
                }
            }
            .forgeScreen()
            .navigationTitle(exercise == nil ? "Nowe ćwiczenie" : "Edytuj ćwiczenie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Zapisz", action: save).disabled(!isValid) }
            }
            .alert("Nie udało się zapisać", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") {} } message: { Text(error ?? "") }
            .onAppear(perform: load)
            .onChange(of: category) { _, new in
                guard exercise == nil else { return }
                if new == .cardio { kind = .cardio } else if kind == .cardio { kind = .weighted }
            }
            .onChange(of: photo) { _, item in
                Task {
                    guard let data = try? await item?.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                    imageData = image.preparingThumbnail(of: CGSize(width: 1000, height: 1000 * image.size.height / max(image.size.width, 1)))?.jpegData(compressionQuality: 0.8)
                }
            }
        }
        .tint(Color.forgeAccentText)
    }

    private func cycle(_ muscle: MuscleGroup) {
        switch roles[muscle] {
        case nil: roles[muscle] = .primary
        case .primary: roles[muscle] = .secondary
        case .secondary: roles[muscle] = nil
        }
    }

    /// Fills the form like the similar built-in exercise. Everything can still be changed.
    private func apply(_ suggestion: ExerciseFinder.Suggestion) {
        applied = suggestion
        category = suggestion.category
        roles = Dictionary(suggestion.muscles.map { ($0.muscle, $0.role) }, uniquingKeysWith: { a, _ in a })
        shares = suggestion.muscles
        guard let model = suggestion.model else { return }
        equipment = model.equipment
        kind = model.kind
        isPerSide = model.isPerSide
        liftsBody = model.bodyweightFraction > 0
        bodyFraction = liftsBody ? model.bodyweightFraction : 1
    }

    private func load() {
        if exercise == nil, name.isEmpty { name = initialName }
        guard let exercise, name.isEmpty else { return }
        name = exercise.name
        category = exercise.category
        equipment = exercise.equipment
        kind = exercise.kind
        difficulty = exercise.difficulty
        isPerSide = exercise.isPerSide
        liftsBody = exercise.bodyweightFraction > 0
        bodyFraction = liftsBody ? exercise.bodyweightFraction : 1
        instructions = exercise.instructions.joined(separator: "\n")
        shares = exercise.involvements
        roles = Dictionary(shares.map { ($0.muscle, $0.role) }, uniquingKeysWith: { a, _ in a })
        imageData = exercise.imageData
    }

    private func save() {
        let target = exercise ?? Exercise(name: name)
        if exercise == nil { context.insert(target) }
        target.isCustom = true
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.category = category
        target.equipment = equipment
        target.kind = kind
        target.difficulty = difficulty
        target.isPerSide = kind == .weighted && isPerSide
        target.bodyweightFraction = kind == .assisted || (kind == .bodyweight && liftsBody) ? bodyFraction : 0
        target.instructions = instructions.split(separator: "\n").map(String.init)
        target.imageData = imageData
        let muscles = MuscleInvolvement.list(roles, keeping: shares)
        for item in target.uses ?? [] {
            if changesHistory || item.workout?.endedAt == nil { item.muscles = muscles } else if item.musclesRaw.isEmpty { item.muscles = item.muscles }
        }
        target.setInvolvements(muscles, in: context)
        do {
            try context.save()
            onSave(target)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
