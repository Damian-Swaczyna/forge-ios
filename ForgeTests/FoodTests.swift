import Foundation
import SwiftData
import Testing
import ForgeCore
@testable import Forge

@MainActor
@Suite(.serialized)
final class FoodLibraryTests {
    /// A context doesn't keep its database alive.
    private var containers: [ModelContainer] = []
    private func newContext() throws -> ModelContext {
        let container = try Database.container(inMemory: true)
        containers.append(container)
        return container.mainContext
    }
    private let remote = RemoteProduct(barcode: "3017620422003", name: "Krem", brand: "Ferrero", per100: Macros(kcal: 539, protein: 6.3, carbs: 57.5, fat: 30.9), serving: 15)

    @Test func aProductFromTheWebIsSavedOnceAndCorrectionsWin() throws {
        let context = try newContext()
        let store = NutritionStore(context: context)
        let saved = store.save(remote)
        #expect(saved.lastAmount == 15 && saved.sourceRaw == NutritionStore.webSource)
        saved.kcal = 545
        #expect(store.save(remote).id == saved.id && store.save(remote).kcal == 545)
        #expect(FoodRoute.picked(remote, store: store) == .amount(saved))
        #expect(try context.fetchCount(FetchDescriptor<FoodProduct>()) == 1)
    }

    @Test func incompleteProductsAreReviewedFirst() throws {
        let store = NutritionStore(context: try newContext())
        var incomplete = remote
        incomplete.missing = [.protein]
        #expect(FoodRoute.picked(incomplete, store: store) == .review(incomplete))
        #expect(FoodRoute.picked(remote, store: store) == .remote(remote))
    }

    @Test func aBackupDoesNotRepeatAProductWithTheSameCode() throws {
        let old = try newContext()
        let oldStore = NutritionStore(context: old)
        oldStore.log(oldStore.save(remote), amount: 30, in: oldStore.meal(named: "Obiad", order: 0, on: .now))
        let file = try backupFile(old)

        let new = try newContext()
        let mine = NutritionStore(context: new).save(remote)
        try BackupService(context: new).restore(BackupService.open(file, password: testPassword), replacingProfile: true)
        #expect(try new.fetchCount(FetchDescriptor<FoodProduct>()) == 1)
        #expect(try new.fetch(FetchDescriptor<FoodEntry>()).first?.product?.id == mine.id)
    }
}
