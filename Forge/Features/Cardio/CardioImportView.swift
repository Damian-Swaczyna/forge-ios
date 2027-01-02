import SwiftUI
import SwiftData
import PhotosUI
import ForgeCore

/// Adds cardio from screenshots of sports apps, several at once, or by hand. Every screenshot is its own activity with its own preview.
/// Nothing is joined or saved by itself, and values that FORGE isn't sure of need a yes.
struct CardioImportView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(HealthSync.self) private var health
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Exercise> { $0.kindRaw == "cardio" }, sort: \Exercise.name) private var exercises: [Exercise]
    static let most = 10
    @State private var photos: [PhotosPickerItem] = []
    @State private var reading: (done: Int, all: Int)?
    @State private var failures: [String] = []
    /// Starts with an empty one, to be filled in by hand.
    @State private var drafts = [CardioDraft(start: .now, hasTime: false)]
    @State private var pictures: [UUID: UIImage] = [:]
    /// The user wants these although they look like something that is there already.
    @State private var allowed: Set<UUID> = []
    @State private var joining: Joining?

    struct Joining: Identifiable { var first: CardioDraft, second: CardioDraft; var id: UUID { second.id } }

    private var hasOnlyEmpty: Bool { drafts.count == 1 && pictures.isEmpty && drafts[0].exerciseID == nil && drafts[0].seconds == nil && drafts[0].meters == nil }
    private func isReady(_ draft: CardioDraft) -> Bool {
        draft.problem(now: .now) == nil && (allowed.contains(draft.id) || draft.twin(in: drafts) == nil && draft.saved(in: store.sessions) == nil)
    }

    var body: some View {
        NavigationStack {
            ForgeForm {
                Section {
                    PhotosPicker(selection: $photos, maxSelectionCount: Self.most, selectionBehavior: .ordered, matching: .images) {
                        Label(pictures.isEmpty ? "Wybierz zrzuty ekranu" : "Dodaj kolejne zrzuty", systemImage: "photo.on.rectangle")
                    }
                    .disabled(reading != nil)
                    .accessibilityIdentifier("pickScreenshot")
                    if let reading { HStack { ProgressView(); Text("Czytam zrzut \(reading.done + 1) z \(reading.all)…").foregroundStyle(Color.forgeSecondary) } }
                    ForEach(failures, id: \.self) { Text($0).font(.subheadline).foregroundStyle(Color.forgeWarning) }
                } footer: {
                    Text("Możesz wybrać do \(Self.most) zrzutów naraz, na przykład z Fitness, Stravy albo Garmina. FORGE czyta liczby na telefonie, obrazy nigdzie nie są wysyłane ani zapisywane.")
                }
                ForEach($drafts) { $draft in
                    CardioDraftSection(draft: $draft, picture: pictures[draft.id], title: drafts.count > 1 ? "Aktywność \((drafts.firstIndex { $0.id == draft.id } ?? 0) + 1) z \(drafts.count)" : "Trening", exercises: exercises,
                                       twin: draft.twin(in: drafts), saved: draft.saved(in: store.sessions), isAllowed: Binding { allowed.contains(draft.id) } set: { if $0 { allowed.insert(draft.id) } else { allowed.remove(draft.id) } },
                                       onJoin: { joining = Joining(first: $0, second: draft) }, onRemove: drafts.count > 1 || pictures[draft.id] != nil ? { remove(draft.id) } : nil)
                }
                if let first = drafts.first(where: { ($0.seconds ?? 0) > 0 }) { Section { preview(first) } }
            }
            .forgeScreen()
            .navigationTitle("Cardio ze zrzutów")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(drafts.count > 1 ? "Dodaj \(drafts.count)" : "Dodaj", action: save).disabled(reading != nil || !drafts.allSatisfy(isReady)).accessibilityIdentifier("addCardio")
                }
            }
            .sheet(item: $joining) { pair in JoinSheet(pair: pair) { join(pair, $0) } }
            .task(id: photos) { await read() }
            #if DEBUG
            .onAppear { if let test = UITestSupport.screenshots, hasOnlyEmpty { add(test.map { ($0, nil) }) } }
            #endif
        }
        .tint(Color.forgeAccentText)
    }

    /// What all of it does to the week of the first activity.
    private func preview(_ first: CardioDraft) -> some View {
        let goal = settings.values.weeklyCardioMinutes, calendar = Calendar.current
        let before = CardioWeek(sessions: store.sessions, goalMinutes: goal, now: first.start)
        let same = drafts.filter { calendar.isDate($0.start, equalTo: first.start, toGranularity: .weekOfYear) }
        let after = (before.seconds + same.compactMap(\.seconds).reduce(0, +)) / 60
        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                Text("\(before.minutes)").foregroundStyle(Color.forgeSecondary)
                Image(systemName: "arrow.right").font(.headline).foregroundStyle(Color.forgeAccentText).accessibilityLabel("teraz")
                Text("\(after) min")
            }
            .font(.forgeNumber).monospacedDigit()
            ProgressBar(value: Double(after) / Double(max(1, goal)))
            Text(after >= goal ? "Cel \(goal) minut w tym tygodniu zrobiony" : "Do celu \(goal) minut zabraknie \(goal - after)").font(.subheadline).foregroundStyle(Color.forgeAccentText)
            if same.count < drafts.count { Text("Pozostałe aktywności są z innych tygodni.").font(.footnote).foregroundStyle(Color.forgeSecondary) }
        }
        .padding(.vertical, Space.xs)
    }

    /// One after another, so that ten big pictures never lie in memory together.
    private func read() async {
        guard !photos.isEmpty else { return }
        let chosen = photos
        failures = []
        var found: [(WorkoutScreenshot, UIImage?)] = []
        for (n, photo) in chosen.enumerated() {
            reading = (n, chosen.count)
            do {
                guard let data = try await photo.loadTransferable(type: Data.self) else { throw ScreenshotReader.Failure.noPicture }
                let lines = try await ScreenshotReader.lines(in: data)
                guard !Task.isCancelled else { break }
                let new = WorkoutScreenshot(lines: lines, now: .now)
                if new.isEmpty { failures.append("Zrzut \(n + 1): nie ma na nim danych treningu.") }
                else { found.append((new, await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: 120, height: 240)))) }
            } catch is CancellationError { break } catch { failures.append("Zrzut \(n + 1): \(error.localizedDescription)") }
        }
        reading = nil
        guard !Task.isCancelled else { return }
        add(found)
        photos = []
    }
    private func add(_ found: [(WorkoutScreenshot, UIImage?)]) {
        guard !found.isEmpty else { return }
        if hasOnlyEmpty { drafts = [] }
        for (new, picture) in found {
            let draft = CardioDraft(new, now: .now)
            drafts.append(draft)
            if let picture { pictures[draft.id] = picture }
        }
    }
    private func remove(_ id: UUID) {
        withAnimation(Motion.change) {
            drafts.removeAll { $0.id == id }
            (pictures[id], allowed) = (nil, allowed.subtracting([id]))
            if drafts.isEmpty { drafts = [CardioDraft(start: .now, hasTime: false)] }
        }
    }
    private func join(_ pair: Joining, _ fields: Set<CardioDraft.Field>) {
        guard let index = drafts.firstIndex(where: { $0.id == pair.first.id }) else { return }
        withAnimation(Motion.change) { drafts[index] = pair.first.joined(with: pair.second, taking: fields) }
        remove(pair.second.id)
    }

    private func save() {
        guard drafts.allSatisfy(isReady) else { return }
        for draft in drafts {
            guard let exercise = exercises.first(where: { $0.slug == draft.exerciseID }) else { continue }
            let notes = [pictures[draft.id] == nil ? "Dodane ręcznie" : "Ze zrzutu ekranu", draft.heartRate.map { "średnie tętno \($0) ud./min" }, draft.activeKcal.map { "\($0) kcal aktywnych" }].compactMap { $0 }.joined(separator: ", ")
            store.addCardio(.init(exercise: exercise, start: draft.start, seconds: draft.seconds ?? 0, distanceMeters: draft.meters, notes: notes))
        }
        health.reconcile()
        dismiss()
    }
}

