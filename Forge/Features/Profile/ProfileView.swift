import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import ForgeCore

struct ProfileView: View {
    @Environment(AppSettings.self) private var settings
    @Query private var profiles: [UserProfile]

    var body: some View {
        let profile = profiles.first
        Form {
            Section {
                NavigationLink { ProfileEditor() } label: {
                    HStack(spacing: Space.l) {
                        Image(systemName: "person.crop.circle.fill").font(.system(.largeTitle)).foregroundStyle(Color.forgeAccentText)
                        VStack(alignment: .leading) {
                            Text(profile.map { $0.name.isEmpty ? "Twój profil" : $0.name } ?? "Twój profil").font(.title3.bold())
                            Text(profile?.goal.title ?? "").foregroundStyle(Color.forgeSecondary)
                        }
                    }
                }
            }
            Section("Trening") {
                NavigationLink { MuscleSettingsView() } label: { Label("Mapa mięśni", systemImage: "figure.stand") }
                Picker(selection: settings.binding(\.defaultRest)) {
                    ForEach([0, 30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { Text($0 == 0 ? "Bez przerwy" : NumberText.duration($0)).tag($0) }
                } label: { Label("Domyślna przerwa", systemImage: "timer") }
                Toggle(isOn: settings.binding(\.autoRest)) { Label("Licz przerwę po serii", systemImage: "play.circle") }
            }
            Section("Zdrowie") {
                NavigationLink { AppleHealthView() } label: { Label("Apple Zdrowie", systemImage: "heart") }
                NavigationLink { SupplementsView() } label: { Label("Suplementy", systemImage: "pills") }
                NavigationLink { MealNamesView() } label: { Label("Nazwy posiłków", systemImage: "fork.knife") }
            }
            Section("Aplikacja") {
                Picker(selection: settings.binding(\.weightUnit)) { ForEach(WeightUnit.allCases) { Text($0.rawValue).tag($0) } } label: { Label("Ciężar", systemImage: "scalemass") }
                Picker(selection: settings.binding(\.lengthUnit)) { ForEach(LengthUnit.allCases) { Text($0.rawValue).tag($0) } } label: { Label("Długość", systemImage: "ruler") }
                Picker(selection: settings.binding(\.theme)) { ForEach(AppTheme.allCases) { Text($0.title).tag($0) } } label: { Label("Motyw", systemImage: "circle.lefthalf.filled") }
                NavigationLink { NotificationSettingsView() } label: { Label("Powiadomienia", systemImage: "bell") }
            }
            Section("Dane") {
                NavigationLink { DataView() } label: { Label("Eksport i kopia danych", systemImage: "square.and.arrow.up") }
                NavigationLink { PrivacyView() } label: { Label("Prywatność", systemImage: "lock") }
                NavigationLink { AboutView() } label: { Label("O aplikacji", systemImage: "info.circle") }
            }
        }
        .forgeScreen()
        .navigationTitle("Profil")
    }
}

struct ProfileEditor: View {
    @Query private var profiles: [UserProfile]
    var body: some View {
        if let profile = profiles.first { ProfileForm(profile: profile) }
    }
}

private struct ProfileForm: View {
    @Bindable var profile: UserProfile
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var context
    @Query private var weights: [BodyMeasurement]
    @State private var isAddingWeight = false

    init(profile: UserProfile) {
        self.profile = profile
        let raw = MeasurementKind.weight.rawValue
        _weights = Query(filter: #Predicate { $0.kindRaw == raw }, sort: \.date, order: .reverse)
    }

    var body: some View {
        Form {
            ProfileFields(profile: profile)
            Section {
                Button { isAddingWeight = true } label: {
                    LabeledContent("Masa ciała", value: weights.first.map { settings.weight($0.value) } ?? "Dodaj")
                }
                .foregroundStyle(Color.forgeText)
            }
            Section {
                NumberRow(label: "Kalorie", unit: "kcal", value: profile.targetKcal, decimals: 0) { profile.targetKcal = $0 }
                NumberRow(label: "Białko", unit: "g", value: profile.targetProtein, decimals: 0, maximum: 999) { profile.targetProtein = $0 }
                NumberRow(label: "Węglowodany", unit: "g", value: profile.targetCarbs, decimals: 0, maximum: 2000) { profile.targetCarbs = $0 }
                NumberRow(label: "Tłuszcz", unit: "g", value: profile.targetFat, decimals: 0, maximum: 999) { profile.targetFat = $0 }
                NumberRow(label: "Błonnik", unit: "g", value: profile.targetFiber, decimals: 0, maximum: 200) { profile.targetFiber = $0 }
                if let suggestion = profile.suggestedTargets(weightKg: weights.first?.value) {
                    Button("Użyj wyliczonych: \(Int(suggestion.kcal)) kcal, \(Int(suggestion.protein)) g białka") { profile.targets = suggestion }
                }
            } header: { Text("Dzienne cele") } footer: {
                Text(profile.suggestedTargets(weightKg: weights.first?.value) == nil
                    ? "Podaj datę urodzenia, wzrost i masę ciała, a FORGE zaproponuje cele."
                    : "Wyliczenie ze wzoru Mifflina-St Jeora to punkt startowy, a nie zalecenie medyczne. Koryguj je według trendu masy ciała.")
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .forgeScreen()
        .navigationTitle("Profil i cele")
        .navigationBarTitleDisplayMode(.inline)
        .keyboardDoneButton()
        .sheet(isPresented: $isAddingWeight) { AddMeasurementView(kind: .weight) }
        .onDisappear { try? context.save() }
    }
}

struct ProfileFields: View {
    @Bindable var profile: UserProfile
    @Environment(AppSettings.self) private var settings
    var body: some View {
        Section {
            TextField("Imię", text: $profile.name).textContentType(.givenName)
            if let birthDate = profile.birthDate {
                DatePicker("Data urodzenia", selection: Binding(get: { birthDate }, set: { profile.birthDate = $0 }), in: ...Date.now, displayedComponents: .date)
            } else {
                Button("Podaj datę urodzenia") { profile.birthDate = Calendar.current.date(byAdding: .year, value: -25, to: .now) }
            }
            Picker("Płeć", selection: $profile.sex) { ForEach(BiologicalSex.allCases) { Text($0.title).tag($0) } }
            NumberRow(label: "Wzrost", unit: settings.values.lengthUnit.rawValue, value: settings.values.lengthUnit.fromCm(profile.heightCm), maximum: 250) {
                profile.heightCm = settings.values.lengthUnit.toCm($0)
            }
        } footer: { Text("Płeć i wiek służą tylko do wyliczenia zapotrzebowania na kalorie.") }
        Section {
            Picker("Cel", selection: $profile.goal) { ForEach(FitnessGoal.allCases) { Text($0.title).tag($0) } }
            Picker("Aktywność", selection: $profile.activity) { ForEach(ActivityLevel.allCases) { Text($0.title).tag($0) } }
            Stepper("Treningi w tygodniu: \(profile.weeklyWorkoutGoal)", value: $profile.weeklyWorkoutGoal, in: 1...7)
        }
    }
}

struct MealNamesView: View {
    @Environment(AppSettings.self) private var settings
    @State private var new = ""
    var body: some View {
        List {
            ForEach(settings.values.mealNames, id: \.self) { Text($0) }
                .onMove { from, to in settings.update { $0.mealNames.move(fromOffsets: from, toOffset: to) } }
                .onDelete { offsets in settings.update { if $0.mealNames.count > offsets.count { $0.mealNames.remove(atOffsets: offsets) } } }
            HStack {
                TextField("Nowy posiłek", text: $new).onSubmit(add)
                Button("Dodaj", action: add).disabled(!canAdd)
            }
        }
        .forgeScreen()
        .navigationTitle("Nazwy posiłków")
        .toolbar { EditButton() }
    }
    private var trimmed: String { new.trimmingCharacters(in: .whitespaces) }
    private var canAdd: Bool { !trimmed.isEmpty && !settings.values.mealNames.contains(trimmed) }
    private func add() {
        guard canAdd else { return }
        settings.update { $0.mealNames.append(trimmed) }
        new = ""
    }
}

struct NotificationSettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.notifications) private var notifications
    @Environment(\.openURL) private var openURL
    @State private var isDenied = false
    var body: some View {
        Form {
            Section {
                Toggle("Koniec przerwy między seriami", isOn: settings.binding(\.restAlerts))
                NavigationLink("Przypomnienia o suplementach") { SupplementsView() }
            } footer: { Text("Powiadomienia planuje sam iPhone. Nic nie jest wysyłane na serwer.") }
            if isDenied {
                Section {
                    Text("Powiadomienia dla FORGE są wyłączone w Ustawieniach iPhone'a.")
                    Button("Otwórz Ustawienia") { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) } }
                }
            }
        }
        .forgeScreen()
        .navigationTitle("Powiadomienia")
        .task {
            guard let notifications else { return }
            if settings.values.restAlerts { _ = await notifications.requestPermission() }
            isDenied = await notifications.isDenied()
        }
    }
}

struct DataView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.notifications) private var notifications
    @Environment(WorkoutStore.self) private var store
    @State private var isImporting = false
    @State private var message: String?
    @State private var backup: ExportFile?
    @State private var csv: ExportFile?

    var body: some View {
        Form {
            Section {
                if let backup { ShareLink(item: backup, preview: SharePreview(backup.name)) { Label("Zapisz kopię danych", systemImage: "square.and.arrow.up") } }
                Button { isImporting = true } label: { Label("Przywróć z kopii", systemImage: "square.and.arrow.down") }
            } header: { Text("Kopia") } footer: {
                Text("Kopia zawiera profil, treningi, pomiary, suplementy i dietę. Nie zawiera zdjęć ćwiczeń ani sylwetki, ani danych z Apple Zdrowie, które wrócą po ponownym połączeniu. Przywracanie dodaje tylko brakujące dane. Plik nie jest szyfrowany, więc trzymaj go w bezpiecznym miejscu.")
            }
            Section {
                if let csv { ShareLink(item: csv, preview: SharePreview(csv.name)) { Label("Eksportuj treningi do CSV", systemImage: "tablecells") } }
            } footer: { Text("Plik CSV otworzysz w Excelu lub Arkuszach Google.") }
        }
        .forgeScreen()
        .navigationTitle("Dane")
        .onAppear(perform: prepare)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { restore($0) }
        .alert("Kopia danych", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} } message: { Text(message ?? "") }
    }

    private func prepare() {
        do {
            backup = try BackupService(context: context).json()
            csv = try BackupService(context: context).csv()
        } catch { message = "Nie udało się przygotować plików. \(error.localizedDescription)" }
    }

    private func restore(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            let count = try BackupService(context: context).restore(Data(contentsOf: url))
            store.rebuildHistory()
            if let notifications { SupplementStore(context: context, notifications: notifications).syncReminders() }
            prepare()
            message = count == 0 ? "Gotowe. Wszystkie treningi z kopii już tu były." : "Gotowe. Dodano: \(Plural.workouts(count))."
        } catch { message = error.localizedDescription }
    }
}

