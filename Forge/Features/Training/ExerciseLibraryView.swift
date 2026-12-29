import SwiftUI
import SwiftData
import PhotosUI
import ForgeCore

/// Search and filters shared by the library and the picker.
struct ExerciseList<Row: View>: View {
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var category: ExerciseCategory?
    @ViewBuilder let row: (Exercise) -> Row

    private var results: [Exercise] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return exercises.filter { e in
            (category == nil || e.category == category) &&
                (query.isEmpty || e.name.localizedStandardContains(query) || e.equipment.title.localizedStandardContains(query)
                    || e.muscleNames(.primary).localizedStandardContains(query))
        }
        .sorted { ($0.isFavorite ? 0 : 1, $0.name.lowercased()) < ($1.isFavorite ? 0 : 1, $1.name.lowercased()) }
    }

    var body: some View {
        List {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.s) {
                    Chip(title: "Wszystkie", isOn: category == nil) { category = nil }
                    ForEach(ExerciseCategory.allCases) { c in Chip(title: c.title, isOn: category == c) { category = c } }
                }
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            ForEach(results) { row($0).listRowBackground(Color.forgeCard) }
            if results.isEmpty {
                ContentUnavailableView.search(text: search).listRowBackground(Color.clear)
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ćwiczenie, mięsień lub sprzęt")
        .forgeScreen()
    }
}

struct ExerciseLabel: View {
    let exercise: Exercise
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(exercise.name).font(.body.weight(.medium))
                if exercise.isFavorite { Image(systemName: "star.fill").font(.caption).foregroundStyle(Color.forgeAccentText).accessibilityLabel("Ulubione") }
            }
            Text("\(exercise.muscleNames(.primary)) · \(exercise.equipment.title)").font(.footnote).foregroundStyle(Color.forgeSecondary)
        }
        .foregroundStyle(Color.forgeText)
        .padding(.vertical, 2)
    }
}

struct ExerciseLibraryView: View {
    @State private var isCreating = false
    var body: some View {
        ExerciseList { exercise in
            NavigationLink { ExerciseDetailView(exercise: exercise) } label: { ExerciseLabel(exercise: exercise) }
        }
        .navigationTitle("Ćwiczenia")
        .toolbar { Button("Nowe ćwiczenie", systemImage: "plus") { isCreating = true } }
        .sheet(isPresented: $isCreating) { ExerciseEditor(exercise: nil) }
    }
}

struct ExercisePicker: View {
    let onAdd: ([Exercise]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [Exercise] = []
    @State private var isCreating = false

    var body: some View {
        NavigationStack {
            ExerciseList { exercise in
                Button {
                    if let index = picked.firstIndex(of: exercise) { picked.remove(at: index) } else { picked.append(exercise) }
                } label: {
                    HStack {
                        ExerciseLabel(exercise: exercise)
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
                ToolbarItem(placement: .primaryAction) { Button("Nowe ćwiczenie", systemImage: "plus") { isCreating = true } }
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
            .sheet(isPresented: $isCreating) { ExerciseEditor(exercise: nil) { picked.append($0) } }
        }
        .tint(Color.forgeAccentText)
    }
}

/// Creates a custom exercise or edits one. Built-in exercises are not editable.
struct ExerciseEditor: View {
    let exercise: Exercise?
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
    @State private var instructions = ""
    @State private var roles: [MuscleGroup: MuscleRole] = [:]
    @State private var photo: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var error: String?

    private var isValid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && roles.values.contains(.primary) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nazwa", text: $name)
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
                    MuscleStage(intensities: roles.mapValues { $0 == .primary ? 1 : 0.45 }, height: 320) { cycle($0) }
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                    ForEach(MuscleGroup.allCases) { muscle in
                        Picker(muscle.name, selection: $roles[muscle]) {
                            Text("Nie pracuje").tag(MuscleRole?.none)
                            ForEach(MuscleRole.allCases) { Text($0.title).tag(MuscleRole?.some($0)) }
                        }
                    }
                } header: { Text("Mięśnie") } footer: { Text("Dotykaj mięśni na rysunku, aby zmieniać ich rolę. Potrzebny jest co najmniej jeden główny.") }
                Section("Technika") { TextField("Opis, każdy krok w nowej linii", text: $instructions, axis: .vertical).lineLimit(3...8) }
                Section("Zdjęcie") {
                    if let imageData, let image = UIImage(data: imageData) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 200).accessibilityLabel("Zdjęcie ćwiczenia")
                        Button("Usuń zdjęcie", role: .destructive) { self.imageData = nil }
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

    private func load() {
        guard let exercise, name.isEmpty else { return }
        name = exercise.name
        category = exercise.category
        equipment = exercise.equipment
        kind = exercise.kind
        difficulty = exercise.difficulty
        isPerSide = exercise.isPerSide
        liftsBody = exercise.bodyweightFraction > 0
        instructions = exercise.instructions.joined(separator: "\n")
        roles = Dictionary(exercise.involvements.map { ($0.muscle, $0.role) }, uniquingKeysWith: { a, _ in a })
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
        target.bodyweightFraction = kind == .assisted || (kind == .bodyweight && liftsBody) ? 1 : 0
        target.instructions = instructions.split(separator: "\n").map(String.init)
        target.imageData = imageData
        target.setInvolvements(MuscleGroup.allCases.compactMap { m in roles[m].map { MuscleInvolvement(m, $0) } }, in: context)
        do {
            try context.save()
            onSave(target)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
