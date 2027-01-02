import SwiftUI
import SwiftData
import ForgeCore

/// Connects Apple Health and shows what came from it.
struct AppleHealthView: View {
    @Environment(HealthSync.self) private var health
    @Environment(AppSettings.self) private var settings
    @Environment(WatchLink.self) private var watch
    @Query private var workouts: [HealthWorkout]
    @Query private var metrics: [HealthMetric]
    @Query(filter: #Predicate<BodyMeasurement> { $0.healthUUID != nil }) private var measurements: [BodyMeasurement]
    @State private var confirmsDisconnect = false

    var body: some View {
        ForgeForm {
            if !health.isAvailable {
                Section { Text("Apple Zdrowie nie jest dostępne na tym urządzeniu.") }
            } else if health.usesShortcut {
                fromShortcut
            } else if health.isConnected {
                connected
            } else {
                intro
                shortcut
            }
            if let text = watchText { Section("Apple Watch") { Text(text) } }
            if watch.status == .ready || watch.status == .notInstalled || health.readsWorkouts { recording }
            if let message = health.errorMessage {
                Section { Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(Color.forgeDanger) }
            }
        }
        .forgeScreen()
        .navigationTitle("Apple Zdrowie")
        .confirmationDialog("Odłączyć Apple Zdrowie?", isPresented: $confirmsDisconnect, titleVisibility: .visible) {
            Button("Odłącz", role: .destructive) { health.disconnect() }
        } message: { Text("FORGE usunie swoją kopię tych danych. W Apple Zdrowiu nic się nie zmieni.") }
    }

    /// The way around a signature without HealthKit.
    private var shortcut: some View {
        Section {
            addShortcut
            Button { Task { await health.runShortcut() } } label: { Label("Pobierz dane przez Skróty", systemImage: "arrow.down.heart") }.accessibilityIdentifier("runShortcut")
        } header: { Text("Gdy połączenie się nie udaje") } footer: {
            Text("Darmowe konto Apple może nie dawać FORGE dostępu do Zdrowia. Wtedy dane przyniesie aplikacja Skróty: kroki, kalorie, dystans, tętno spoczynkowe, masę ciała i sen, bez treningów z zegarka. Dodaj skrót raz, a potem stuknij „Pobierz”. Dane zostają na tym iPhonie.")
        }
    }
    @ViewBuilder private var addShortcut: some View {
        if let file = HealthInbox.shortcutFile {
            ShareLink(item: file) { Label("Dodaj skrót FORGE Zdrowie", systemImage: "plus.square.on.square") }.accessibilityIdentifier("addShortcut")
        }
    }

    private var fromShortcut: some View {
        Group {
            Section {
                LabeledContent("Ostatnie pobranie", value: health.lastSync?.formatted(.dateTime.day().month().hour().minute()) ?? "jeszcze nie było")
                Button { Task { await health.runShortcut() } } label: { Label("Pobierz nowe dane", systemImage: "arrow.down.heart") }.disabled(health.isSyncing).accessibilityIdentifier("runShortcut")
                addShortcut
            } footer: { Text("Dane przynosi aplikacja Skróty, więc odświeżają się wtedy, gdy stukniesz „Pobierz nowe dane”.") }
            Section {
                LabeledContent("Dni z aktywnością", value: "\(Set(metrics.map(\.startDate)).count)")
                LabeledContent("Pomiary ciała", value: "\(measurements.count)")
            } header: { Text("Wczytane dane") } footer: { if let note = health.shortcutNote { Text(note) } }
            Section { Button("Odłącz Apple Zdrowie", role: .destructive) { confirmsDisconnect = true }.foregroundStyle(Color.forgeDanger).disabled(health.isSyncing) }
        }
    }

    private var watchText: String? {
        switch watch.status {
        case .unsupported, .notPaired: nil
        case .notInstalled: "Aplikacji FORGE nie ma jeszcze na zegarku. Zainstalujesz ją w aplikacji Watch na tym iPhonie."
        case .ready: "Aplikacja na zegarku jest gotowa. Serie odhaczysz na nadgarstku, także gdy tętno nagrywa Apple Trening."
        }
    }

    private var recording: some View {
        Section("Nagrywanie treningu") {
            Picker("Tętno i kalorie nagrywa", selection: Binding(get: { settings.values.recording }, set: { value in settings.update { $0.recording = value } })) {
                ForEach(WorkoutRecording.allCases) { Text($0.title).tag($0) }
            }
            if settings.values.recording == .appleWorkout {
                Text("Zacznij trening siłowy w aplikacji Trening na zegarku, a serie zapisuj w FORGE na iPhonie. Po zakończeniu obu FORGE połączy je w jeden trening.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            } else {
                Text("Zacznij nagrywanie w FORGE na zegarku. Nie włączaj wtedy aplikacji Trening: zegarek nagrywa tylko jeden trening, a drugi kończy pierwszy.").font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
        }
    }

    private var intro: some View {
        Group {
            Section {
                Text("FORGE pokaże obok Twoich treningów dane z iPhone'a, Apple Watch i innych aplikacji.")
                Label("Treningi i tętno", systemImage: "heart")
                Label("Kalorie aktywne i spoczynkowe", systemImage: "flame")
                Label("Kroki, marsz, bieg i rower", systemImage: "figure.walk")
                Label("Masa ciała, tkanka tłuszczowa i talia", systemImage: "scalemass")
                Label("Sen, do zaleceń po treningu", systemImage: "bed.double")
            } footer: { Text("FORGE na iPhonie tylko odczytuje te dane i nigdzie ich nie wysyła. Do Apple Zdrowia zapisuje jedynie trening, który nagrasz aplikacją na Apple Watch.") }
            Section {
                Button { Task { await health.connect() } } label: { Text(health.isSyncing ? "Wczytuję…" : "Połącz z Apple Zdrowiem") }
                    .buttonStyle(.forgePrimary)
                    .disabled(health.isSyncing)
                    .accessibilityIdentifier("connectHealth")
            }
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        }
    }

    private var connected: some View {
        Group {
            Section {
                LabeledContent("Ostatnia synchronizacja", value: health.lastSync?.formatted(.dateTime.day().month().hour().minute()) ?? "jeszcze nie było")
                Button { Task { await health.sync(full: true) } } label: {
                    HStack {
                        Text("Synchronizuj teraz")
                        Spacer()
                        if health.isSyncing { ProgressView() }
                    }
                }
                .disabled(health.isSyncing)
            } footer: { Text("FORGE sprawdza nowe dane przy każdym otwarciu. Ten przycisk wczytuje od nowa cały ostatni rok.") }
            if !settings.values.healthAskedForSleep {
                Section { Button("Dodaj odczyt snu") { Task { await health.connect() } } } footer: { Text("FORGE użyje go tylko do zaleceń po treningu.") }
            }
            if workouts.isEmpty, metrics.isEmpty, measurements.isEmpty, !health.isSyncing {
                Section("Brak danych") {
                    Text("Apple Zdrowie nic nie przekazało. Nie ma tam jeszcze danych albo FORGE nie dostał zgody na odczyt. iOS nie mówi aplikacji, która z tych przyczyn zachodzi.")
                    Text("Zgody sprawdzisz w aplikacji Zdrowie: stuknij swoje zdjęcie, wybierz Aplikacje, a potem FORGE.")
                }
            } else {
                Section("Wczytane dane") {
                    LabeledContent("Treningi", value: "\(workouts.count { !$0.isDuplicate })")
                    LabeledContent("Połączone z treningami FORGE", value: "\(workouts.count { $0.sessionID != nil })")
                    if !health.ambiguous.isEmpty { LabeledContent("Do sprawdzenia w historii", value: "\(health.ambiguous.count)") }
                    LabeledContent("Pominięte powtórki", value: "\(workouts.count { $0.isDuplicate })")
                    LabeledContent("Dni z aktywnością", value: "\(Set(metrics.map(\.startDate)).count)")
                    LabeledContent("Pomiary ciała", value: "\(measurements.count)")
                }
            }
            Section {
                Button("Odłącz Apple Zdrowie", role: .destructive) { confirmsDisconnect = true }.foregroundStyle(Color.forgeDanger).disabled(health.isSyncing)
            } footer: { Text("Samą zgodę na odczyt zmienisz w aplikacji Zdrowie, w sekcji Aplikacje.") }
        }
    }
}

/// Today's movement on the start screen.
struct ActivityCard: View {
    @Environment(HealthSync.self) private var health
    @Environment(AppSettings.self) private var settings
    @Query private var today: [HealthMetric]

    init() {
        let start = Calendar.current.startOfDay(for: .now)
        _today = Query(filter: #Predicate { $0.startDate >= start })
    }

    private func value(_ kind: HealthMetricKind) -> Double? { today.first { $0.typeRaw == kind.rawValue }?.value }

    var body: some View {
        if !health.isAvailable {
            EmptyView()
        } else if !health.isConnected {
            NavigationLink { AppleHealthView() } label: {
                HStack(spacing: Space.l) {
                    Image(systemName: "heart.fill").font(.title2).foregroundStyle(Color.forgeAccentText).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Połącz Apple Zdrowie").font(.headline)
                        Text("Kroki, kalorie i tętno obok Twoich treningów.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(Color.forgeSecondary).accessibilityHidden(true)
                }
                .forgeCard()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Aktywność", detail: "dzisiaj")
                if today.isEmpty {
                    Text("Apple Zdrowie nie ma jeszcze danych z dzisiaj.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                } else {
                    HStack(alignment: .top) {
                        StatTile(label: "kroki", value: value(.steps).map { Int($0).formatted() } ?? "–")
                        StatTile(label: "kcal aktywne", value: value(.activeEnergy).map { Int($0).formatted() } ?? "–")
                        StatTile(label: "marsz i bieg", value: value(.distance).map(settings.distance) ?? "–")
                    }
                }
                if health.usesShortcut {
                    Button { Task { await health.runShortcut() } } label: {
                        Label(health.lastSync.map { "Pobierz nowe dane, ostatnie z \($0.formatted(.dateTime.day().month().hour().minute()))" } ?? "Pobierz nowe dane", systemImage: "arrow.down.heart")
                            .font(.footnote).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.forgeAccentText)
                }
            }
            .forgeCard()
        }
    }
}
