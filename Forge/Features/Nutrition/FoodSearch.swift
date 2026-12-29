import Foundation
import Observation
import ForgeCore

/// One online search at a time. An answer is only shown for the text it was asked for.
@MainActor @Observable
final class FoodSearch {
    enum State: Equatable {
        case idle, loading, found([RemoteProduct]), failed(String)
    }
    private var state = State.idle
    private var query = ""
    @ObservationIgnored private var task: Task<Void, Never>?

    func state(for text: String) -> State { text == query ? state : .idle }

    func run(_ text: String, in catalog: (any FoodCatalog)?) {
        guard text.count >= 2, !(text == query && state == .loading) else { return }
        task?.cancel()
        query = text
        state = .loading
        task = Task {
            let result: State
            do {
                guard let catalog else { throw FoodCatalogError.unavailable }
                result = .found(try await catalog.search(text))
            } catch { result = .failed(Self.message(for: error)) }
            if !Task.isCancelled { state = result }
        }
    }

    static func message(for error: any Error) -> String {
        switch error as? FoodCatalogError {
        case .offline: "Brak internetu. Zapisane produkty i szybki wpis działają bez niego."
        case .busy: "Open Food Facts prosi o przerwę. Spróbuj za minutę."
        case .unavailable: "Open Food Facts teraz nie odpowiada. Spróbuj później albo wpisz produkt ręcznie."
        case .unreadable, nil: "Open Food Facts przysłało odpowiedź, której nie da się odczytać. Wpisz produkt ręcznie."
        }
    }
}
