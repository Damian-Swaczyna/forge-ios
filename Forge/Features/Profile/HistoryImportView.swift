import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import ForgeCore

/// Picks the file that Strong or Hevy exported. Everything else happens in the sheet.
struct HistoryImportButton: View {
    @State private var isPicking = false
    @State private var picked: PickedHistory?
    @State private var error: String?

    var body: some View {
        Button { pick() } label: { Label("Importuj ze Strong lub Hevy", systemImage: "tray.and.arrow.down") }
            .accessibilityIdentifier("importHistory")
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.commaSeparatedText, .plainText, .data]) { result in
                do { picked = try PickedHistory(url: result.get()) } catch { self.error = (error as? WorkoutFile.Failure)?.text ?? "Nie udało się otworzyć pliku. \(error.localizedDescription)" }
            }
            .sheet(item: $picked) { HistoryImportView(picked: $0) }
            .alert("Import", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") {} } message: { Text(error ?? "") }
    }
    private func pick() {
        #if DEBUG
        if let text = UITestSupport.importFile { return picked = PickedHistory(text: text) }
        #endif
        isPicking = true
    }
}

struct PickedHistory: Identifiable {
    /// Far more than years of training need.
    static let sizeLimit = 30_000_000
    let id = UUID()
    let text: String

    init(text: String) { self.text = text }
    init(url: URL) throws {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: Self.sizeLimit + 1) ?? Data()
        guard data.count <= Self.sizeLimit, let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? String(data: data, encoding: .windowsCP1250) else { throw WorkoutFile.Failure.unknownFormat }
        self.text = text
    }
}

/// Shows what the file holds and what will be added. Nothing changes before the last button.
struct HistoryImportView: View {
    private enum Stage { case working(String), failed(String), review(WorkoutFile), done(ImportResult), undone }
    private struct Name: Identifiable { let id: String }

