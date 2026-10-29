import Foundation

struct FoodProduct: Equatable, Sendable { let barcode: String; let name: String }
enum ProductLookupError: LocalizedError {
    case invalidBarcode, notFound, unavailable
    var errorDescription: String? {
        switch self {
        case .invalidBarcode: return "Enter an 8–14 digit food barcode, or type the food name yourself."
        case .notFound: return "This product wasn’t found. You can still type the food name yourself."
        case .unavailable: return "The product service is unavailable. You can still type the food name yourself."
        }
    }
}
protocol FoodProductLookingUp: Sendable { func lookup(barcode: String) async throws -> FoodProduct }
struct OpenFoodFactsLookup: FoodProductLookingUp {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }
    static func validBarcode(_ code: String) -> Bool { (8...14).contains(code.count) && code.allSatisfy { $0.isASCII && $0.isNumber } }
    static func decode(_ data: Data, barcode: String) throws -> FoodProduct {
        struct Response: Decodable {
            let status: Int
            let product: Product?
            struct Product: Decodable { let product_name: String?; let product_name_en: String? }
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw ProductLookupError.unavailable }
        guard response.status == 1, let product = response.product else { throw ProductLookupError.notFound }
        let names = [product.product_name_en, product.product_name].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let name = names.first(where: { !$0.isEmpty }) else { throw ProductLookupError.notFound }
        return FoodProduct(barcode: barcode, name: String(name.prefix(150)))
    }
    func lookup(barcode: String) async throws -> FoodProduct {
        guard Self.validBarcode(barcode) else { throw ProductLookupError.invalidBarcode }
        guard let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json?fields=product_name,product_name_en") else { throw ProductLookupError.invalidBarcode }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("StomaSphereStudentPrototype/0.1 (iOS; educational prototype)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw ProductLookupError.unavailable }
            guard http.statusCode != 404 else { throw ProductLookupError.notFound }
            guard (200..<300).contains(http.statusCode) else { throw ProductLookupError.unavailable }
            return try Self.decode(data, barcode: barcode)
        } catch is CancellationError { throw CancellationError() }
        catch let error as ProductLookupError { throw error }
        catch { throw ProductLookupError.unavailable }
    }
}
struct MockFoodProductLookup: FoodProductLookingUp {
    func lookup(barcode: String) async throws -> FoodProduct {
        guard barcode == "1234567890123" else { throw ProductLookupError.notFound }
        return FoodProduct(barcode: barcode, name: "Sample white rice")
    }
}
