import SwiftUI
import SwiftData
import ForgeCore

/// Logs a saved product, finds one online, scans a barcode, creates a new product or adds a quick entry.
/// Everything except the online search works offline.
struct AddFoodView: View {
    let day: Date
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.foodCatalog) private var catalog
    @Environment(AppSettings.self) private var settings
    @Query(sort: \FoodProduct.lastUsedAt, order: .reverse) private var products: [FoodProduct]
    @State private var mealName = ""
    @State private var search = ""
    @State private var route: FoodRoute?
    @State private var online = FoodSearch()
    @State private var deleted: NutritionStore.DeletedProduct?
    /// Logged since this sheet was opened.
    @State private var added: [String] = []

    private var query: String { search.trimmingCharacters(in: .whitespaces) }
    private var results: [FoodProduct] {
        products.filter { query.isEmpty || $0.name.localizedStandardContains(query) || $0.brand.localizedStandardContains(query) }
            .sorted { ($0.isFavorite ? 0 : 1) < ($1.isFavorite ? 0 : 1) }
    }
    private var store: NutritionStore { NutritionStore(context: context) }

    var body: some View {
        NavigationStack {
            List {
                if !added.isEmpty {
                    Section { Label("Dodano: \(added.joined(separator: ", "))", systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(Color.forgeAccentText) }
                }
                if let deleted {
                    Section {
                        HStack {
                            Text("Usunięto \(deleted.name)").font(.subheadline)
                            Spacer()
                            Button("Cofnij") {
                                store.restore(deleted)
                                self.deleted = nil
                            }.fontWeight(.semibold)
                        }
                    }
                }
                if query.isEmpty {
                    Section {
                        Picker("Posiłek", selection: $mealName) { ForEach(settings.values.mealNames, id: \.self) { Text($0).tag($0) } }
                    }
                    Section {
                        Button { route = .scan } label: { Label("Skanuj kod kreskowy", systemImage: "barcode.viewfinder") }
                        Button { route = .new(barcode: nil) } label: { Label("Nowy produkt", systemImage: "plus") }
                        Button { route = .quick } label: { Label("Szybki wpis samych wartości", systemImage: "bolt") }
                    }
                }
                if query.isEmpty, !settings.values.foodSets.isEmpty {
                    Section("Zestawy") {
                        ForEach(settings.values.foodSets) { set in
                            Button {
                                _ = store.log(set, in: mealName, on: day, order: settings.values.mealNames.firstIndex(of: mealName) ?? 99)
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(set.name)
                                        Text("\(Int(set.total.kcal.rounded())) kcal, \(Plural.text(set.items.count, "produkt", "produkty", "produktów"))").font(.footnote).foregroundStyle(Color.forgeSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundStyle(Color.forgeAccentText)
                                }
                                .foregroundStyle(Color.forgeText).contentShape(Rectangle())
                            }
                        }
                        .onDelete { offsets in settings.update { $0.foodSets.remove(atOffsets: offsets) } }
                    }
                }
                Section("Twoje produkty") {
                    if results.isEmpty {
                        Text(products.isEmpty ? "Zapisane produkty pojawią się tutaj, więc wpiszesz je tylko raz." : "Brak wyników.").foregroundStyle(Color.forgeSecondary)
                    }
                    ForEach(results) { product in
                        Button { route = .amount(product) } label: {
                            ProductRow(name: product.name, brand: product.brand, per100: product.per100, unknown: product.unknown, unit: product.unit, isFavorite: product.isFavorite)
                        }
                        .swipeActions {
                            Button("Usuń", role: .destructive) { deleted = store.delete(product) }
                            Button("Edytuj") { route = .edit(product) }
                        }
                        .swipeActions(edge: .leading) {
                            Button(product.isFavorite ? "Zwykły" : "Ulubiony") {
                                product.isFavorite.toggle()
                                context.commit()
                            }.tint(.seriesProtein)
                        }
                    }
                }
                if query.count >= 2 { onlineSection }
            }
            .listRowBackground(Color.forgeCard)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Nazwa produktu")
            .onSubmit(of: .search, find)
            .forgeScreen()
            .navigationTitle("Dodaj jedzenie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(added.isEmpty ? "Zamknij" : "Gotowe") { dismiss() } } }
            .navigationDestination(item: $route) { destination($0) }
            .onAppear { if mealName.isEmpty { mealName = suggestedMeal } }
        }
        .tint(Color.forgeAccentText)
    }

    @ViewBuilder private var onlineSection: some View {
        Section {
            switch online.state(for: query) {
            case .idle:
                Button(action: find) { Label("Szukaj „\(query)” w Open Food Facts", systemImage: "globe") }.accessibilityIdentifier("searchOnline")
            case .loading:
                HStack(spacing: Space.m) {
                    ProgressView()
                    Text("Szukam…").foregroundStyle(Color.forgeSecondary)
                }
            case .failed(let message):
                Text(message).foregroundStyle(Color.forgeSecondary)
                Button("Spróbuj ponownie", action: find)
            case .found(let found):
                if found.isEmpty {
                    Text("Open Food Facts nie ma takiego produktu.").foregroundStyle(Color.forgeSecondary)
                    Button { route = .new(barcode: nil) } label: { Label("Dodaj go ręcznie", systemImage: "plus") }
                }
                ForEach(found) { product in
                    Button { route = .picked(product, store: store) } label: {
                        ProductRow(name: product.name, brand: product.brand, per100: product.per100, unknown: Set(product.missing), unit: product.isLiquid ? "ml" : "g", needsReview: product.needsReview)
                    }
                }
            }
        } header: { Text("Open Food Facts") } footer: {
            if case .found(let found) = online.state(for: query), !found.isEmpty { Text("Wartości wpisują wolontariusze. Porównaj je z etykietą.") }
        }
    }

    @ViewBuilder private func destination(_ route: FoodRoute) -> some View {
        switch route {
        case .amount(let product):
            AmountView(product: product, onEdit: { self.route = .edit(product) }) { log(product, $0, $1) }
        case .remote(let remote):
            AmountView(remote: remote, onEdit: { self.route = .review(remote) }) { log(store.save(remote), $0, $1) }
        case .new(let barcode): ProductEditor(seed: .new(barcode: barcode)) { self.route = .amount($0) }
        case .review(let remote): ProductEditor(seed: .remote(remote)) { self.route = .amount($0) }
        case .edit(let product): ProductEditor(seed: .edit(product)) { _ in self.route = nil }
        case .scan: BarcodeView { self.route = $0 }
        case .quick:
            QuickEntryView { name, macros, unknown in
                store.logQuick(name: name, macros: macros, unknown: unknown, in: meal())
                dismiss()
            }
        }
    }

    private func find() {
        hideKeyboard()
        online.run(query, in: catalog)
    }

    private func log(_ product: FoodProduct, _ amount: Double, _ goesOn: Bool) {
        store.log(product, amount: amount, in: meal())
        guard goesOn else { return dismiss() }
        added.append(product.name)
        search = ""
        route = nil
    }

    private func meal() -> Meal {
        store.meal(named: mealName, order: settings.values.mealNames.firstIndex(of: mealName) ?? 99, on: day)
    }

    private var suggestedMeal: String {
        MealSuggestion.name(from: settings.values.mealNames, hour: Calendar.current.component(.hour, from: .now)) ?? "Posiłek"
    }
}

/// Where the user goes from the list of products.
enum FoodRoute: Identifiable, Hashable {
    case amount(FoodProduct), remote(RemoteProduct), new(barcode: String?), review(RemoteProduct), edit(FoodProduct), quick, scan
    var id: Self { self }

    /// A product from the web: the copy on the phone if there is one, a review if values are missing or impossible.
    @MainActor static func picked(_ remote: RemoteProduct, store: NutritionStore) -> FoodRoute {
        if let saved = store.product(barcode: remote.barcode) { return .amount(saved) }
        return remote.needsReview ? .review(remote) : .remote(remote)
    }
}

private struct ProductRow: View {
    let name: String
    let brand: String
    let per100: Macros
    let unknown: Set<Nutrient>
    let unit: String
    var isFavorite = false
    var needsReview = false
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).multilineTextAlignment(.leading)
                if !brand.isEmpty { Text(brand).font(.footnote).foregroundStyle(Color.forgeSecondary) }
                Text(needsReview ? "Niepełne wartości, uzupełnij z etykiety" : "\(Int(per100.kcal.rounded())) kcal, białko \(unknown.contains(.protein) ? "nieznane" : "\(NumberText.short(per100.protein)) g") / 100 \(unit)")
                    .font(.footnote).foregroundStyle(needsReview ? Color.forgeWarning : Color.forgeSecondary)
            }
            Spacer()
            if isFavorite { Image(systemName: "star.fill").foregroundStyle(Color.forgeAccentText).accessibilityLabel("Ulubiony") }
        }
        .foregroundStyle(Color.forgeText)
        .contentShape(Rectangle())
    }
}

