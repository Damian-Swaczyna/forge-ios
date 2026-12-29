import Foundation
import Testing
@testable import ForgeCore

@Suite struct FoodTests {
    private func json(_ text: String) -> Data { Data(text.utf8) }

    @Test func barcodes() {
        #expect(Barcode.normalized("3017620422003") == "3017620422003")
        #expect(Barcode.normalized("301 7620-422003") == "3017620422003")
        #expect(Barcode.normalized("3017620422004") == nil)
        #expect(Barcode.normalized("96385074") == "96385074")
        #expect(Barcode.normalized("036000291452") == "0036000291452")
        #expect(Barcode.normalized("04252614") == "0042100005264")
        for bad in ["", "123", "abc", "0000000000000", "٣٠١٧٦٢٠٤٢٢٠٠٣"] { #expect(Barcode.normalized(bad) == nil) }
    }

    @Test func aCompleteProduct() throws {
        let data = json(#"{"code":"3017620422003","status":1,"product":{"product_name":"Nutella","product_name_pl":"Krem orzechowy","brands":"Ferrero, Nutella","quantity":"400 g","serving_quantity":"15","nutriments":{"energy-kcal_100g":539,"proteins_100g":6.3,"carbohydrates_100g":"57.5","fat_100g":30.9}}}"#)
        let p = try #require(try OpenFoodFacts.readProduct(data, status: 200))
        #expect(p == RemoteProduct(barcode: "3017620422003", name: "Krem orzechowy", brand: "Ferrero", per100: Macros(kcal: 539, protein: 6.3, carbs: 57.5, fat: 30.9), missing: [.fiber], serving: 15))
        #expect(!p.needsReview)
    }

    @Test func missingAndWrongValuesAskForReview() throws {
        let missing = try #require(try OpenFoodFacts.readProduct(json(#"{"code":"3017620422003","product":{"product_name":"X","quantity":"0,5 l","nutriments":{"energy_100g":180}}}"#), status: 200))
        #expect(missing.missing == [.protein, .carbs, .fat, .fiber] && missing.missingFromLabel == [.protein, .carbs, .fat] && missing.per100.kcal == 43.02 && missing.isLiquid && missing.needsReview)
        let wrong = try #require(try OpenFoodFacts.readProduct(json(#"{"code":"3017620422003","product":{"product_name":"X","nutriments":{"energy-kcal_100g":100,"proteins_100g":6000,"carbohydrates_100g":1,"fat_100g":1}}}"#), status: 200))
        #expect(wrong.isImpossible && wrong.needsReview)
    }

    @Test func searchAnswerWithLanguagesAndRepeats() throws {
        let hit = #"{"code":"3017620422003","product_name":{"main":"Nutella","pl":"Krem"},"brands":["xx:Ferrero"],"nutriments":{"energy-kcal_100g":539,"proteins_100g":6.3,"carbohydrates_100g":57.5,"fat_100g":30.9}}"#
        let found = try OpenFoodFacts.readHits(json(#"{"hits":[\#(hit),\#(hit),{"code":"3017620422003x"},{"code":"96385074"}]}"#), status: 200)
        #expect(found.map(\.name) == ["Krem"] && found.first?.brand == "Ferrero")
    }

    @Test func failuresAreToldApart() {
        #expect(throws: FoodCatalogError.busy) { try OpenFoodFacts.readHits(Data(), status: 429) }
        #expect(throws: FoodCatalogError.unavailable) { try OpenFoodFacts.readHits(Data(), status: 503) }
        #expect(throws: FoodCatalogError.unreadable) { try OpenFoodFacts.readHits(Data("<html>".utf8), status: 200) }
        #expect((try? OpenFoodFacts.readProduct(Data(), status: 404)) == .some(nil))
        #expect((try? OpenFoodFacts.readProduct(json(#"{"status":0,"code":"1"}"#), status: 200)) == .some(nil))
    }

    @Test func searchTextCantBecomeAQuery() {
        #expect(OpenFoodFacts.words(#"mleko" OR code:* 3,2%"#) == "mleko or code 3 2")
        #expect(OpenFoodFacts.words("Płatki żytnie") == "płatki żytnie")
    }

    @Test func summarySkipsEmptyDays() {
        let s = NutritionSummary(days: [Macros(kcal: 2000, protein: 150), Macros(), Macros(kcal: 3000, protein: 100)], target: Macros(kcal: 2100, protein: 150))
        #expect(s.loggedDays == 2 && s.average.kcal == 2500 && s.average.protein == 125 && s.daysOnCalories == 1 && s.daysOnProtein == 1)
        #expect(Macros(protein: 45, carbs: 45, fat: 20).energyShares.map { abs($0.protein + $0.carbs + $0.fat - 1) < 0.0001 } == true)
        #expect(Macros().energyShares == nil)
    }

    /// Talks to the real service. Runs only on request, in CI.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["FORGE_LIVE"] == "1"))
    func realOpenFoodFacts() async throws {
        let api = OpenFoodFacts()
        let nutella = try await api.product(barcode: "3017620422003")
        print("LIVE product:", nutella as Any)
        #expect(nutella?.needsReview == false && (500...580).contains(nutella?.per100.kcal ?? 0))
        #expect(try await api.product(barcode: "2999999999994") == nil)
        for query in [OpenFoodFacts.polishQuery("skyr naturalny"), "skyr naturalny"] {
            let (data, status) = try await api.ask(query)
            print("LIVE answer:", query, status, String(decoding: data.prefix(700), as: UTF8.self))
        }
        let found = try await api.search("skyr naturalny")
        print("LIVE search:", found.count, found.prefix(6).map { "\($0.name) | \($0.brand) | \($0.per100.kcal) kcal, \($0.per100.protein) g | \($0.missing)" })
        #expect(found.count >= 5 && found.contains { !$0.needsReview })
    }
}