/// Everything about one activity, open to correction.
private struct CardioDraftSection: View {
    @Binding var draft: CardioDraft
    let picture: UIImage?
    let title: String
    let exercises: [Exercise]
    let twin: (draft: CardioDraft, likeness: CardioDraft.Likeness)?
    let saved: (session: SessionRecord, likeness: CardioDraft.Likeness)?
    @Binding var isAllowed: Bool
    let onJoin: (CardioDraft) -> Void
    let onRemove: (() -> Void)?
    @Environment(AppSettings.self) private var settings

    var body: some View {
        Section {
            if let picture {
                HStack(spacing: Space.m) {
                    Image(uiImage: picture).resizable().scaledToFit().frame(height: 90).clipShape(.rect(cornerRadius: 8)).accessibilityLabel("Podgląd zrzutu")
                    Text(draft.isStrength ? "To wygląda na trening siłowy. Tutaj dodajesz tylko cardio." : "Sprawdź liczby z obrazem obok.").font(.subheadline).foregroundStyle(draft.isStrength ? Color.forgeWarning : Color.forgeSecondary)
                }
            }
            Picker(selection: Binding { draft.exerciseID ?? "" } set: { draft.exerciseID = $0.isEmpty ? nil : $0; seen(.exercise) }) {
                Text("Wybierz").tag("")
                ForEach(exercises) { Text($0.name).tag($0.slug) }
            } label: { name("Rodzaj", .exercise) }
            DatePicker(selection: Binding { draft.start } set: { draft.start = $0; draft.hasTime = true; seen(.start) }, in: ...Date.now) { name("Początek", .start) }
            row((draft.seconds ?? 0) % 60 == 0 ? "Czas" : "Czas (\(NumberText.duration(draft.seconds ?? 0)))", "min", .seconds, Double(draft.seconds ?? 0) / 60, decimals: 2, maximum: 600) { draft.seconds = $0 > 0 ? Int(($0 * 60).rounded()) : nil }
            row("Dystans", settings.distanceUnit, .meters, settings.displayDistance(draft.meters ?? 0), decimals: 2, maximum: 1000) { draft.meters = $0 > 0 ? settings.storedDistance($0) : nil }
            row("Średnie tętno", "ud./min", .heartRate, Double(draft.heartRate ?? 0), decimals: 0, maximum: 240) { draft.heartRate = $0 > 0 ? Int($0) : nil }
            row("Kalorie aktywne", "kcal", .activeKcal, Double(draft.activeKcal ?? 0), decimals: 0, maximum: 9999) { draft.activeKcal = $0 > 0 ? Int($0) : nil }
            if draft.exerciseID != nil, (draft.seconds ?? 0) > 0, !draft.uncertain.isEmpty {
                Toggle("Oznaczone wartości są poprawne", isOn: $draft.isConfirmed).tint(Color.forgeAccent).accessibilityIdentifier("confirmDraft")
            }
            if let saved {
                warning(saved.likeness == .same ? "Ta aktywność wygląda na zapisaną już w FORGE (\(saved.session.date.formatted(.dateTime.day().month().hour().minute())))." : "Możliwe, że to już jest w FORGE (\(saved.session.date.formatted(.dateTime.day().month()))).")
            }
            if let twin {
                warning(twin.likeness == .same ? "Wygląda na tę samą aktywność co wcześniejszy zrzut." : "Może to ta sama aktywność co wcześniejszy zrzut.")
                Button("Wybierz, co połączyć…") { onJoin(twin.draft) }.foregroundStyle(Color.forgeAccentText).accessibilityIdentifier("joinDrafts")
            }
            if twin != nil || saved != nil { Toggle("To osobna aktywność, dodaj ją", isOn: $isAllowed).tint(Color.forgeAccent).accessibilityIdentifier("allowDuplicate") }
            if let onRemove { Button("Usuń z importu", role: .destructive, action: onRemove).foregroundStyle(Color.forgeDanger).accessibilityIdentifier("removeDraft") }
        } header: { Text(title) } footer: {
            if picture != nil || draft.exerciseID != nil || draft.seconds != nil, let problem = draft.problem(now: .now) { Text(problem.text) }
        }
    }

