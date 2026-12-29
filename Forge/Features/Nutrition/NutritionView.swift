import SwiftUI
import SwiftData
import ForgeCore

struct NutritionView: View {
    @Environment(AppRouter.self) private var router
    @State private var dayKey = DayKey.key(for: .now)
    @State private var isAdding = false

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
                DayNutrition(dayKey: dayKey).id(dayKey)
                Button { isAdding = true } label: { Label("Dodaj jedzenie", systemImage: "plus") }.buttonStyle(.forgePrimary)
                WeekCaloriesCard().id(router.today)
                NavigationLink { NutritionHistoryView() } label: { Label("Historia i wykresy", systemImage: "chart.bar.xaxis") }.buttonStyle(.forgeSecondary)
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Dieta")
        .toolbar { Button("Dodaj jedzenie", systemImage: "plus") { isAdding = true }.tint(Color.forgeAccentText) }
        .sheet(isPresented: $isAdding) { AddFoodView(day: day) }
        .onChange(of: router.today) { old, new in if dayKey == old { dayKey = new } }
    }

    private func move(_ days: Int) { dayKey = DayKey.key(for: Calendar.current.date(byAdding: .day, value: days, to: day) ?? day) }
}

private struct DayNutrition: View {
    @Query private var meals: [Meal]
    @Query private var profiles: [UserProfile]
    @Environment(\.modelContext) private var context
    @State private var editing: FoodEntry?

    init(dayKey: Int) {
        _meals = Query(filter: #Predicate { $0.dayKey == dayKey }, sort: \.order)
    }

    var body: some View {
        let total = meals.map(\.total).reduce(Macros(), +)
        let target = profiles.first?.targets ?? Macros()
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Int(total.kcal.rounded()))").font(.forgeHero).monospacedDigit()
                Text(target.kcal > 0 ? "/ \(Int(target.kcal)) kcal" : "kcal").foregroundStyle(Color.forgeSecondary)
                Spacer()
                if target.kcal > 0 {
                    let left = target.kcal - total.kcal
                    Text(left >= 0 ? "zostało \(Int(left.rounded()))" : "ponad cel o \(Int((-left).rounded()))").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
            }
            if target.kcal > 0 { ProgressBar(value: total.kcal / target.kcal) } else {
                NavigationLink("Ustaw cele kalorii i białka") { ProfileEditor() }.tint(Color.forgeAccentText)
            }
            HStack(alignment: .top, spacing: Space.m) {
                macro("Białko", total.protein, target.protein, .seriesProtein)
                macro("Węglowodany", total.carbs, target.carbs, .seriesCarbs)
                macro("Tłuszcz", total.fat, target.fat, .seriesFat)
            }
            MacroShareBar(macros: total)
            if !meals.isEmpty { Text(fiberText(total.fiber)).font(.footnote).foregroundStyle(Color.forgeSecondary) }
            if let note = gapNote { Label(note, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.seriesFat) }
        }
        .forgeCard()

        if meals.isEmpty { EmptyCard(icon: "fork.knife", title: "Nic tu jeszcze nie ma", message: "Dodaj jedzenie, a FORGE policzy kalorie i makro.") }
        ForEach(meals) { meal in
            VStack(alignment: .leading, spacing: Space.m) {
                SectionTitle(title: meal.name, detail: "\(Int(meal.total.kcal.rounded())) kcal")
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
        .sheet(item: $editing) { EntryEditor(entry: $0) }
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

    private func macro(_ title: String, _ value: Double, _ target: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(Color.forgeSecondary).lineLimit(1).minimumScaleFactor(0.7)
            Text("\(Int(value.rounded())) g").font(.headline).monospacedDigit()
            ProgressBar(value: target > 0 ? value / target : 0, color: color)
            if target > 0 {
                Text(value < target ? "zostało \(Int((target - value).rounded())) g" : "cel osiągnięty").font(.caption2).foregroundStyle(Color.forgeSecondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var amount = 0.0
    var body: some View {
        NavigationStack {
            Form {
                if entry.amount > 0 {
                    NumberRow(label: "Ilość", unit: entry.unit, value: amount, maximum: 5000) { amount = $0 }
                }
                LabeledContent("Kalorie", value: text(.kcal, shown.kcal))
                LabeledContent("Białko", value: text(.protein, shown.protein))
                LabeledContent("Węglowodany", value: text(.carbs, shown.carbs))
                LabeledContent("Tłuszcz", value: text(.fat, shown.fat))
                LabeledContent("Błonnik", value: text(.fiber, shown.fiber))
                Button("Usuń wpis", role: .destructive) {
                    dismiss()
                    NutritionStore(context: context).delete(entry)
                }
            }
            .forgeScreen()
            .navigationTitle(entry.name)
            .keyboardDoneButton()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zapisz") {
                        NutritionStore(context: context).change(entry, amount: amount)
                        dismiss()
                    }
                    .disabled(entry.amount <= 0 || amount <= 0)
                }
            }
            .onAppear { amount = entry.amount }
        }
        .tint(Color.forgeAccentText)
        .presentationDetents([.medium])
    }
    private func text(_ nutrient: Nutrient, _ value: Double) -> String {
        entry.unknown.contains(nutrient) ? "brak danych" : nutrient == .kcal ? "\(Int(value.rounded())) kcal" : "\(NumberText.short(value)) g"
    }
    private var shown: Macros { entry.amount > 0 && amount > 0 ? entry.macros.scaled(toAmount: 100 * amount / entry.amount) : entry.macros }
}
