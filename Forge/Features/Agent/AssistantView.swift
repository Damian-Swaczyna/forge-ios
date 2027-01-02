import SwiftUI
import SwiftData
import ForgeCore

/// Questions about the user's own data, answered by rules on the phone.
struct AssistantView: View {
    private enum Asked: Equatable { case question(AgentQuestion, String?), text(String) }
    @Environment(AgentStore.self) private var agent
    @Environment(AppSettings.self) private var settings
    @State private var text = ""
    @State private var asked: Asked?

    private static let groups: [(title: String, questions: [AgentQuestion])] = [
        ("Dzisiejszy trening", [.nextWorkout, .modifyToday, .shorten]),
        ("Tydzień", [.weekLeast, .wasEnough, .nextWeek, .neglected]),
        ("Postępy", [.partProgress, .stagnation, .strength, .lastMonth, .recomposition, .changePlan, .improve])
    ]

    private var answer: AgentAnswer? {
        switch asked {
        case .question(let question, let exercise): agent.answer(question, exerciseID: exercise)
        case .text(let text): agent.answer(text: text)
        case nil: nil
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    HStack(spacing: Space.s) {
                        TextField("Zapytaj o swoje dane", text: $text).submitLabel(.send).onSubmit(ask)
                            .padding(Space.m).background(Color.forgeRaised, in: .rect(cornerRadius: Space.smallRadius))
                            .accessibilityIdentifier("question")
                        Button(action: ask) {
                            Image(systemName: "arrow.up").font(.headline).foregroundStyle(Color.forgeOnAccent).frame(width: 46, height: 46).background(Color.forgeAccent, in: .rect(cornerRadius: Space.smallRadius))
                        }
                        .buttonStyle(.plain).disabled(trimmed.isEmpty).opacity(trimmed.isEmpty ? 0.35 : 1).accessibilityLabel("Zapytaj")
                    }
                    if let problem = agent.problem { Text(problem).font(.footnote).foregroundStyle(Color.forgeSecondary) }
                    if agent.snapshot == nil { ProgressView().frame(maxWidth: .infinity) }
                    if let answer {
                        AnswerCard(answer: answer) {
                            if case .question(.strength, let id) = asked { exercisePicker(id) }
                            if case .question(.partProgress, let id) = asked { partPicker(id) }
                        }.id("answer")
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        SectionTitle(title: "Pytania")
                        ForEach(Self.groups, id: \.title) { group in
                            Text(group.title).font(.forgeLabel).foregroundStyle(Color.forgeAccentText).padding(.top, Space.m).accessibilityAddTraits(.isHeader)
                            ForEach(group.questions) { question in
                                Button { asked = .question(question, nil) } label: {
                                    HStack {
                                        Text(question.title).font(.subheadline).multilineTextAlignment(.leading)
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.forgeSecondary)
                                    }
                                    .frame(minHeight: 48)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("ask-\(question.rawValue)")
                            }
                        }
                    }
                    .forgeCard()
                    NavigationLink { AgentReportView() } label: { Label("Raport tygodnia i miesiąca", systemImage: "doc.text") }.buttonStyle(.forgeSecondary)
                    Text("Odpowiedzi liczą stałe reguły na tym iPhonie, bez internetu i modelu AI. FORGE nic nie zmienia bez Ciebie i nie ocenia zdrowia. Pytań nie zapisuje.")
                        .font(.caption).foregroundStyle(Color.forgeSecondary)
                }
                .padding(Space.l)
            }
            .onChange(of: asked) { withAnimation(Motion.move) { proxy.scrollTo("answer", anchor: .top) } }
        }
        .scrollDismissesKeyboard(.immediately)
        .forgeScreen()
        .navigationTitle("Asystent")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { NavigationLink { AgentPreferencesView() } label: { Label("Preferencje asystenta", systemImage: "slider.horizontal.3") } }
        .task { await agent.refresh() }
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func ask() {
        guard !trimmed.isEmpty else { return }
        hideKeyboard()
        asked = .text(trimmed)
    }

    private func partPicker(_ id: String?) -> some View {
        Menu {
            ForEach(BodyPart.allCases) { part in Button(part.title) { asked = .question(.partProgress, part.rawValue) } }
        } label: { Label((id.flatMap(BodyPart.init) ?? .chest).title, systemImage: "chevron.up.chevron.down").font(.subheadline.weight(.semibold)).frame(minHeight: 44) }
            .tint(Color.forgeAccentText)
    }
    private func exercisePicker(_ id: String?) -> some View {
        let list = agent.trainedExercises
        return Menu {
            ForEach(list, id: \.id) { exercise in Button(exercise.name) { asked = .question(.strength, exercise.id) } }
        } label: { Label(list.first { $0.id == id }?.name ?? "Wybierz ćwiczenie", systemImage: "chevron.up.chevron.down").font(.subheadline.weight(.semibold)).frame(minHeight: 44) }
            .tint(Color.forgeAccentText)
    }
}