struct PrivacyView: View {
    var body: some View {
        Form {
            Section("Gdzie są Twoje dane") {
                Text("Wszystko, co wpisujesz, jest zapisane tylko na tym iPhonie. FORGE nie ma konta, reklam ani śledzenia.")
            }
            Section("Internet") {
                Text("FORGE łączy się z internetem tylko wtedy, gdy szukasz produktu lub skanujesz kod. Do Open Food Facts trafia wtedy sam kod albo szukany tekst. Posiłki, treningi i dane o zdrowiu nie są nigdzie wysyłane.")
            }
            Section("Zdjęcia sylwetki") {
                Text("FORGE trzyma własną kopię bez danych o miejscu. Nie ma jej w aplikacji Zdjęcia ani w pliku z kopią danych, a po usunięciu nie da się jej odzyskać.")
            }
            Section("Kopie") {
                Text("Dane mogą trafić do kopii zapasowej iPhone'a, jeśli masz ją włączoną. Plik z ekranu „Eksport i kopia danych” trafia tylko tam, gdzie go zapiszesz.")
            }
            Section("Apple Zdrowie") {
                Text("Jeśli połączysz Apple Zdrowie, FORGE odczytuje dane i trzyma ich kopię na tym iPhonie. Nigdzie ich nie wysyła. Zapisuje tam tylko trening nagrany aplikacją na Apple Watch.")
            }
            Section("Uprawnienia") {
                Text("FORGE prosi o zgodę na powiadomienia dopiero wtedy, gdy włączysz przypomnienie. Aparat służy do odczytania kodu kreskowego, z którego obraz nie jest zapisywany, i do zdjęć sylwetki. Dostęp do zdjęć obejmuje tylko te, które wybierzesz.")
            }
        }
        .forgeScreen()
        .navigationTitle("Prywatność")
    }
}