    private func warning(_ text: String) -> some View { Label(text, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(Color.forgeWarning) }
    private func name(_ text: String, _ field: CardioDraft.Field) -> some View {
        HStack(spacing: 6) {
            Text(text)
            if draft.uncertain.contains(field) { Image(systemName: "questionmark.circle").foregroundStyle(Color.forgeWarning).accessibilityLabel("do sprawdzenia") }
        }
    }
    /// A value the user set is theirs, so it needs no second look.
    private func seen(_ field: CardioDraft.Field) { draft.uncertain.remove(field) }
    private func row(_ label: String, _ unit: String, _ field: CardioDraft.Field, _ value: Double, decimals: Int, maximum: Double, _ change: @escaping (Double) -> Void) -> some View {
        HStack {
            if draft.uncertain.contains(field) { Image(systemName: "questionmark.circle").foregroundStyle(Color.forgeWarning).accessibilityLabel("do sprawdzenia") }
            NumberRow(label: label, unit: unit, value: value, decimals: decimals, maximum: maximum) { change($0); seen(field) }
        }
    }
}

/// Two screenshots of one activity: for every value that differs the user picks one.
private struct JoinSheet: View {
    let pair: CardioImportView.Joining
    let onJoin: (Set<CardioDraft.Field>) -> Void
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var second: Set<CardioDraft.Field> = []

