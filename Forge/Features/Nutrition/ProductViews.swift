import SwiftUI
import SwiftData
import ForgeCore

/// How much was eaten, for a saved product or one that was just found online.
struct AmountView: View {
    private let name: String
    private let brand: String
    private let per100: Macros
    private let unknown: Set<Nutrient>
    private let unit: String
    private let serving: Double?
    private let isFromWeb: Bool
    private let onEdit: () -> Void
    private let servingName: String
    /// The second value says whether another product follows.
    private let onLog: (Double, Bool) -> Void
    @State private var amount: Double

    init(product: FoodProduct, onEdit: @escaping () -> Void, onLog: @escaping (Double, Bool) -> Void) {
        name = product.name
        brand = product.brand
        per100 = product.per100
        unknown = product.unknown
        unit = product.unit
        serving = product.serving > 0 ? product.serving : nil
        servingName = product.servingTitle
        isFromWeb = product.sourceRaw == NutritionStore.webSource
        self.onEdit = onEdit
        self.onLog = onLog
        _amount = State(initialValue: product.lastAmount)
    }

    init(remote: RemoteProduct, onEdit: @escaping () -> Void, onLog: @escaping (Double, Bool) -> Void) {
        name = remote.name
        brand = remote.brand
        per100 = remote.per100
        unknown = Set(remote.missing)
        unit = remote.isLiquid ? "ml" : "g"
        serving = remote.serving
        servingName = "porcja"
        isFromWeb = true
        self.onEdit = onEdit
        self.onLog = onLog
        _amount = State(initialValue: remote.serving ?? 100)
    }

    var body: some View {
        let macros = per100.scaled(toAmount: amount)
        ForgeForm {
            Section {
                Text(name).font(.title3.bold())
                if !brand.isEmpty { Text(brand).foregroundStyle(Color.forgeSecondary) }
            }
            Section {
                NumberRow(label: "Ilość", unit: unit, value: amount, maximum: 5000) { amount = $0 }
                if let serving {
                    Stepper(value: Binding(get: { amount / serving }, set: { amount = max(0, $0) * serving }), in: 0...50, step: 0.5) {
                        Text("\(NumberText.short(amount / serving, decimals: 2)) × \(servingName) (\(NumberText.short(serving)) \(unit))")
                    }
                    if servingName == "porcja" { Button("Jedna porcja: \(NumberText.short(serving)) \(unit)") { amount = serving } }
                }
            }
            Section {
                row("Kalorie", .kcal, macros.kcal, per100.kcal, "kcal", decimals: 0)
                row("Białko", .protein, macros.protein, per100.protein, "g")
                row("Węglowodany", .carbs, macros.carbs, per100.carbs, "g")
                row("Tłuszcz", .fat, macros.fat, per100.fat, "g")
                row("Błonnik", .fiber, macros.fiber, per100.fiber, "g")
            } header: {
                HStack {
                    Text("W tej porcji")
                    Spacer()
                    Text("w 100 \(unit)")
                }
            } footer: {
                VStack(alignment: .leading, spacing: Space.xs) {
                    if unknown.isDisjoint(with: Nutrient.main), per100.looksInconsistent { Text("Kalorie nie zgadzają się z makro. Porównaj wartości z etykietą. Różnicę mogą też dawać błonnik, alkohol i słodziki.").foregroundStyle(Color.forgeWarning) }
                    if isFromWeb { Text("Dane z Open Food Facts, wpisane przez wolontariuszy.") }
                }
            }
            // Before the correction, so that the main button is on the screen without scrolling.
            VStack(spacing: Space.m) {
                Button("Dodaj") { onLog(amount, false) }.buttonStyle(.forgePrimary).accessibilityIdentifier("logProduct")
                Button("Dodaj i wybierz następny") { onLog(amount, true) }.buttonStyle(.forgeSecondary).accessibilityIdentifier("logAndNext")
            }
            .disabled(amount <= 0)
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            Button("Popraw wartości", action: onEdit)
        }
        .forgeScreen()
        .navigationTitle("Ilość")
        .navigationBarTitleDisplayMode(.inline)
        .keyboardDoneButton()
    }

