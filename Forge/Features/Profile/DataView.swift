import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import ForgeCore

extension UTType {
    static let forgeBackup = UTType(exportedAs: "app.forge.fitness.backup")
}

/// A prepared file, handed to the system's save dialog.
struct ExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.forgeBackup, .commaSeparatedText]
    let url: URL
    init(url: URL) { self.url = url }
    init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { try FileWrapper(url: url, options: .immediate) }
}

/// Encrypted backups, restoring them, and the CSV export.
struct DataView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @State private var isCreating = false
    @State private var isImporting = false
    @State private var picked: PickedBackup?
    @State private var csv: ExportDocument?
    @State private var message: String?

    var body: some View {
        ForgeForm {
            Section {
                Button { isCreating = true } label: { Label("Utwórz kopię danych", systemImage: "lock.doc") }.accessibilityIdentifier("createBackup")
                Button { isImporting = true } label: { Label("Przywróć z kopii", systemImage: "square.and.arrow.down") }.accessibilityIdentifier("restoreBackup")
                LabeledContent("Ostatnia kopia", value: settings.values.lastBackup?.formatted(.dateTime.day().month().year().hour().minute()) ?? "jeszcze nie było")
                if settings.values.lastBackup != nil, let check = settings.values.lastBackupCheck { LabeledContent("Zapisany plik", value: check.text) }
            } header: { Text("Kopia") } footer: {
                Text("Zaszyfrowany plik z całym FORGE: profil, treningi, ćwiczenia, pomiary, suplementy, dieta, zdjęcia sylwetki i ustawienia. Dane z Apple Zdrowia wrócą po ponownym połączeniu. Usunięcie aplikacji usuwa dane z iPhone'a, więc trzymaj kopię w innym miejscu, na przykład w iCloud Drive lub na komputerze. Kopia tylko na tym iPhonie nie pomoże, gdy go stracisz. Jak często przypominać, ustawisz w Powiadomieniach.")
            }
            Section { HistoryImportButton() } footer: { Text("Plik CSV z eksportu Strong albo Hevy. Zobaczysz, co jest w środku, zanim cokolwiek dodasz.") }
            Section {
                Button(action: exportCSV) { Label("Eksportuj treningi do CSV", systemImage: "tablecells") }
            } footer: { Text("Plik CSV otworzysz w Excelu lub Arkuszach Google. Nie jest szyfrowany.") }
        }
        .forgeScreen()
        .navigationTitle("Dane")
        .sheet(isPresented: $isCreating) { CreateBackupView() }
        .sheet(item: $picked) { RestoreBackupView(file: $0) }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.forgeBackup, .data]) { pick($0) }
        .fileExporter(isPresented: Binding(get: { csv != nil }, set: { if !$0 { csv = nil } }), document: csv, contentTypes: [.commaSeparatedText],
                      defaultFilename: "FORGE treningi \(BackupService.stamp)") { result in
            ExportFolder.empty()
            if case .failure(let error) = result { message = "Nie udało się zapisać pliku. \(error.localizedDescription)" }
        } onCancellation: { ExportFolder.empty() }
        .alert("Dane", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} } message: { Text(message ?? "") }
    }

    private func exportCSV() {
        do {
            let url = try ExportFolder.file("FORGE treningi \(BackupService.stamp).csv")
            try BackupService(context: context).csv().write(to: url, options: .completeFileProtection)
            csv = ExportDocument(url: url)
        } catch { message = "Nie udało się przygotować pliku. \(error.localizedDescription)" }
    }

    private func pick(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            // A copy of its own: the original may live in a cloud folder and change or go away.
            let copy = try ExportFolder.file("przywracanie-\(UUID().uuidString)")
            try FileManager.default.copyItem(at: url, to: copy)
            let handle = try FileHandle(forReadingFrom: copy)
            defer { try? handle.close() }
            picked = PickedBackup(url: copy, name: url.lastPathComponent, isEncrypted: BackupFile.isEncrypted(try handle.read(upToCount: 8) ?? Data()))
        } catch { message = "Nie udało się otworzyć pliku. \(error.localizedDescription)" }
    }
}

struct PickedBackup: Identifiable {
    let url: URL
    let name: String
    let isEncrypted: Bool
    var id: URL { url }
}

/// Password, encryption, saving, confirmation.
struct CreateBackupView: View {
    private enum Stage: Equatable { case password, working, ready, checking, saved(String, BackupCheck) }
    static let minimumLength = 8

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @State private var stage = Stage.password
    @State private var password = ""
    @State private var repeated = ""
    @State private var isVisible = false
    @State private var error: String?
    @State private var document: ExportDocument?
    @State private var isExporting = false
    @State private var isSharing = false

    private var isValid: Bool { password.count >= Self.minimumLength && password == repeated }

