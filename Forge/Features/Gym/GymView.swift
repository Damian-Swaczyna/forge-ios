import SwiftUI
import SwiftData
import ForgeCore

/// What the gym has. Without a profile FORGE offers every exercise.
struct GymView: View {
    @Environment(AppSettings.self) private var settings
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var asksForName = false
    @State private var isRenaming = false
    @State private var name = ""
    @State private var isPicking = false
    @State private var confirmsDelete = false

    private static let choices: [(item: Equipment, title: String)] = [(.machine, "Maszyny"), (.cable, "Wyciągi"), (.dumbbell, "Hantle"), (.barbell, "Sztanga"), (.kettlebell, "Kettlebell"), (.band, "Gumy")]

    var body: some View {
        let gym = settings.gym
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        Chip(title: "Bez ograniczeń", isOn: gym == nil) { settings.update { $0.gymID = nil } }
                        ForEach(settings.values.gyms) { item in Chip(title: item.name, isOn: item.id == gym?.id) { settings.update { $0.gymID = item.id } } }
                        Chip(title: "+ Dodaj", isOn: false) { ask(renaming: false) }.accessibilityIdentifier("addGym")
                    }
                }
                if let gym { profile(gym) } else {
                    EmptyCard(icon: "building.2", title: "Wszystkie ćwiczenia",
                              message: "Dodaj swoją siłownię albo dom. Wybór ćwiczeń, „Zamień” i gotowe plany pokażą wtedy tylko to, co masz na miejscu.")
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle(gym?.name ?? "Siłownia")
        .navigationBarTitleDisplayMode(.inline)
        .alert(isRenaming ? "Nazwa" : "Nowa siłownia", isPresented: $asksForName) {
            TextField("Na przykład Dom", text: $name)
            Button("Zapisz", action: saveName)
            Button("Anuluj", role: .cancel) {}
        }
        .sheet(isPresented: $isPicking) { SingleExercisePicker(title: "Czego tu nie ma") { exercise in settings.updateGym { $0.missing.insert(exercise.slug) } } }
    }

    @ViewBuilder private func profile(_ gym: GymProfile) -> some View {
        VStack(spacing: Space.s) {
            ForEach(Self.choices.filter { choice in exercises.contains { $0.equipment == choice.item } }, id: \.item) { choice in
                let count = exercises.count { $0.equipment == choice.item }
                Toggle(isOn: Binding(get: { gym.equipment.contains(choice.item) }, set: { isOn in
                    settings.updateGym { if isOn { $0.equipment.insert(choice.item) } else { $0.equipment.remove(choice.item) } }
                })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(choice.title)
                        Text(Plural.text(count, "ćwiczenie", "ćwiczenia", "ćwiczeń")).font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier("gym-\(choice.item.rawValue)")
            }
            if gym.equipment.contains(.barbell) {
                NavigationLink { PlateChoiceView() } label: {
                    HStack {
                        Text("Talerze do sztangi")
                        Spacer()
                        Text("Zmień").foregroundStyle(Color.forgeAccentText)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .forgeCard()
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Czego tu nie ma")
            let missing = exercises.filter { gym.missing.contains($0.slug) }
            if missing.isEmpty { Text("Wskaż pojedyncze maszyny, których brakuje, choć inne są.").font(.subheadline).foregroundStyle(Color.forgeSecondary) }
            ForEach(missing) { exercise in
                HStack {
                    Text(exercise.name)
                    Spacer()
                    Button("Przywróć") { settings.updateGym { $0.missing.remove(exercise.slug) } }.font(.subheadline.weight(.semibold)).tint(Color.forgeAccentText).frame(minHeight: 44)
                }
            }
            Button { isPicking = true } label: { Label("Dodaj", systemImage: "plus") }.buttonStyle(.forgeSecondary)
        }
        .forgeCard()
        HStack(spacing: Space.m) {
            Button("Zmień nazwę") { ask(renaming: true) }.buttonStyle(.forgeSecondary)
            Button("Usuń siłownię") { confirmsDelete = true }.buttonStyle(.forgeSecondary)
        }
        .confirmationDialog("Usunąć „\(gym.name)”?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Usuń", role: .destructive) { settings.update { values in
                values.gyms.removeAll { $0.id == gym.id }
                values.gymID = nil
            } }
        } message: { Text("Ćwiczenia i historia zostaną.") }
        Text("Historia i wykresy zawsze pokazują wszystko. Siłownię przełączysz też w wyborze ćwiczeń.").font(.footnote).foregroundStyle(Color.forgeSecondary)
    }

    private func ask(renaming: Bool) {
        isRenaming = renaming
        name = renaming ? settings.gym?.name ?? "" : settings.values.gyms.isEmpty ? "Moja siłownia" : ""
        asksForName = true
    }
    private func saveName() {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(GymProfile.nameLimit))
        guard !clean.isEmpty else { return }
        if isRenaming { settings.updateGym { $0.name = clean } } else {
            let new = GymProfile(name: clean, platesKg: AppSettings.standardPlates(settings.values.weightUnit))
            settings.update {
                $0.gyms.append(new)
                $0.gymID = new.id
            }
        }
    }
}

/// Which plates are there, in the user's unit.
struct PlateChoiceView: View {
    @Environment(AppSettings.self) private var settings
    private static let kg = [50, 25, 20, 15, 10, 5, 2.5, 2, 1.25, 1, 0.5], lb = [100, 55, 45, 35, 25, 15, 10, 5, 2.5, 1.25]

    var body: some View {
        let unit = settings.values.weightUnit, own = settings.platesKg
        List {
            Section {
                ForEach(unit == .kg ? Self.kg : Self.lb, id: \.self) { plate in
                    let kg = unit.toKg(plate)
                    Toggle("\(NumberText.short(plate, decimals: 2)) \(unit.rawValue)", isOn: Binding(get: { own.contains { abs($0 - kg) < 0.01 } }, set: { isOn in
                        settings.updateGym { gym in
                            gym.platesKg.removeAll { abs($0 - kg) < 0.01 }
                            if isOn { gym.platesKg.append(kg) }
                        }
                    }))
                    .listRowBackground(Color.forgeCard)
                }
            } footer: { Text(settings.gym.map { "Zapisane w „\($0.name)”." } ?? "Pierwsza zmiana założy profil „Moja siłownia” z całym sprzętem.") }
        }
        .forgeScreen()
        .navigationTitle("Talerze w siłowni")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One exercise out of the whole library.
struct SingleExercisePicker: View {
    let title: String
    let onPick: (Exercise) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ExerciseList(showsAll: true) { exercise, note in
                Button {
                    onPick(exercise)
                    dismiss()
                } label: { ExerciseLabel(exercise: exercise, note: note).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("pickExercise")
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } } }
        }
        .tint(Color.forgeAccentText)
    }
}