struct AboutView: View {
    var body: some View {
        Form {
            Section { LabeledContent("Wersja", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") }
            Section("Model anatomiczny") {
                Text("BodyParts3D, © The Database Center for Life Science licensed under CC Attribution 4.0 International")
                Text("Zmiany: modele mięśni zostały zrenderowane jako ilustracja, a fragmenty osłaniające głębsze mięśnie zostały przycięte.")
                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
                if let url = URL(string: "https://dbarchive.biosciencedbc.jp/en/bodyparts3d/lic.html") { Link("Źródło i licencja", destination: url) }
            }
            Section("Baza produktów") {
                Text("Dane o produktach pochodzą z Open Food Facts i są udostępniane na licencji Open Database License (ODbL). Wpisują je wolontariusze, więc mogą zawierać błędy.")
                if let url = URL(string: "https://world.openfoodfacts.org") { Link("Open Food Facts", destination: url) }
                if let url = URL(string: "https://opendatacommons.org/licenses/odbl/1-0/") { Link("Licencja ODbL", destination: url) }
            }
            Section("Obliczenia") {
                Text("Szacowany 1RM: wzór Epleya, tylko dla serii do 12 powtórzeń. Zapotrzebowanie: wzór Mifflina-St Jeora. To szacunki, a nie porada medyczna.")
                Text("Zalecenia po treningu wynikają ze stałych reguł: najpierw więcej powtórzeń, potem większy ciężar, co najmniej 7 godzin snu i Twoje cele z profilu.")
            }
        }
        .forgeScreen()
        .navigationTitle("O aplikacji")
    }
}

struct OnboardingView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var context
    @Environment(WorkoutStore.self) private var store
    @Query private var profiles: [UserProfile]
    @State private var weight = 0.0

    var body: some View {
        NavigationStack {
            Form {
                VStack(spacing: Space.m) {
                    MuscleStage(intensities: [.chest: 1, .quads: 1, .lats: 1, .frontDelts: 0.45, .triceps: 0.45, .glutes: 0.45], height: 240, showsLabels: false)
                    Text("Witaj w FORGE").font(.title.bold())
                    Text("Podaj kilka danych, a aplikacja wyliczy cele. Wszystko zostaje na tym iPhonie.")
                        .foregroundStyle(Color.forgeSecondary).multilineTextAlignment(.center)
                }
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                Section {
                    NumberRow(label: "Masa ciała", unit: settings.values.weightUnit.rawValue, value: weight, maximum: 800) { weight = $0 }
                }
                if let profile = profiles.first { ProfileFields(profile: profile) }
            }
            .scrollDismissesKeyboard(.interactively)
            .forgeScreen()
            .keyboardDoneButton()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Pomiń") { settings.update { $0.didOnboard = true } } } }
            .safeAreaInset(edge: .bottom) {
                Button("Zaczynamy", action: finish).buttonStyle(.forgePrimary).padding(Space.l).background(.ultraThinMaterial)
            }
        }
        .tint(Color.forgeAccentText)
    }

    private func finish() {
        let kg = settings.values.weightUnit.toKg(weight)
        let isValid = MeasurementKind.weight.validRange.contains(kg)
        if isValid { context.insert(BodyMeasurement(kind: .weight, value: kg)) }
        if let profile = profiles.first, let targets = profile.suggestedTargets(weightKg: isValid ? kg : nil) { profile.targets = targets }
        store.save()
        settings.update { $0.didOnboard = true }
    }
}