private struct AnswerCard<Extra: View>: View {
    let answer: AgentAnswer
    @ViewBuilder let extra: () -> Extra
    @Environment(AppSettings.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            Text(answer.title).font(.forgeTitle).accessibilityAddTraits(.isHeader)
            extra()
            Text(answer.summary).accessibilityIdentifier("answerSummary")
            ForEach(answer.exercises) { item in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        if let step = item.step { Text(settings.describe(step)).font(.subheadline.weight(.semibold)).monospacedDigit() }
                    }
                    Text(item.reason).font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            ForEach(answer.insights) { InsightRow(insight: $0) }
            ForEach(answer.conflicts) { ConflictRow(conflict: $0) }
            if !answer.missing.isEmpty {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("Czego brakuje").font(.forgeLabel).foregroundStyle(Color.forgeAccentText)
                    ForEach(Array(Set(answer.missing)).sorted(), id: \.self) { Text($0).font(.footnote).foregroundStyle(Color.forgeSecondary) }
                }
            }
        }
        .forgeCard()
    }
}

/// The last week or month next to the one before, and at most three tips.
struct AgentReportView: View {
    @Environment(AgentStore.self) private var agent
    @Environment(AppSettings.self) private var settings
    @State private var days = 7

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                Picker("Okres", selection: $days) {
                    Text("7 dni").tag(7)
                    Text("30 dni").tag(30)
                }
                .pickerStyle(.segmented)
                if let snapshot = agent.snapshot, let report = agent.report {
                    comparison(PeriodComparison(snapshot, days: days))
                    if report.tips.isEmpty {
                        EmptyCard(icon: "checkmark.circle", title: "Bez wskazówek", message: "Nic w danych nie jest na tyle pewne, żeby coś zmieniać.")
                    } else {
                        list("Najważniejsze", report.tips)
                    }
                    if !report.conflicts.isEmpty {
                        VStack(alignment: .leading, spacing: Space.l) {
                            SectionTitle(title: "Sprzeczne sygnały")
                            ForEach(report.conflicts) { ConflictRow(conflict: $0) }
                        }
                        .forgeCard()
                    }
                    let tips = Set(report.tips.map(\.id))
                    ForEach(AgentModule.allCases) { module in
                        let rest = report.insights(of: module).filter { !tips.contains($0.id) }
                        if !rest.isEmpty { list(module.title, rest, allowsAnswer: false) }
                    }
                    Text("Wnioski opierają się na okresach podanych przy każdym z nich, a nie tylko na wybranych dniach.").font(.footnote).foregroundStyle(Color.forgeSecondary)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Raport")
        .navigationBarTitleDisplayMode(.inline)
        .task { if agent.snapshot == nil { await agent.refresh() } }
    }

