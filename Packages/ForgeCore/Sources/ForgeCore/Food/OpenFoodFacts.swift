import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A source of product data. Tests replace it with fixed answers.
public protocol FoodCatalog: Sendable {
    /// Nil when the database doesn't have the product.
    func product(barcode: String) async throws -> RemoteProduct?
    func search(_ text: String) async throws -> [RemoteProduct]
}

public enum FoodCatalogError: Error, Equatable, Sendable {
    case offline, busy, unavailable, unreadable
}

/// Reads https://world.openfoodfacts.org. Only the barcode or the search text leaves the phone.
/// Limits: about 15 product reads and 10 searches a minute, so a search runs when it is asked for and not on every key.
public struct OpenFoodFacts: FoodCatalog {
    private let session: URLSession
    private static let fields = "code,product_name,product_name_pl,generic_name,generic_name_pl,brands,quantity,product_quantity_unit,serving_quantity,nutriments"

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12
        configuration.httpAdditionalHeaders = ["User-Agent": "FoodDiary/1.0 (iOS)", "Accept": "application/json"]
        session = URLSession(configuration: configuration)
    }

    public func product(barcode: String) async throws -> RemoteProduct? {
        guard let code = Barcode.normalized(barcode) else { return nil }
        let (data, status) = try await get("https://world.openfoodfacts.org/api/v2/product/\(code).json", [URLQueryItem(name: "fields", value: Self.fields)])
        return try Self.readProduct(data, status: status)
    }

    public func search(_ text: String) async throws -> [RemoteProduct] {
        let words = Self.words(text)
        guard !words.isEmpty else { return [] }
        var polish: [RemoteProduct] = []
        do {
            let (data, status) = try await ask(Self.polishQuery(words))
            polish = try Self.readHits(data, status: status)
        } catch FoodCatalogError.unavailable {
            // The country filter can be refused on its own. The plain search below then decides.
        }
        // Few Polish products: look in the whole database as well.
        if polish.count >= 8 { return polish }
        let (data, status) = try await ask(words)
        return Self.unique(polish + (try Self.readHits(data, status: status)))
    }

    static func polishQuery(_ words: String) -> String { #"\#(words) countries:"en:poland""# }

    /// Sent as POST, so that the searched text doesn't end up in addresses and logs.
    func ask(_ query: String) async throws -> (Data, Int) {
        var request = URLRequest(url: URL(string: "https://search.openfoodfacts.org/search")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["q": query, "langs": ["pl", "en"], "page_size": 30, "fields": Self.fields.components(separatedBy: ",")] as [String: Any])
        return try await send(request)
    }

    private func get(_ address: String, _ query: [URLQueryItem]) async throws -> (Data, Int) {
        guard var components = URLComponents(string: address) else { throw FoodCatalogError.unreadable }
        components.queryItems = query
        guard let url = components.url else { throw FoodCatalogError.unreadable }
        return try await send(URLRequest(url: url))
    }

    private func send(_ request: URLRequest) async throws -> (Data, Int) {
        do {
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw [.timedOut, .badServerResponse].contains(error.code) ? FoodCatalogError.unavailable : FoodCatalogError.offline
        }
    }

    // MARK: Reading answers

    /// The search understands a query language. Its special characters are removed, so that text stays text.
    static func words(_ text: String) -> String {
        text.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
            // AND, OR and NOT are operators only in capitals.
            .map { $0.lowercased() }.joined(separator: " ")
    }

    static func readProduct(_ data: Data, status: Int) throws -> RemoteProduct? {
        if status == 404 { return nil }
        let json = try object(data, status: status)
        guard let product = json["product"] as? [String: Any] else {
            if json["status"] != nil { return nil }
            throw FoodCatalogError.unreadable
        }
        return OpenFoodFactsParser.product(["code": json["code"] as Any].merging(product) { $1 })
    }

    static func readHits(_ data: Data, status: Int) throws -> [RemoteProduct] {
        guard let hits = try object(data, status: status)["hits"] as? [[String: Any]] else { throw FoodCatalogError.unreadable }
        return unique(hits.compactMap(OpenFoodFactsParser.product).filter { !$0.name.isEmpty })
    }

    private static func object(_ data: Data, status: Int) throws -> [String: Any] {
        switch status {
        case 200..<300: break
        case 403, 429: throw FoodCatalogError.busy
        default: throw FoodCatalogError.unavailable
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw FoodCatalogError.unreadable }
        return json
    }

    private static func unique(_ products: [RemoteProduct]) -> [RemoteProduct] {
        var seen = Set<String>()
        return products.filter { seen.insert($0.barcode).inserted }
    }
}
