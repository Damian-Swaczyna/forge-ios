import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import ForgeCore

struct ProfileView: View {
    @Environment(AppSettings.self) private var settings
    @Query private var profiles: [UserProfile]

    var body: some View {
        let profile = profiles.first
        ForgeForm {
            Section {
                NavigationLink { ProfileEditor() } label: {
                    HStack(spacing: Space.l) {
                        IconPlate(icon: "person.fill")
                        VStack(alignment: .leading) {
                            Text(profile.map { $0.name.isEmpty ? "Twój profil" : $0.name } ?? "Twój profil").font(.title3.bold())
                            Text(profile?.goal.title ?? "").foregroundStyle(Color.forgeSecondary)
                        }
                    }
                }
            }
            Section("Trening") {
                NavigationLink { GymView() } label: { LabeledContent { Text(settings.gym?.name ?? "") } label: { Label("Siłownia", systemImage: "building.2") } }.accessibilityIdentifier("gym")
                NavigationLink { MuscleSettingsView() } label: { Label("Mapa mięśni", systemImage: "figure.stand") }
                Picker(selection: settings.binding(\.defaultRest)) {
                    ForEach([0, 30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { Text($0 == 0 ? "Bez przerwy" : NumberText.duration($0)).tag($0) }
                } label: { Label("Domyślna przerwa", systemImage: "timer") }
                Toggle(isOn: settings.binding(\.autoRest)) { Label("Licz przerwę po serii", systemImage: "play.circle") }
                Toggle(isOn: settings.binding(\.keepsScreenOn)) { Label("Nie wygaszaj ekranu w treningu", systemImage: "sun.max") }
            }
            Section("Asystent") {
                NavigationLink { AssistantView() } label: { Label("Pytania i raport", systemImage: "text.bubble") }
                NavigationLink { AgentPreferencesView() } label: { Label("Preferencje i decyzje", systemImage: "slider.horizontal.3") }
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
                NavigationLink { EffectSettingsView() } label: { LabeledContent { Text(settings.values.effectsLevel.title) } label: { Label("Efekty świetlne", systemImage: "sparkles") } }.accessibilityIdentifier("lightEffects")
                NavigationLink { LockSettingsView() } label: { Label("Blokada i podgląd", systemImage: "faceid") }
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
        ForgeForm {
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
        .onDisappear { context.commit() }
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
        ForgeForm {
            Section {
                Toggle("Koniec przerwy między seriami", isOn: settings.binding(\.restAlerts))
                NavigationLink("Przypomnienia o suplementach") { SupplementsView() }
                Toggle("Przypominaj o kopii danych", isOn: settings.binding(\.remindsOfBackup)).accessibilityIdentifier("remindsOfBackup")
                if settings.values.remindsOfBackup {
                    Picker("Jak często", selection: settings.binding(\.backupFrequency)) { ForEach(BackupFrequency.allCases) { Text($0.title).tag($0) } }.accessibilityIdentifier("backupFrequency")
                }
            } footer: { Text("Powiadomienia planuje sam iPhone. Nic nie jest wysyłane na serwer. O kopii danych przypomina jedno powiadomienie o 18:00 i karta na ekranie Start. Samą kopię zawsze robisz ręcznie, bo wymaga Twojego hasła.") }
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
            if settings.values.restAlerts || settings.values.remindsOfBackup { _ = await notifications.requestPermission() }
            isDenied = await notifications.isDenied()
        }
    }
}

struct PrivacyView: View {
    var body: some View {
        ForgeForm {
            Section("Gdzie są Twoje dane") {
                Text("Wszystko, co wpisujesz, jest zapisane tylko na tym iPhonie. FORGE nie ma konta, reklam ani śledzenia.")
            }
            Section("Internet") {
                Text("FORGE łączy się z internetem tylko wtedy, gdy szukasz produktu lub skanujesz kod. Do Open Food Facts trafia wtedy sam kod albo szukany tekst. Posiłki, treningi i dane o zdrowiu nie są nigdzie wysyłane.")
            }
            Section("Zdjęcia sylwetki") {
                Text("FORGE trzyma własną kopię bez danych o miejscu. Nie ma jej w aplikacji Zdjęcia. Jest za to w zaszyfrowanej kopii danych, którą sam robisz. Usunięte zdjęcie odzyskasz tylko z takiej kopii.")
            }
            Section("Asystent") {
                Text("Wnioski i odpowiedzi powstają na tym iPhonie ze stałych reguł. FORGE nie korzysta z zewnętrznego AI i niczego mu nie wysyła. Pytań nie zapisuje. Swoje preferencje i decyzje usuniesz w Profilu.")
            }
            Section("Kopie") {
                Text("Dane mogą trafić do kopii zapasowej iPhone'a, jeśli masz ją włączoną. Plik z ekranu „Eksport i kopia danych” jest zaszyfrowany Twoim hasłem i trafia tylko tam, gdzie go zapiszesz. Eksport CSV nie jest szyfrowany. Przed zmianą formatu bazy przy aktualizacji FORGE odkłada jej kopię na iPhonie i trzyma ją 30 dni.")
            }
            Section("Apple Zdrowie") {
                Text("Jeśli połączysz Apple Zdrowie, FORGE odczytuje dane i trzyma ich kopię na tym iPhonie. Nigdzie ich nie wysyła. Zapisuje tam tylko trening nagrany aplikacją na Apple Watch.")
            }
            Section("Blokada") {
                Text("Face ID, Touch ID i kod sprawdza iOS. FORGE dostaje tylko odpowiedź, czy się udało, i nie ma dostępu do danych twarzy ani palca. Blokada chroni ekran aplikacji. Przypomnienia, licznik przerwy i synchronizacja działają także wtedy, gdy FORGE jest zablokowane.")
            }
            Section("Uprawnienia") {
                Text("FORGE prosi o zgodę na powiadomienia dopiero wtedy, gdy zaczniesz pierwszą przerwę między seriami albo włączysz przypomnienie. Aparat służy do odczytania kodu kreskowego, z którego obraz nie jest zapisywany, i do zdjęć sylwetki. Dostęp do zdjęć obejmuje tylko te, które wybierzesz.")
            }
        }
        .forgeScreen()
        .navigationTitle("Prywatność")
    }
}

struct AboutView: View {
    var body: some View {
        ForgeForm {
            Section { LabeledContent("Wersja", value: ["CFBundleShortVersionString", "CFBundleVersion"].compactMap { Bundle.main.object(forInfoDictionaryKey: $0) as? String }.joined(separator: ", kompilacja ")) }
            Section("Model anatomiczny") {
                Text("BodyParts3D, © The Database Center for Life Science licensed under CC Attribution 4.0 International")
                Text("Zmiany: modele mięśni i serca zostały zrenderowane jako ilustracja, z własnym światłem i powierzchnią, a fragmenty osłaniające głębsze mięśnie i naczynia przy sercu zostały przycięte.")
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
                Text("Udział mięśni w ćwiczeniu to przybliżenie, a nie pomiar.")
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
            ForgeForm {
                VStack(spacing: Space.m) {
                    MuscleStage(intensities: [.chest: 1, .quads: 1, .lats: 1, .frontDelts: 0.45, .triceps: 0.45, .glutes: 0.45], height: 240, showsLabels: false)
                    Text("Witaj w FORGE").font(.forgeScreen)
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