    private func list(_ title: String, _ insights: [Insight], allowsAnswer: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: Space.l) {
            SectionTitle(title: title)
            ForEach(insights) { InsightRow(insight: $0, allowsAnswer: allowsAnswer) }
        }
        .forgeCard()
    }

    private func comparison(_ c: PeriodComparison) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionTitle(title: "Ostatnie \(days) dni", detail: "poprzednie \(days) dni")
            row("Treningi", "\(c.now.workouts)", "\(c.before.workouts)")
            row("Serie", "\(c.now.sets)", "\(c.before.sets)")
            row("Objętość", settings.volume(c.now.volumeKg), settings.volume(c.before.volumeKg))
            row("Dni z pełną dietą", "\(c.now.fullFoodDays)", "\(c.before.fullFoodDays)")
        }
        .forgeCard()
    }
    private func row(_ title: String, _ now: String, _ before: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.subheadline)
            Spacer()
            Text(now).font(.headline)
            Text(before).font(.subheadline).foregroundStyle(Color.forgeSecondary).frame(minWidth: 80, alignment: .trailing)
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(now), wcześniej \(before)")
    }
}

/// What the user told FORGE about their taste, and what they answered to tips. Everything can be changed and deleted.
struct AgentPreferencesView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AgentStore.self) private var agent
    @Environment(WorkoutStore.self) private var store
    @Query private var profiles: [UserProfile]
    @Query(filter: #Predicate<Exercise> { $0.isFavorite && !$0.isArchived }, sort: \Exercise.name) private var favorites: [Exercise]
    @State private var confirmsClear = false

    var body: some View {
        let answers = settings.values.decisions.filter { $0.action != .shown }.sorted { $0.date > $1.date }
        ForgeForm {
            Section {
                Toggle("Wskazówka na ekranie Start", isOn: settings.binding(\.agent.showsTips))
                Picker("Uzasadnienia", selection: settings.binding(\.agent.detail)) { ForEach(AgentPreferences.Detail.allCases) { Text($0.title).tag($0) } }
            } footer: { Text("Najwyżej jedna wskazówka w tygodniu i nigdy podczas treningu. FORGE nie wysyła wskazówek jako powiadomień.") }
            if let profile = profiles.first {
                Section { FrequencyStepper(profile: profile) }
            }
            Section {
                ForEach(favorites) { Text($0.name) }
                    .onDelete { offsets in
                        for index in offsets { favorites[index].isFavorite = false }
                        store.save()
                    }
                if favorites.isEmpty { Text("Brak").foregroundStyle(Color.forgeSecondary) }
            } header: { Text("Ulubione ćwiczenia") } footer: { Text("Dodasz je gwiazdką w opisie ćwiczenia. Asystent wybiera je najpierw.") }
            Section {
                ForEach(Equipment.allCases) { item in
                    Toggle(item.title, isOn: Binding(get: { settings.values.agent.equipment.contains(item) }, set: { isOn in
                        settings.update { if isOn { $0.agent.equipment.insert(item) } else { $0.agent.equipment.remove(item) } }
                    }))
                }
            } header: { Text("Dostępny sprzęt") } footer: { Text("Gdy nic nie zaznaczysz, asystent zakłada, że masz każdy sprzęt.") }
            Section {
                ForEach(answers) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                        Text("\(item.action == .accepted ? "Przydatne" : "Odrzucone"), \(item.date.formatted(.dateTime.day().month().year()))").font(.footnote).foregroundStyle(Color.forgeSecondary)
                    }
                }
                .onDelete { offsets in agent.forget(Set(offsets.map { answers[$0].id })) }
                if answers.isEmpty { Text("Brak").foregroundStyle(Color.forgeSecondary) }
                if !settings.values.decisions.isEmpty { Button("Usuń całą historię wskazówek", role: .destructive) { confirmsClear = true }.foregroundStyle(Color.forgeDanger) }
            } header: { Text("Twoje decyzje") } footer: { Text("Przesuń w lewo, aby usunąć. Po usunięciu odrzucona wskazówka może wrócić.") }
        }
        .forgeScreen()
        .navigationTitle("Preferencje asystenta")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Usunąć historię wskazówek?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Usuń", role: .destructive) { agent.forget(Set(settings.values.decisions.map(\.id))) }
        } message: { Text("Pomiary i treningi zostaną.") }
        .onDisappear {
            store.save()
            Task { await agent.refresh() }
        }
    }
}

private struct FrequencyStepper: View {
    @Bindable var profile: UserProfile
    var body: some View { Stepper("Treningi w tygodniu: \(profile.weeklyWorkoutGoal)", value: $profile.weeklyWorkoutGoal, in: 1...7) }
}