    let picked: PickedHistory
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var stage = Stage.working("Czytam plik…")
    @State private var unit: WeightUnit?
    @State private var choices: [String: ImportChoice] = [:]
    @State private var fresh: [WorkoutFile.Session] = []
    @State private var choosing: Name?
    @State private var isBackingUp = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ForgeForm {
                if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.forgeDanger) }
                switch stage {
                case .working(let text):
                    HStack(spacing: Space.m) {
                        ProgressView()
                        Text(text)
                    }
                case .failed(let text): Label(text, systemImage: "exclamationmark.triangle").accessibilityIdentifier("importFailed")
                case .review(let file): review(file)
                case .done(let result): done(result)
                case .undone: Label("Import cofnięty. Historia jest taka jak przedtem.", systemImage: "checkmark.circle.fill").accessibilityIdentifier("importUndone")
                }
            }
            .forgeScreen()
            .navigationTitle("Import historii")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(isFinished ? "Gotowe" : "Anuluj") { dismiss() }.disabled(isWorking) } }
            .interactiveDismissDisabled(isWorking)
            .task { await read(unit: nil) }
            .sheet(isPresented: $isBackingUp) { CreateBackupView() }
            .sheet(item: $choosing) { name in SingleExercisePicker(title: name.id) { choose($0, for: name.id) } }
        }
        .tint(Color.forgeAccentText)
    }

    private var isWorking: Bool { if case .working = stage { true } else { false } }
    private var isFinished: Bool {
        switch stage {
        case .done, .undone, .failed: true
        case .working, .review: false
        }
    }

    @ViewBuilder private func review(_ file: WorkoutFile) -> some View {
        // Names that need a look come first.
        let all = file.names.map(\.name), known = all.count { choices[$0]?.slug != nil }
        let names = all.filter { choices[$0]?.slug == nil } + all.filter { choices[$0]?.slug != nil }
        Section {
            LabeledContent("Treningi", value: "\(file.sessions.count)")
            LabeledContent("Serie", value: "\(file.setCount)")
            if let first = file.sessions.first, let last = file.sessions.last {
                LabeledContent("Okres", value: "\(first.start.formatted(.dateTime.day().month().year())) – \(last.start.formatted(.dateTime.day().month().year()))")
            }
            if file.sessions.count > fresh.count { LabeledContent("Już w historii, pominę", value: "\(file.sessions.count - fresh.count)").accessibilityIdentifier("importKnown") }
            if file.skippedRows > 0 { LabeledContent("Wiersze bez wyniku", value: "\(file.skippedRows)") }
        } header: { Text("Znalezione w pliku z \(file.source.title)") }
        if file.needsUnit {
            Section {
                Picker("Ciężary w pliku", selection: Binding(get: { unit }, set: { new in Task { await read(unit: new) } })) {
                    if unit == nil { Text("Wybierz").tag(WeightUnit?.none) }
                    ForEach(WeightUnit.allCases) { Text($0.rawValue).tag(WeightUnit?.some($0)) }
                }
                .accessibilityIdentifier("importUnit")
            } footer: { Text("Plik nie mówi, czy ciężary są w kilogramach, czy w funtach. Wybierz to, co było ustawione w \(file.source.title).") }
        }
        Section {
            ForEach(names, id: \.self) { row($0) }
        } header: { Text("Ćwiczenia, rozpoznane \(known) z \(names.count)") } footer: {
            Text("Nierozpoznane dodam jako Twoje własne. Mięśnie uzupełnisz w ćwiczeniu, także dla zapisanych treningów.")
        }
        Section {
            Button { isBackingUp = true } label: { Label("Najpierw zrób kopię danych", systemImage: "lock.doc") }
            LabeledContent("Ostatnia kopia", value: settings.values.lastBackup?.formatted(.dateTime.day().month().hour().minute()) ?? "jeszcze nie było")
        } footer: { Text("Import tylko dodaje treningi, niczego nie zmienia ani nie usuwa. Zaraz po nim możesz go cofnąć.") }
        Button(fresh.isEmpty ? "Wszystko już jest w historii" : "Dodaj \(Plural.workouts(fresh.count))") { add(file) }
            .buttonStyle(.forgePrimary).disabled(fresh.isEmpty || (file.needsUnit && unit == nil)).accessibilityIdentifier("importNow")
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }

    private func row(_ name: String) -> some View {
        let slug = choices[name]?.slug, match = slug.flatMap { slug in exercises.first { $0.slug == slug } }
        return Menu {
            Button("Wybierz ćwiczenie z FORGE", systemImage: "list.bullet") { choosing = Name(id: name) }
            if slug != nil { Button("Dodaj jako własne", systemImage: "plus") { set(.create, for: name) } }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).foregroundStyle(Color.forgeText).multilineTextAlignment(.leading)
                    Text(match?.name ?? "nowe własne ćwiczenie").font(.footnote).foregroundStyle(Color.forgeSecondary).multilineTextAlignment(.leading)
                }
                Spacer()
                if match != nil { Image(systemName: "checkmark").foregroundStyle(Color.forgeAccentText).accessibilityLabel("rozpoznane") } else { Text("Wybierz").font(.subheadline).foregroundStyle(Color.forgeAccentText) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("importName")
    }

    @ViewBuilder private func done(_ result: ImportResult) -> some View {
        Label("Dodano \(Plural.workouts(result.workouts.count)) i \(Plural.setsAsObject(result.sets)).", systemImage: "checkmark.circle.fill").foregroundStyle(Color.forgeAccentText).accessibilityIdentifier("importDone")
        if !result.exercises.isEmpty { Text("Nowe własne ćwiczenia: \(result.exercises.count). Znajdziesz je w Trening → Ćwiczenia.") }
        Text("Rekordy i wykresy są już przeliczone.")
        Section {
            Button("Cofnij import", role: .destructive) {
                do {
                    try store.undoImport(result)
                    stage = .undone
                } catch { self.error = "Nie udało się cofnąć. \(error.localizedDescription)" }
            }
            .accessibilityIdentifier("undoImport")
        } footer: { Text("Cofnięcie działa tylko, dopóki ten ekran jest otwarty. Później treningi usuniesz pojedynczo.") }
    }

    private func read(unit new: WeightUnit?) async {
        let text = picked.text, isFirst = choices.isEmpty
        do {
            let file = try await Task.detached(priority: .userInitiated) { try WorkoutFile(text, unit: new ?? .kg) }.value
            unit = new
            if isFirst { choices = store.importChoices(for: file) }
            fresh = store.newSessions(in: file, choices: choices)
            stage = .review(file)
        } catch { stage = .failed((error as? WorkoutFile.Failure)?.text ?? error.localizedDescription) }
    }

    private func choose(_ exercise: Exercise, for name: String) {
        guard case .review(let file) = stage else { return }
        guard WorkoutStore.fits(exercise.kind, ExerciseMatcher.kind(of: WorkoutStore.sets(of: file)[name] ?? [])) else {
            error = "„\(exercise.name)” zapisuje się inaczej niż „\(name)” (powtórzenia albo czas). Wybierz inne ćwiczenie."
            return
        }
        set(.existing(exercise.slug), for: name)
    }
    private func set(_ choice: ImportChoice, for name: String) {
        error = nil
        choices[name] = choice
        // Which workouts count as known depends on the exercises.
        if case .review(let file) = stage { fresh = store.newSessions(in: file, choices: choices) }
    }

    private func add(_ file: WorkoutFile) {
        error = nil
        stage = .working("Dodaję treningi…")
        Task {
            // Lets the message appear first.
            try? await Task.sleep(for: .milliseconds(100))
            do { stage = .done(try store.importHistory(fresh, from: file, choices: choices)) } catch {
                self.error = "Nic nie zostało zmienione. \(error.localizedDescription)"
                stage = .review(file)
            }
        }
    }
}
