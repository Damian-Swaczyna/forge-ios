import SwiftUI
import SwiftData
import ForgeCore

/// Logs a saved product, creates a new one or adds a quick entry. Works fully offline.
struct AddFoodView: View {
    let day: Date
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Query(sort: \FoodProduct.lastUsedAt, order: .reverse) private var products: [FoodProduct]
    @State private var mealName = ""
    @State private var search = ""
    @State private var route: Route?

    private enum Route: Identifiable, Hashable {
        case amount(FoodProduct), new, edit(FoodProduct), quick
        var id: Self { self }
    }

    private var results: [FoodProduct] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return products.filter { query.isEmpty || $0.name.localizedStandardContains(query) || $0.brand.localizedStandardContains(query) }
            .sorted { ($0.isFavorite ? 0 : 1) < ($1.isFavorite ? 0 : 1) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Posiłek", selection: $mealName) { ForEach(settings.values.mealNames, id: \.self) { Text($0).tag($0) } }
                }
                Section {
                    Button { route = .new } label: { Label("Nowy produkt", systemImage: "plus") }
                    Button { route = .quick } label: { Label("Szybki wpis samych wartości", systemImage: "bolt") }
                }
                Section("Twoje produkty") {
                    if results.isEmpty {
                        Text(products.isEmpty ? "Zapisane produkty pojawią się tutaj, więc wpiszesz je tylko raz." : "Brak wyników.").foregroundStyle(Color.forgeSecondary)
                    }
                    ForEach(results) { product in
                        Button { route = .amount(product) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(product.name)
                                    Text("\(Int(product.kcal)) kcal, białko \(NumberText.short(product.protein)) g / 100 \(product.unit)")
                                        .font(.footnote).foregroundStyle(Color.forgeSecondary)
                                }
                                Spacer()
                                if product.isFavorite { Image(systemName: "star.fill").foregroundStyle(Color.forgeAccentText).accessibilityLabel("Ulubiony") }
                            }
                        }
                        .foregroundStyle(Color.forgeText)
                        .swipeActions {
                            Button("Usuń", role: .destructive) { context.delete(product) }
                            Button("Edytuj") { route = .edit(product) }
                        }
                        .swipeActions(edge: .leading) {
                            Button(product.isFavorite ? "Zwykły" : "Ulubiony") { product.isFavorite.toggle() }.tint(.seriesProtein)
                        }
                    }
                }
            }
            .listRowBackground(Color.forgeCard)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Szukaj w swoich produktach")
            .forgeScreen()
            .navigationTitle("Dodaj jedzenie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } } }
            .navigationDestination(item: $route) { route in
                switch route {
                case .amount(let product): AmountView(product: product) { amount in
                        NutritionStore(context: context).log(product, amount: amount, in: meal())
                        dismiss()
                    }
                case .new: ProductEditor(product: nil) { self.route = .amount($0) }
                case .edit(let product): ProductEditor(product: product) { _ in self.route = nil }
                case .quick: QuickEntryView { name, macros in
                        NutritionStore(context: context).logQuick(name: name, macros: macros, in: meal())
                        dismiss()
                    }
                }
            }
            .onAppear { if mealName.isEmpty { mealName = suggestedMeal } }
        }
        .tint(Color.forgeAccentText)
    }

    private func meal() -> Meal {
        NutritionStore(context: context).meal(named: mealName, order: settings.values.mealNames.firstIndex(of: mealName) ?? 99, on: day)
    }

    private var suggestedMeal: String {
        let names = settings.values.mealNames
        let index = switch Calendar.current.component(.hour, from: .now) {
        case ..<10: 0
        case 10..<12: 1
        case 12..<17: 2
        case 17..<21: 3
        default: 4
        }
        return names.indices.contains(index) ? names[index] : names.first ?? "Posiłek"
    }
}

