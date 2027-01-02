import SwiftUI
import SwiftData
import ForgeCore

struct NutritionView: View {
    @Environment(AppRouter.self) private var router
    @State private var dayKey = DayKey.key(for: .now)
    @State private var isAdding = false
    @State private var copied: [UUID]?
    @State private var deleted: NutritionStore.DeletedEntry?
    @State private var copiedText = ""
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    private var day: Date { DayKey.date(from: dayKey) ?? .now }

    var body: some View {
        let isToday = dayKey == router.today
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                HStack {
                    Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Poprzedni dzień")
                    Spacer()
                    Text(isToday ? "Dzisiaj" : day.formatted(.dateTime.weekday(.wide).day().month())).font(.headline)
                    Spacer()
                    Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                        .disabled(isToday).opacity(isToday ? 0.3 : 1).accessibilityLabel("Następny dzień")
                }
                .tint(Color.forgeAccentText)
                DayNutrition(dayKey: dayKey, adding: AnyView(adding), onCopied: { ids, key in
                    copied = ids.isEmpty ? nil : ids
                    copiedText = "Skopiowano \(Plural.text(ids.count, "wpis", "wpisy", "wpisów"))."
                    dayKey = key
                }, onDeleted: { entry in withAnimation(Motion.change) { deleted = entry } }).id(dayKey)
                if let copied { undoBar(copied) }
                WeekCaloriesCard().id(router.today)
                NavigationLink { NutritionHistoryView() } label: { Label("Historia i wykresy", systemImage: "chart.bar.xaxis") }.buttonStyle(.forgeSecondary)
            }
            .padding(Space.l)
        }
        .safeAreaInset(edge: .bottom) {
            if let deleted {
                UndoBar(text: "Usunięto: \(deleted.name).") {
                    withAnimation(Motion.change) {
                        NutritionStore(context: context).restore(deleted)
                        dayKey = deleted.dayKey
                        self.deleted = nil
                    }
                }
                .forgeCard(padding: Space.m)
                .padding(.horizontal, Space.l).padding(.bottom, Space.s)
                .task(id: deleted.id) {
                    guard (try? await Task.sleep(for: NutritionStore.undoTime)) != nil else { return }
                    withAnimation(Motion.change) { self.deleted = nil }
                }
            }
        }
        .forgeScreen()
        .navigationTitle("Dieta")
        .toolbar { Button("Dodaj jedzenie", systemImage: "plus") { isAdding = true }.tint(Color.forgeAccentText) }
        .sheet(isPresented: $isAdding) { AddFoodView(day: day) }
        .onChange(of: router.today) { old, new in if dayKey == old { dayKey = new } }
    }

    private var adding: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Button { isAdding = true } label: { Label("Dodaj jedzenie", systemImage: "plus") }.buttonStyle(.forgePrimary)
            if !settings.values.foodSets.isEmpty { sets }
        }
    }

    /// One tap adds the whole set to this day.
    private var sets: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.s) {
                ForEach(settings.values.foodSets) { set in
                    Button {
                        withAnimation(Motion.change) {
                            copied = NutritionStore(context: context).log(set, on: day, order: settings.values.mealNames.firstIndex(of: set.meal) ?? 99)
                            copiedText = "Dodano: \(set.name), \(Int(set.total.kcal.rounded())) kcal."
                        }
                    } label: {
                        Label(set.name, systemImage: "plus").font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(minHeight: 44).background(Color.forgeRaised, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dodaj zestaw \(set.name)")
                    .contextMenu { Button("Usuń zestaw", systemImage: "trash", role: .destructive) { settings.update { $0.foodSets.removeAll { $0.id == set.id } } } }
                }
            }
        }
        .scrollClipDisabled()
    }

    private func undoBar(_ ids: [UUID]) -> some View {
        UndoBar(text: copiedText) {
            NutritionStore(context: context).undoCopy(ids)
            copied = nil
        }
        .forgeCard(padding: Space.m)
    }

    private func move(_ days: Int) { dayKey = DayKey.key(for: Calendar.current.date(byAdding: .day, value: days, to: day) ?? day) }
}

private struct DayNutrition: View {
    @Query private var meals: [Meal]
    @Query private var profiles: [UserProfile]
    @Environment(\.modelContext) private var context
    @State private var editing: FoodEntry?
    @State private var copying: CopySource?
    @State private var saving: Meal?
    @State private var setName = ""
    @Environment(AppSettings.self) private var settings
    /// The sums from before the last meal, while the sheet for adding food closes.
    @State private var held: Macros?
    @State private var change = 0
    /// Counts the meals that were just saved.
    @State private var saved = 0
    @State private var light = 0
    @State private var proteinLight = 0
    @State private var kcalLight = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    private let effects = LightEffects()
    private let dayKey: Int
    /// The buttons for more food, right under the sums.
    private let adding: AnyView
    /// The new entries and the day they went to.
    private let onCopied: ([UUID], Int) -> Void
    private let onDeleted: (NutritionStore.DeletedEntry) -> Void

