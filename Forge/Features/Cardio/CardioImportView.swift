import SwiftUI
import SwiftData
import PhotosUI
import ForgeCore

/// Adds a workout from a screenshot of Apple's workout summary. Everything that was read can be corrected before it is saved.
struct CardioImportView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(HealthSync.self) private var health
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Exercise> { $0.kindRaw == "cardio" }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var photo: PhotosPickerItem?
    @State private var isReading = false
    @State private var message: String?
    @State private var found: WorkoutScreenshot?
    @State private var slug = ""
    @State private var start = Date.now
    @State private var minutes = 0.0
    @State private var meters = 0.0
    @State private var pulse = 0.0
    @State private var kcal = 0.0

    private var seconds: Int { Int((minutes * 60).rounded()) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(found == nil ? "Wybierz zrzut ekranu" : "Wybierz inny zrzut", systemImage: "photo.on.rectangle")
                    }
                    .accessibilityIdentifier("pickScreenshot")
                    if isReading { HStack { ProgressView(); Text("Czytam zrzut…").foregroundStyle(Color.forgeSecondary) } }
                    if let message { Text(message).font(.subheadline).foregroundStyle(Color.forgeSecondary) }
                } footer: {
                    Text("Otwórz trening w aplikacji Fitness na iPhonie, zrób zrzut podsumowania i wybierz go tutaj. FORGE czyta z niego liczby na telefonie, obraz nigdzie nie jest wysyłany ani zapisywany.")
                }
                Section("Trening") {
                    Picker("Rodzaj", selection: $slug) {
                        Text("Wybierz").tag("")
                        ForEach(exercises) { Text($0.name).tag($0.slug) }
                    }
                    DatePicker("Początek", selection: $start, in: ...Date.now)
                    NumberRow(label: "Czas", unit: "min", value: minutes, decimals: 2, maximum: 600) { minutes = $0 }
                    NumberRow(label: "Dystans", unit: settings.distanceUnit, value: settings.displayDistance(meters), decimals: 2, maximum: 1000) { meters = settings.storedDistance($0) }
                    NumberRow(label: "Średnie tętno", unit: "ud./min", value: pulse, decimals: 0, maximum: 240) { pulse = $0 }
                    NumberRow(label: "Kalorie aktywne", unit: "kcal", value: kcal, decimals: 0, maximum: 9999) { kcal = $0 }
                }
                if seconds > 0 {
                    Section {
                        preview
                        if store.similarCardio(start: start, seconds: seconds) != nil {
                            Label("Podobny trening z tego dnia już jest w FORGE. Jeśli to ten sam, nie dodawaj go drugi raz.", systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(Color.seriesFat)
                        }
                    }
                }
            }
            .forgeScreen()
            .navigationTitle("Z Apple Treningów")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Dodaj", action: save).disabled(slug.isEmpty || seconds <= 0 || isReading).accessibilityIdentifier("addCardio") }
            }
            .task(id: photo) { await read() }
        }
        .tint(Color.forgeAccentText)
    }

    /// What this workout does to the week it belongs to.
    private var preview: some View {
        let goal = settings.values.weeklyCardioMinutes
        let before = CardioWeek(sessions: store.sessions, goalMinutes: goal, now: start)
        let after = (before.seconds + seconds) / 60
        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                Text("\(before.minutes)").foregroundStyle(Color.forgeSecondary)
                Image(systemName: "arrow.right").font(.headline).foregroundStyle(Color.forgeAccentText).accessibilityLabel("teraz")
                Text("\(after) min")
            }
            .font(.forgeNumber).monospacedDigit()
            ProgressBar(value: Double(after) / Double(max(1, goal)))
            Text(after >= goal ? "Cel \(goal) minut w tym tygodniu zrobiony" : "Do celu \(goal) minut zabraknie \(goal - after)").font(.subheadline).foregroundStyle(Color.forgeAccentText)
        }
        .padding(.vertical, Space.xs)
    }

    private func read() async {
        guard let photo else { return }
        (isReading, message) = (true, nil)
        defer { isReading = false }
        do {
            guard let data = try await photo.loadTransferable(type: Data.self) else { throw ScreenshotReader.Failure.noPicture }
            let lines = try await ScreenshotReader.lines(in: data)
            guard !Task.isCancelled else { return }
            show(WorkoutScreenshot(lines: lines, now: .now))
        } catch is CancellationError {
        } catch { message = "Nie udało się odczytać zrzutu. \(error.localizedDescription) Możesz wpisać dane ręcznie." }
    }

    private func show(_ new: WorkoutScreenshot) {
        found = new
        guard !new.isEmpty else {
            message = "Na tym obrazie nie ma danych treningu. Wybierz zrzut podsumowania albo wpisz dane ręcznie."
            return
        }
        slug = new.exerciseID ?? ""
        minutes = Double(new.seconds ?? 0) / 60
        meters = new.meters ?? 0
        pulse = Double(new.heartRate ?? 0)
        kcal = Double(new.activeKcal ?? 0)
        if let date = new.start { start = date }
        var missing: [String] = []
        if new.exerciseID == nil { missing.append("rodzaju") }
        if new.start == nil || !new.hasTime { missing.append(new.start == nil ? "daty" : "godziny") }
        if new.seconds == nil { missing.append("czasu") }
        message = new.isStrength ? "To wygląda na trening siłowy. Tutaj dodajesz tylko cardio."
            : missing.isEmpty ? "Sprawdź liczby, zanim dodasz trening." : "Nie widzę \(missing.joined(separator: ", ")). Uzupełnij i sprawdź resztę."
    }

    private func save() {
        guard let exercise = exercises.first(where: { $0.slug == slug }) else { return }
        let notes = ["Z Apple Treningów", pulse > 0 ? "średnie tętno \(Int(pulse)) ud./min" : nil, kcal > 0 ? "\(Int(kcal)) kcal aktywnych" : nil].compactMap { $0 }.joined(separator: ", ")
        let past = WorkoutStore.PastCardio(exercise: exercise, start: start, seconds: seconds, distanceMeters: meters > 0 ? meters : nil, notes: notes)
        if store.addCardio(past) != nil {
            health.reconcile()
            dismiss()
        }
    }
}