private struct AmountView: View {
    let product: FoodProduct
    let onLog: (Double) -> Void
    @State private var amount = 0.0
    var body: some View {
        let macros = product.per100.scaled(toAmount: amount)
        Form {
            NumberRow(label: "Ilość", unit: product.unit, value: amount, maximum: 5000) { amount = $0 }
            Section("W tej porcji") {
                LabeledContent("Kalorie", value: "\(Int(macros.kcal.rounded())) kcal")
                LabeledContent("Białko", value: "\(NumberText.short(macros.protein)) g")
                LabeledContent("Węglowodany", value: "\(NumberText.short(macros.carbs)) g")
                LabeledContent("Tłuszcz", value: "\(NumberText.short(macros.fat)) g")
            }
            Button("Dodaj") { onLog(amount) }.buttonStyle(.forgePrimary).disabled(amount <= 0)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        }
        .forgeScreen()
        .navigationTitle(product.name)
        .keyboardDoneButton()
        .onAppear { if amount == 0 { amount = product.lastAmount } }
    }
}

private struct ProductEditor: View {
    let product: FoodProduct?
    let onSave: (FoodProduct) -> Void
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var brand = ""
    @State private var isLiquid = false
    @State private var macros = Macros()

    var body: some View {
        Form {
            Section {
                TextField("Nazwa", text: $name)
                TextField("Marka (opcjonalnie)", text: $brand)
                Toggle("Napój, podaję w ml", isOn: $isLiquid)
            }
            MacroSection(title: "Wartości w 100 \(isLiquid ? "ml" : "g")", macros: $macros, limitsToWeight: true)
        }
        .forgeScreen()
        .navigationTitle(product == nil ? "Nowy produkt" : "Edytuj produkt")
        .keyboardDoneButton()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Zapisz") {
                    let target = product ?? FoodProduct(name: name, per100: macros)
                    if product == nil { context.insert(target) }
                    target.name = name.trimmingCharacters(in: .whitespaces)
                    target.brand = brand
                    target.isLiquid = isLiquid
                    target.per100 = macros
                    try? context.save()
                    onSave(target)
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || macros.kcal + macros.energyFromMacros <= 0 || macros.protein + macros.carbs + macros.fat > 101)
            }
        }
        .onAppear {
            guard let product, name.isEmpty else { return }
            name = product.name
            brand = product.brand
            isLiquid = product.isLiquid
            macros = product.per100
        }
    }
}

private struct QuickEntryView: View {
    let onLog: (String, Macros) -> Void
    @State private var name = ""
    @State private var macros = Macros()
    var body: some View {
        Form {
            TextField("Nazwa (opcjonalnie)", text: $name)
            MacroSection(title: "Wartości całej porcji", macros: $macros, limitsToWeight: false)
            Button("Dodaj") { onLog(name.isEmpty ? "Szybki wpis" : name, macros) }.buttonStyle(.forgePrimary).disabled(macros.kcal <= 0)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        }
        .forgeScreen()
        .navigationTitle("Szybki wpis")
        .keyboardDoneButton()
    }
}

private struct MacroSection: View {
    let title: String
    @Binding var macros: Macros
    let limitsToWeight: Bool
    var body: some View {
        Section {
            NumberRow(label: "Kalorie", unit: "kcal", value: macros.kcal) { macros.kcal = $0 }
            NumberRow(label: "Białko", unit: "g", value: macros.protein) { macros.protein = $0 }
            NumberRow(label: "Węglowodany", unit: "g", value: macros.carbs) { macros.carbs = $0 }
            NumberRow(label: "Tłuszcz", unit: "g", value: macros.fat) { macros.fat = $0 }
            NumberRow(label: "Błonnik", unit: "g", value: macros.fiber) { macros.fiber = $0 }
        } header: { Text(title) } footer: {
            if limitsToWeight, macros.protein + macros.carbs + macros.fat > 101 {
                Text("Suma białka, węglowodanów i tłuszczu nie może przekraczać 100 g.").foregroundStyle(Color.forgeDanger)
            } else if macros.looksInconsistent {
                Text("Z makro wychodzi około \(Int(macros.energyFromMacros)) kcal. Sprawdź, czy wartości są dobrze przepisane.").foregroundStyle(Color.seriesFat)
            }
        }
    }
}