    init(dayKey: Int, adding: AnyView, onCopied: @escaping ([UUID], Int) -> Void, onDeleted: @escaping (NutritionStore.DeletedEntry) -> Void) {
        self.dayKey = dayKey
        self.adding = adding
        self.onCopied = onCopied
        self.onDeleted = onDeleted
        _meals = Query(filter: #Predicate { $0.dayKey == dayKey }, sort: \.order, animation: Motion.change)
    }

    var body: some View {
        let sum = meals.map(\.total).reduce(Macros(), +)
        let total = held ?? sum
        let target = profiles.first?.targets ?? Macros()
        VStack(alignment: .leading, spacing: Space.l) {
            if target.kcal > 0 {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.l)) : AnyLayout(HStackLayout(spacing: Space.l))
                layout {
                    GaugeRing(value: total.kcal / target.kcal, width: 9, ticks: 60, light: kcalLight) {
                        VStack(spacing: 0) {
                            Text("\(Int(total.kcal.rounded()))").font(.forgeHero).lineLimit(1).minimumScaleFactor(0.5)
                                .contentTransition(.numericText(value: total.kcal)).lightPop(light, scale: 1.1, delay: 0.5)
                            Text("z \(Int(target.kcal)) kcal").font(.forgeLabel).foregroundStyle(Color.forgeSecondary).lineLimit(1).minimumScaleFactor(0.6)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .frame(width: 164, height: 164)
                    left(total, target)
                }
            } else {
                Measure(value: "\(Int(total.kcal.rounded()))", unit: "kcal", font: .forgeHero, number: total.kcal).lightPop(light, scale: 1.1, delay: 0.5, anchor: .leading)
                NavigationLink("Ustaw cele kalorii i białka") { ProfileEditor() }.tint(Color.forgeAccentText).frame(minHeight: 44)
            }
            // Bars toward the goals, or the shares where there are no goals. Never both.
            if target.protein + target.carbs + target.fat > 0 {
                HStack(alignment: .top, spacing: Space.m) {
                    MacroColumn(title: "Białko", value: total.protein, target: target.protein, color: .seriesProtein, reached: proteinLight)
                    MacroColumn(title: "Węglowodany", value: total.carbs, target: target.carbs, color: .seriesCarbs)
                    MacroColumn(title: "Tłuszcz", value: total.fat, target: target.fat, color: .seriesFat)
                }
            } else {
                MacroShareBar(macros: sum)
            }
            if !meals.isEmpty { Text(fiberText(sum.fiber)).font(.footnote).foregroundStyle(Color.forgeSecondary) }
            if let note = gapNote { Label(note, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.forgeWarning) }
        }
        .forgeCard()
        .touch(.success, trigger: saved)
        .onChange(of: sum) { old, new in
            change += 1
            if new.kcal > old.kcal { saved += 1 }
            let id = change
            guard effects.isOn, new.kcal > old.kcal || new.protein > old.protein else {
                held = nil
                return
            }
            let before = held ?? old
            held = before
            Task {
                try? await Task.sleep(for: .seconds(0.5))
                // A later meal shows the sums of both.
                guard change == id else { return }
                withAnimation(Motion.move) { held = nil }
                light += 1
                if target.protein > 0, before.protein < target.protein, new.protein >= target.protein {
                    if effects.celebrates { proteinLight += 1 }
                    Haptics.goal()
                }
                // Close to the goal is good, far over it is nothing to celebrate.
                if effects.celebrates, target.kcal > 0, before.kcal < target.kcal * 0.95, new.kcal >= target.kcal * 0.95, new.kcal <= target.kcal * 1.05 { kcalLight += 1 }
            }
        }

        adding
        .alert("Zapisz jako zestaw", isPresented: Binding(get: { saving != nil }, set: { if !$0 { saving = nil } }), presenting: saving) { meal in
            TextField("Nazwa", text: $setName)
            Button("Zapisz") {
                let name = setName.trimmingCharacters(in: .whitespaces)
                settings.update { FoodSet.add(NutritionStore.set(from: meal, name: name.isEmpty ? meal.name : name), to: &$0.foodSets) }
            }
            Button("Anuluj", role: .cancel) {}
        } message: { _ in Text("Potem dodasz to wszystko jednym dotknięciem. Zestaw o tej samej nazwie zostanie zastąpiony.") }
        .sheet(item: $editing) { EntryEditor(entry: $0, onDeleted: onDeleted) }
        .sheet(item: $copying) { source in
            CopySheet(source: source) { target in onCopied(store.copy(source.meals, to: target), DayKey.key(for: target)) }
        }
        if meals.isEmpty { EmptyCard(icon: "fork.knife", title: "Nic tu jeszcze nie ma", message: "Dodaj jedzenie, a FORGE policzy kalorie i makro.")
            if let earlier = previousDay {
                Button { onCopied(store.copy(earlier.meals, to: day), dayKey) } label: { Label("Skopiuj dzień \(earlier.day.formatted(.dateTime.day().month()))", systemImage: "doc.on.doc") }.buttonStyle(.forgeSecondary)
            }
        }
        ForEach(meals) { meal in
            VStack(alignment: .leading, spacing: Space.m) {
                HStack(spacing: 0) {
                    SectionTitle(title: meal.name, detail: "\(Int(meal.total.kcal.rounded())) kcal")
                    Button {
                        setName = FoodSet.suggestedName(for: meal.name)
                        saving = meal
                    } label: { Image(systemName: "bookmark").font(.subheadline).frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).foregroundStyle(Color.forgeSecondary).accessibilityLabel("Zapisz \(meal.name) jako zestaw")
                    Button { copying = CopySource(title: meal.name, meals: [meal]) } label: { Image(systemName: "doc.on.doc").font(.subheadline).frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).foregroundStyle(Color.forgeSecondary).accessibilityLabel("Kopiuj posiłek \(meal.name)")
                }
                ForEach(meal.orderedEntries) { entry in
                    Button { editing = entry } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.name).multilineTextAlignment(.leading)
                                Text("\(entry.amount > 0 ? "\(NumberText.short(entry.amount)) \(entry.unit) · " : "")białko \(entry.unknown.contains(.protein) ? "nieznane" : "\(NumberText.short(entry.protein)) g")")
                                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
                            }
                            Spacer()
                            Text("\(Int(entry.kcal.rounded())) kcal").monospacedDigit().foregroundStyle(Color.forgeSecondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .forgeCard()
        }
        if !meals.isEmpty {
            Button { copying = CopySource(title: "Cały dzień", meals: meals) } label: { Label("Kopiuj cały dzień", systemImage: "doc.on.doc") }.buttonStyle(.forgeSecondary)
        }
    }

    private var day: Date { DayKey.date(from: dayKey) ?? .now }
    private var store: NutritionStore { NutritionStore(context: context) }
    /// The last day with food before this one, at most a week back.
    private var previousDay: (day: Date, meals: [Meal])? {
        for back in 1...7 {
            guard let earlier = Calendar.current.date(byAdding: .day, value: -back, to: day) else { continue }
            let found = store.meals(on: earlier).filter { !$0.orderedEntries.isEmpty }
            if !found.isEmpty { return (earlier, found) }
        }
        return nil
    }

    private func fiberText(_ total: Double) -> String {
        let gaps = meals.map { $0.gaps(.fiber) }.reduce(0, +), all = meals.map { $0.entries?.count ?? 0 }.reduce(0, +)
        if gaps == all { return "Błonnik: brak danych" }
        return "Błonnik: \(gaps > 0 ? "co najmniej " : "")\(NumberText.short(total)) g"
    }

    /// Says that a total is too low, because some food has no value for it.
    private var gapNote: String? {
        let missing = [Nutrient.kcal, .protein, .carbs, .fat].filter { n in meals.contains { $0.gaps(n) > 0 } }
        guard !missing.isEmpty else { return nil }
        let count = meals.flatMap { $0.entries ?? [] }.count { !$0.unknown.isDisjoint(with: missing) }
        return "Suma jest niepełna: \(Plural.text(count, "wpis", "wpisy", "wpisów")) bez danych (\(missing.map(\.title).joined(separator: ", ")))."
    }

    /// What is still missing today.
    private func left(_ total: Macros, _ target: Macros) -> some View {
        let kcal = target.kcal - total.kcal
        return VStack(alignment: .leading, spacing: Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(kcal >= 0 ? "Zostało" : "Ponad cel o").font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                Measure(value: "\(Int(abs(kcal).rounded()))", unit: "kcal", font: .forgeNumber, number: abs(kcal))
            }
            if target.protein > 0 {
                let protein = target.protein - total.protein
                VStack(alignment: .leading, spacing: 2) {
                    Text("Białko").font(.forgeLabel).foregroundStyle(Color.forgeSecondary)
                    if protein > 0 {
                        Text("brakuje \(Int(protein.rounded(.up))) g").font(.subheadline.weight(.semibold)).monospacedDigit().contentTransition(.numericText(value: protein))
                    } else {
                        Label("cel osiągnięty", systemImage: "checkmark").font(.subheadline.weight(.semibold)).foregroundStyle(Color.forgeAccentText).lightPop(proteinLight, scale: 1.1, delay: 0.5, anchor: .leading)
                    }
                }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct CopySource: Identifiable {
    let id = UUID()
    let title: String
    let meals: [Meal]
}

private struct CopySheet: View {
    let source: CopySource
    let onCopy: (Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var target = Date.now
    var body: some View {
        NavigationStack {
            ForgeForm {
                Section { DatePicker("Na dzień", selection: $target, in: ...Date.now, displayedComponents: .date) } footer: {
                    Text("Wpisy dojdą do posiłków o tych samych nazwach. To, co już tam jest, zostanie.")
                }
                Button("Kopiuj") {
                    onCopy(target)
                    dismiss()
                }
                .buttonStyle(.forgePrimary).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            .forgeScreen()
            .navigationTitle("Kopiuj: \(source.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } } }
        }
        .tint(Color.forgeAccentText)
        .presentationDetents([.medium])
    }
}

private struct WeekCaloriesCard: View {
    @Query private var meals: [Meal]
    @Query private var profiles: [UserProfile]
    init() {
        let start = DayKey.key(for: TimeRange.week.start(from: .now) ?? .now)
        _meals = Query(filter: #Predicate { $0.dayKey >= start })
    }
    var body: some View {
        if !meals.isEmpty {
            let calendar = Calendar.current
            let bars = (0..<7).reversed().compactMap { back -> BarSeriesChart.Bar? in
                guard let day = calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: .now)) else { return nil }
                let key = DayKey.key(for: day)
                return .init(date: day, value: meals.filter { $0.dayKey == key }.map(\.total.kcal).reduce(0, +))
            }
            let goal = profiles.first?.targetKcal ?? 0
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: "Ostatnie 7 dni", detail: "kcal")
                BarSeriesChart(bars: bars, unit: .day, goal: goal > 0 ? goal : nil) { "\(Int($0)) kcal" }
            }
            .forgeCard()
        }
    }
}

private struct EntryEditor: View {
    let entry: FoodEntry
    let onDeleted: (NutritionStore.DeletedEntry) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var amount = 0.0
    // For entries without an amount: the values themselves.
    @State private var name = ""
    @State private var macros = Macros()
    @State private var unknown = Set<Nutrient>()
    var body: some View {
        NavigationStack {
            ForgeForm {
                if entry.amount > 0 {
                    NumberRow(label: "Ilość", unit: entry.unit, value: amount, maximum: 5000) { amount = $0 }
                    LabeledContent("Kalorie", value: text(.kcal, shown.kcal))
                    LabeledContent("Białko", value: text(.protein, shown.protein))
                    LabeledContent("Węglowodany", value: text(.carbs, shown.carbs))
                    LabeledContent("Tłuszcz", value: text(.fat, shown.fat))
                    LabeledContent("Błonnik", value: text(.fiber, shown.fiber))
                } else {
                    TextField("Nazwa", text: $name)
                    MacroSection(title: "Wartości całej porcji", macros: $macros, unknown: $unknown, limitsToWeight: false)
                }
                Button("Usuń wpis", role: .destructive) {
                    dismiss()
                    if let deleted = NutritionStore(context: context).delete(entry) { onDeleted(deleted) }
                }.foregroundStyle(Color.forgeDanger)
            }
            .forgeScreen()
            .navigationTitle(entry.name)
            .keyboardDoneButton()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zapisz") {
                        let store = NutritionStore(context: context)
                        if entry.amount > 0 { store.change(entry, amount: amount) } else {
                            let (values, gaps) = EnteredMacros.completed(macros, unknown: unknown)
                            store.change(entry, name: name.trimmingCharacters(in: .whitespaces), macros: values, unknown: gaps)
                        }
                        dismiss()
                    }
                    .disabled(entry.amount > 0 ? amount <= 0 : name.trimmingCharacters(in: .whitespaces).isEmpty || !EnteredMacros.isEnough(macros, unknown: unknown))
                }
            }
            .onAppear {
                amount = entry.amount
                (name, macros, unknown) = (entry.name, entry.macros, entry.unknown)
            }
        }
        .tint(Color.forgeAccentText)
        .presentationDetents(entry.amount > 0 ? [.medium] : [.large])
    }
    private func text(_ nutrient: Nutrient, _ value: Double) -> String {
        entry.unknown.contains(nutrient) ? "brak danych" : nutrient == .kcal ? "\(Int(value.rounded())) kcal" : "\(NumberText.short(value)) g"
    }
    private var shown: Macros { entry.amount > 0 && amount > 0 ? entry.macros.scaled(toAmount: 100 * amount / entry.amount) : entry.macros }
}