    var body: some View {
        NavigationStack {
            ForgeForm {
                switch stage {
                case .password: form
                case .working:
                    HStack(spacing: Space.m) {
                        ProgressView()
                        Text("Szyfruję i sprawdzam kopię…")
                    }
                case .ready:
                    Text("Kopia jest gotowa, ale jeszcze nie jest zapisana.")
                    if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.forgeDanger) }
                    Section {
                        Button("Zapisz w Plikach lub iCloud Drive") { isExporting = true }.buttonStyle(.forgePrimary).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                    }
                    Section {
                        Button("Udostępnij, na przykład przez AirDrop") { isSharing = true }.buttonStyle(.forgeSecondary).listRowInsets(EdgeInsets()).listRowBackground(Color.clear).accessibilityIdentifier("shareBackup")
                    } footer: { Text("Wybierz miejsce poza tym iPhone'em. Plik jest zaszyfrowany Twoim hasłem.") }
                case .checking:
                    HStack(spacing: Space.m) {
                        ProgressView()
                        Text("Sprawdzam zapisany plik…")
                    }
                case .saved(let name, let check):
                    Label("Kopia zapisana", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(Color.forgeAccentText).accessibilityIdentifier("backupSaved")
                    Text(name).font(.footnote).foregroundStyle(Color.forgeSecondary)
                    switch check {
                    case .verified: Text("FORGE otworzył zaszyfrowany plik i sprawdził, że w wybranym miejscu jest taki sam.")
                    case .unchecked: Text("Plik był sprawdzony przed zapisaniem, ale z wybranego miejsca nie udało się go odczytać. Zajrzyj tam i upewnij się, że jest.")
                    case .shared: Text("Plik był sprawdzony przed udostępnieniem. iOS nie mówi, gdzie trafił, więc upewnij się, że dotarł.")
                    }
                    Text("Zapamiętaj hasło albo zapisz je w menedżerze haseł. Bez niego nikt nie otworzy tego pliku, FORGE też nie.")
                }
            }
            .forgeScreen()
            .navigationTitle("Kopia danych")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(isSaved ? "Gotowe" : "Anuluj") { dismiss() }.disabled(isBusy) } }
            .interactiveDismissDisabled(isBusy)
            .fileExporter(isPresented: $isExporting, document: document, contentTypes: [.forgeBackup], defaultFilename: "FORGE \(BackupService.stamp)", onCompletion: finish) {}
            .sheet(isPresented: $isSharing) {
                if let document {
                    ShareSheet(url: document.url) { completed in
                        isSharing = false
                        if completed { done(document.url.lastPathComponent, .shared) }
                    }
                }
            }
            .onDisappear(perform: ExportFolder.empty)
        }
        .tint(Color.forgeAccentText)
    }

    private var isBusy: Bool { stage == .working || stage == .checking }
    private var isSaved: Bool { if case .saved = stage { true } else { false } }

    @ViewBuilder private var form: some View {
        Section {
            field("Hasło", text: $password).accessibilityIdentifier("backupPassword")
            field("Powtórz hasło", text: $repeated).accessibilityIdentifier("backupPasswordAgain")
            Toggle("Pokaż hasło", isOn: $isVisible)
        } footer: {
            if !repeated.isEmpty, password != repeated { Text("Hasła są różne.").foregroundStyle(Color.forgeDanger) } else {
                Text("Co najmniej \(Self.minimumLength) znaków, a najlepiej kilka przypadkowych słów. FORGE nigdzie nie zapisuje hasła. Jeśli je zgubisz, tej kopii nie da się odzyskać.")
            }
        }
        if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.forgeDanger) }
        Button("Zaszyfruj i zapisz", action: create).buttonStyle(.forgePrimary).disabled(!isValid).accessibilityIdentifier("encryptBackup")
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }

    @ViewBuilder private func field(_ title: String, text: Binding<String>) -> some View {
        Group { if isVisible { TextField(title, text: text) } else { SecureField(title, text: text) } }
            .textInputAutocapitalization(.never).autocorrectionDisabled()
    }

    private func create() {
        hideKeyboard()
        error = nil
        stage = .working
        let secret = password, preferences = settings.backupData(), container = context.container
        Task {
            do {
                // The other context reads what is saved.
                try context.save()
                // iOS proposes this name in the save panel.
                let url = try ExportFolder.file("FORGE \(BackupService.stamp).\(BackupService.fileExtension)")
                try await Task.detached(priority: .userInitiated) {
                    try BackupService(context: ModelContext(container)).write(to: url, password: secret, settings: preferences)
                }.value
                (password, repeated) = ("", "")
                document = ExportDocument(url: url)
                stage = .ready
                isExporting = true
            } catch {
                self.error = "Nie udało się utworzyć kopii. \(error.localizedDescription)"
                stage = .password
            }
        }
    }

    private func finish(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url):
            guard let prepared = document?.url else { return }
            error = nil
            stage = .checking
            Task {
                switch await Task.detached(priority: .userInitiated, operation: { BackupService.isSame(url, as: prepared) }).value {
                case true?: done(url.lastPathComponent, .verified)
                case nil: done(url.lastPathComponent, .unchecked)
                case false?:
                    // Nothing counts as a copy here, so the reminder stays as well.
                    error = "Zapisany plik różni się od przygotowanej kopii. Zapisz go jeszcze raz, najlepiej w innym miejscu."
                    stage = .ready
                }
            }
        case .failure(let error): self.error = "Nie udało się zapisać kopii. \(error.localizedDescription)"
        }
    }

    private func done(_ name: String, _ check: BackupCheck) {
        settings.update { ($0.lastBackup, $0.lastBackupCheck, $0.backupSnoozedUntil) = (.now, check, nil) }
        stage = .saved(name, check)
        document = nil
        ExportFolder.empty()
    }
}