    private func row(_ title: String, _ nutrient: Nutrient, _ value: Double, _ base: Double, _ unit: String, decimals: Int = 1) -> some View {
        HStack {
            Text(title)
            Spacer()
            if unknown.contains(nutrient) {
                Text("brak danych").foregroundStyle(Color.forgeSecondary)
            } else {
                Text("\(NumberText.short(value, decimals: decimals)) \(unit)").fontWeight(.semibold).monospacedDigit()
                Text(NumberText.short(base, decimals: decimals)).monospacedDigit().foregroundStyle(Color.forgeSecondary).frame(minWidth: 56, alignment: .trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Creates a product, corrects a saved one or completes one from the web.
struct ProductEditor: View {
    enum Seed {
        case new(barcode: String?), edit(FoodProduct), remote(RemoteProduct)
    }
    let seed: Seed
    let onSave: (FoodProduct) -> Void
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var brand = ""
    @State private var isLiquid = false
    @State private var macros = Macros()
    @State private var unknown = Set(Nutrient.allCases)
    @State private var barcode = ""
    @State private var serving = 0.0
    @State private var servingName = ""
    @State private var isLoaded = false

    private var hasBadBarcode: Bool { !barcode.isEmpty && Barcode.normalized(barcode) == nil }
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !hasBadBarcode
            && EnteredMacros.isEnough(macros, unknown: unknown) && macros.protein + macros.carbs + macros.fat <= 101
    }

    var body: some View {
        ForgeForm {
            if case .remote(let remote) = seed, remote.needsReview {
                Section { Label(note(for: remote), systemImage: "exclamationmark.triangle").foregroundStyle(Color.forgeWarning) }
            }
            Section {
                TextField("Nazwa", text: $name)
                TextField("Marka (opcjonalnie)", text: $brand)
                Toggle("Napój, podaję w ml", isOn: $isLiquid)
            }
            MacroSection(title: "Wartości w 100 \(isLiquid ? "ml" : "g")", macros: $macros, unknown: $unknown, limitsToWeight: true)
            Section {
                NumberRow(label: "Jedna porcja", unit: isLiquid ? "ml" : "g", value: serving, maximum: 5000) { serving = $0 }
                TextField("Nazwa porcji, na przykład kromka", text: $servingName)
            } header: { Text("Porcja (opcjonalnie)") } footer: { Text("Z porcją wpiszesz ilość w sztukach.") }
            Section {
                TextField("Kod kreskowy (opcjonalnie)", text: $barcode).keyboardType(.numberPad)
            } footer: {
                if hasBadBarcode { Text("Ten kod jest niepełny albo ma literówkę.").foregroundStyle(Color.forgeDanger) } else {
                    Text("Z kodem znajdziesz ten produkt skanerem, także bez internetu.")
                }
            }
        }
        .forgeScreen()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .keyboardDoneButton()
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Zapisz", action: save).disabled(!canSave) } }
        .onAppear(perform: load)
    }

    private var title: String {
        switch seed {
        case .new: "Nowy produkt"
        case .edit: "Edytuj produkt"
        case .remote: "Sprawdź produkt"
        }
    }

    private func note(for remote: RemoteProduct) -> String {
        if remote.isImpossible { return "Wartości w Open Food Facts są błędne. Przepisz je z etykiety." }
        if remote.missingFromLabel.isEmpty { return "Open Food Facts nie zna nazwy tego produktu. Uzupełnij ją." }
        return "W Open Food Facts brakuje: \(remote.missingFromLabel.map(\.title).joined(separator: ", ")). Uzupełnij z etykiety."
    }

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        switch seed {
        case .new(let code): barcode = code ?? ""
        case .edit(let product):
            (name, brand, isLiquid, macros, barcode) = (product.name, product.brand, product.isLiquid, product.per100, product.barcode ?? "")
            unknown = product.unknown
            (serving, servingName) = (product.serving, product.servingName)
        case .remote(let remote):
            (name, brand, isLiquid, macros, barcode) = (remote.name, remote.brand, remote.isLiquid, remote.per100, remote.barcode)
            unknown = Set(remote.missing)
            serving = remote.serving ?? 0
        }
    }

    private func save() {
        let code = Barcode.normalized(barcode)
        // One product per barcode: a second one with the same code updates the first.
        let sameCode = code.flatMap { NutritionStore(context: context).product(barcode: $0) }
        let target: FoodProduct
        if case .edit(let product) = seed {
            target = product
            if let sameCode, sameCode.id != product.id { sameCode.barcode = nil }
        } else if let sameCode {
            target = sameCode
        } else {
            target = FoodProduct(name: name, per100: macros)
            context.insert(target)
            if case .remote(let remote) = seed {
                target.sourceRaw = NutritionStore.webSource
                target.lastAmount = remote.serving ?? 100
            }
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.brand = brand.trimmingCharacters(in: .whitespaces)
        target.isLiquid = isLiquid
        (target.per100, target.unknown) = EnteredMacros.completed(macros, unknown: unknown)
        target.barcode = code
        target.serving = serving
        target.servingName = servingName.trimmingCharacters(in: .whitespaces)
        context.commit()
        onSave(target)
    }
}