private struct QuickEntryView: View {
    let onLog: (String, Macros, Set<Nutrient>) -> Void
    @State private var name = ""
    @State private var macros = Macros()
    @State private var unknown = Set(Nutrient.allCases)
    var body: some View {
        ForgeForm {
            TextField("Nazwa (opcjonalnie)", text: $name)
            MacroSection(title: "Wartości całej porcji", macros: $macros, unknown: $unknown, limitsToWeight: false)
            Button("Dodaj") {
                let (values, gaps) = EnteredMacros.completed(macros, unknown: unknown)
                onLog(name.isEmpty ? "Szybki wpis" : name, values, gaps)
            }
            .buttonStyle(.forgePrimary).disabled(!EnteredMacros.isEnough(macros, unknown: unknown))
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        }
        .forgeScreen()
        .navigationTitle("Szybki wpis")
        .keyboardDoneButton()
    }
}

/// Rules for values typed in by hand. An empty field is unknown, a typed 0 is a real zero.
enum EnteredMacros {
    /// Calories are needed, or all three macros to work them out.
    static func isEnough(_ macros: Macros, unknown: Set<Nutrient>) -> Bool {
        !unknown.contains(.kcal) || (unknown.isDisjoint(with: [.protein, .carbs, .fat]) && macros.energyFromMacros > 0)
    }
    static func completed(_ macros: Macros, unknown: Set<Nutrient>) -> (Macros, Set<Nutrient>) {
        guard unknown.contains(.kcal), unknown.isDisjoint(with: [.protein, .carbs, .fat]) else { return (macros, unknown) }
        var out = macros
        out.kcal = macros.energyFromMacros.rounded()
        return (out, unknown.subtracting([.kcal]))
    }
}