/// The share sheet of iOS. `ShareLink` doesn't tell whether anything was shared.
private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    let onEnd: (Bool) -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in onEnd(completed) }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Password, check of the whole file, summary, and only then the database.
struct RestoreBackupView: View {
    private enum Stage { case password, working(String), review(OpenedBackup), done(String) }
    let file: PickedBackup
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.notifications) private var notifications
    @Environment(AppSettings.self) private var settings
    @Environment(WorkoutStore.self) private var store
    @State private var stage = Stage.password
    @State private var password = ""
    @State private var takesProfile = true
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ForgeForm {
                if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.forgeDanger).accessibilityIdentifier("restoreError") }
                switch stage {
                case .password:
                    Section {
                        if file.isEncrypted {
                            SecureField("Hasło kopii", text: $password).textInputAutocapitalization(.never).autocorrectionDisabled().onSubmit(open).accessibilityIdentifier("restorePassword")
                        } else { Text("To starsza kopia bez hasła.") }
                    } header: { Text(file.name) } footer: { Text("FORGE najpierw sprawdzi cały plik. Dopóki tego nie zrobi, nic się nie zmieni.") }
                    Button("Otwórz kopię", action: open).buttonStyle(.forgePrimary).accessibilityIdentifier("openBackup").disabled(file.isEncrypted && password.isEmpty)
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                case .working(let text):
                    HStack(spacing: Space.m) {
                        ProgressView()
                        Text(text)
                    }
                case .review(let backup): review(backup)
                case .done(let text): Label(text, systemImage: "checkmark.circle.fill").accessibilityIdentifier("restoreDone")
                }
            }
            .forgeScreen()
            .navigationTitle("Przywracanie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(isDone ? "Gotowe" : "Anuluj") { dismiss() }.disabled(isWorking) } }
            .interactiveDismissDisabled(isWorking)
            .onDisappear(perform: ExportFolder.empty)
        }
        .tint(Color.forgeAccentText)
    }

    private var isWorking: Bool { if case .working = stage { true } else { false } }
    private var isDone: Bool { if case .done = stage { true } else { false } }

    @ViewBuilder private func review(_ backup: OpenedBackup) -> some View {
        let content = backup.content
        Section {
            LabeledContent("Treningi", value: "\(content.workouts.count)")
            LabeledContent("Zdjęcia sylwetki", value: "\(content.photos?.count ?? 0)")
            LabeledContent("Pomiary", value: "\(content.measurements.count)")
            LabeledContent("Suplementy", value: "\(content.supplements.count)")
            LabeledContent("Posiłki", value: "\(content.meals.count)")
            LabeledContent("Produkty", value: "\(content.products.count)")
        } header: { Text("Kopia z \(content.exportedAt.formatted(.dateTime.day().month(.wide).year()))") } footer: {
            Text("FORGE doda to, czego brakuje na tym iPhonie. Niczego nie usunie ani nie powieli.")
        }
        if content.profile != nil {
            Section { Toggle("Przywróć też profil i ustawienia", isOn: $takesProfile) } footer: { Text("Zastąpią te, które masz teraz.") }
        }
        Button("Przywróć") { restore(backup) }.buttonStyle(.forgePrimary).accessibilityIdentifier("restoreNow")
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }

    private func open() {
        hideKeyboard()
        error = nil
        stage = .working("Odszyfrowuję i sprawdzam kopię…")
        let secret = password, url = file.url
        Task {
            do {
                let opened = try await Task.detached(priority: .userInitiated) {
                    try BackupService.open(Data(contentsOf: url, options: .mappedIfSafe), password: secret)
                }.value
                password = ""
                // On a phone already in use, its own profile is probably the right one.
                takesProfile = store.sessions.isEmpty
                stage = .review(opened)
            } catch {
                self.error = error.localizedDescription
                stage = .password
            }
        }
    }

    private func restore(_ backup: OpenedBackup) {
        error = nil
        stage = .working("Przywracam…")
        Task {
            // Lets the message appear first.
            try? await Task.sleep(for: .milliseconds(100))
            do {
                let summary = try BackupService(context: context).restore(backup, replacingProfile: takesProfile)
                if takesProfile, let data = backup.content.settings { settings.restore(data) }
                store.rebuildHistory()
                if let notifications {
                    if backup.content.supplements.contains(where: { $0.remindersOn && !$0.isArchived }) { _ = await notifications.requestPermission() }
                    SupplementStore(context: context, notifications: notifications).syncReminders()
                }
                stage = .done(summary.text)
            } catch {
                self.error = "Nic nie zostało zmienione. \(error.localizedDescription)"
                stage = .review(backup)
            }
        }
    }
}