    var body: some View {
        NavigationStack {
            ForgeForm {
                let differences = pair.first.differences(from: pair.second)
                Section {
                    ForEach(differences, id: \.self) { field in
                        Picker(title(field), selection: Binding { second.contains(field) } set: { if $0 { second.insert(field) } else { second.remove(field) } }) {
                            Text(value(field, pair.first)).tag(false)
                            Text(value(field, pair.second)).tag(true)
                        }
                        .pickerStyle(.inline)
                    }
                    if differences.isEmpty { Text("Te same wartości nie różnią się między zrzutami.").foregroundStyle(Color.forgeSecondary) }
                } footer: { Text("Wartości, które ma tylko jeden zrzut, trafią do połączonej aktywności. Przed zapisem zobaczysz ją jeszcze raz.") }
            }
            .forgeScreen()
            .navigationTitle("Połącz zrzuty")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Połącz") { onJoin(second); dismiss() }.accessibilityIdentifier("confirmJoin") }
            }
        }
        .tint(Color.forgeAccentText)
    }

    private func title(_ field: CardioDraft.Field) -> String {
        switch field {
        case .exercise: "Rodzaj"
        case .start: "Początek"
        case .seconds: "Czas"
        case .meters: "Dystans"
        case .heartRate: "Średnie tętno"
        case .activeKcal: "Kalorie aktywne"
        }
    }
    private func value(_ field: CardioDraft.Field, _ d: CardioDraft) -> String {
        switch field {
        case .exercise: d.exerciseID.flatMap { ExerciseCatalog.definition($0)?.name } ?? "–"
        case .start: d.start.formatted(.dateTime.day().month().hour().minute())
        case .seconds: NumberText.duration(d.seconds ?? 0)
        case .meters: settings.distance(d.meters ?? 0)
        case .heartRate: "\(d.heartRate ?? 0) ud./min"
        case .activeKcal: "\(d.activeKcal ?? 0) kcal"
        }
    }
}