struct MacroSection: View {
    let title: String
    @Binding var macros: Macros
    @Binding var unknown: Set<Nutrient>
    let limitsToWeight: Bool
    var body: some View {
        Section {
            row("Kalorie", "kcal", .kcal, \.kcal)
            row("Białko", "g", .protein, \.protein)
            row("Węglowodany", "g", .carbs, \.carbs)
            row("Tłuszcz", "g", .fat, \.fat)
            row("Błonnik", "g", .fiber, \.fiber)
        } header: { Text(title) } footer: {
            if limitsToWeight, macros.protein + macros.carbs + macros.fat > 101 {
                Text("Suma białka, węglowodanów i tłuszczu nie może przekraczać 100 g.").foregroundStyle(Color.forgeDanger)
            } else if unknown.isDisjoint(with: Nutrient.main), macros.looksInconsistent {
                Text("Z makro wychodzi około \(Int(macros.energyFromMacros)) kcal. Sprawdź, czy wartości są dobrze przepisane. Różnicę mogą też dawać błonnik, alkohol i słodziki.").foregroundStyle(Color.forgeWarning)
            } else {
                Text("Puste pole znaczy „nie wiem”. Jeśli czegoś nie ma, wpisz 0.")
            }
        }
    }

    private func row(_ label: String, _ unit: String, _ nutrient: Nutrient, _ path: WritableKeyPath<Macros, Double>) -> some View {
        NumberRow(label: label, unit: unit, value: macros[keyPath: path], isEmpty: unknown.contains(nutrient), onClear: {
            macros[keyPath: path] = 0
            unknown.insert(nutrient)
        }) {
            macros[keyPath: path] = $0
            unknown.remove(nutrient)
        }
    }
}

extension Nutrient {
    static let main: Set<Nutrient> = [.kcal, .protein, .carbs, .fat]
}
