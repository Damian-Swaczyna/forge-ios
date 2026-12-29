import SwiftUI
import SwiftData
import ForgeCore

struct NutritionView: View {
    @State private var day = Calendar.current.startOfDay(for: .now)
    @State private var isAdding = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                HStack {
                    Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Poprzedni dzień")
                    Spacer()
                    Text(Calendar.current.isDateInToday(day) ? "Dzisiaj" : day.formatted(.dateTime.weekday(.wide).day().month())).font(.headline)
                    Spacer()
                    Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                        .disabled(Calendar.current.isDateInToday(day)).opacity(Calendar.current.isDateInToday(day) ? 0.3 : 1).accessibilityLabel("Następny dzień")
                }
                .tint(Color.forgeAccentText)
                DayNutrition(day: day).id(day)
                Button { isAdding = true } label: { Label("Dodaj jedzenie", systemImage: "plus") }.buttonStyle(.forgePrimary)
                WeekCaloriesCard()
                NavigationLink { NutritionHistoryView() } label: { Label("Historia i wykresy", systemImage: "chart.bar.xaxis") }.buttonStyle(.forgeSecondary)
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Dieta")
        .toolbar { Button("Dodaj jedzenie", systemImage: "plus") { isAdding = true }.tint(Color.forgeAccentText) }
        .sheet(isPresented: $isAdding) { AddFoodView(day: day) }
    }

    private func move(_ days: Int) { day = Calendar.current.date(byAdding: .day, value: days, to: day) ?? day }
}

private struct DayNutrition: View {
    @Query private var meals: [Meal]
    @Query private var profiles: [UserProfile]
    @Environment(\.modelContext) private var context
    @State private var editing: FoodEntry?

    init(day: Date) {
        _meals = Query(filter: #Predicate { $0.day == day }, sort: \.order)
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
            if total.fiber > 0 { Text("Błonnik: \(NumberText.short(total.fiber)) g").font(.footnote).foregroundStyle(Color.forgeSecondary) }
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
                                Text("\(entry.amount > 0 ? "\(NumberText.short(entry.amount)) \(entry.unit) · " : "")białko \(NumberText.short(entry.protein)) g")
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
        let start = TimeRange.week.start(from: .now) ?? .now
        _meals = Query(filter: #Predicate { $0.day >= start })
    }
    var body: some View {
        if !meals.isEmpty {
            let calendar = Calendar.current
            let bars = (0..<7).reversed().compactMap { back -> BarSeriesChart.Bar? in
                guard let day = calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: .now)) else { return nil }
                return .init(date: day, value: meals.filter { $0.day == day }.map(\.total.kcal).reduce(0, +))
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
                LabeledContent("Kalorie", value: "\(Int(shown.kcal.rounded())) kcal")
                LabeledContent("Białko", value: "\(NumberText.short(shown.protein)) g")
                LabeledContent("Węglowodany", value: "\(NumberText.short(shown.carbs)) g")
                LabeledContent("Tłuszcz", value: "\(NumberText.short(shown.fat)) g")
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
    private var shown: Macros { entry.amount > 0 && amount > 0 ? entry.macros.scaled(toAmount: 100 * amount / entry.amount) : entry.macros }
}
