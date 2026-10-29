import XCTest
@testable import StomaSphere

final class ProductLookupTests: XCTestCase {
    func testBarcodeValidation() {
        XCTAssertTrue(OpenFoodFactsLookup.validBarcode("3017620422003"))
        for code in ["", "4011", "../../secret", "123456789012345", "１２３４５６７８", "1234 5678"] { XCTAssertFalse(OpenFoodFactsLookup.validBarcode(code)) }
    }
    func testEnglishNamePreferredAndWhitespaceTrimmed() throws {
        let data = Data(#"{"status":1,"product":{"product_name":"Riz","product_name_en":" White rice "}}"#.utf8)
        XCTAssertEqual(try OpenFoodFactsLookup.decode(data, barcode: "12345678").name, "White rice")
    }
    func testFallbackName() throws {
        let data = Data(#"{"status":1,"product":{"product_name":"Rice","product_name_en":" "}}"#.utf8)
        XCTAssertEqual(try OpenFoodFactsLookup.decode(data, barcode: "12345678").name, "Rice")
    }
    func testMissingProductsAndMalformedResponsesDoNotInventNames() {
        for payload in [#"{"status":0}"#, #"{"status":1,"product":{}}"#, #"{"status":1,"product":{"product_name":" "}}"#, "bad JSON", #"{"product":{"product_name":"Rice"}}"#] {
            XCTAssertThrowsError(try OpenFoodFactsLookup.decode(Data(payload.utf8), barcode: "12345678"))
        }
    }
    func testMockLookupWorksOffline() async throws {
        let product = try await MockFoodProductLookup().lookup(barcode: "1234567890123")
        XCTAssertEqual(product.name, "Sample white rice")
        do { _ = try await MockFoodProductLookup().lookup(barcode: "00000000"); XCTFail("Unknown sample should fail") } catch { XCTAssertTrue(error is ProductLookupError) }
    }
}

private final class StubURLProtocol: URLProtocol {
    static var code = 200
    static var payload = Data()
    static var captured: URLRequest?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.captured = request
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.code, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.payload)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
extension ProductLookupTests {
    func testLookupOnlyTransmitsBarcodeAndRequestedProductFields() async throws {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        StubURLProtocol.code = 200; StubURLProtocol.payload = Data(#"{"status":1,"product":{"product_name":"Rice"}}"#.utf8)
        let product = try await OpenFoodFactsLookup(session: session).lookup(barcode: "12345678")
        XCTAssertEqual(product.name, "Rice")
        let request = try XCTUnwrap(StubURLProtocol.captured)
        XCTAssertEqual(request.httpMethod, "GET"); XCTAssertNil(request.httpBody)
        XCTAssertEqual(request.url?.host, "world.openfoodfacts.org")
        XCTAssertEqual(request.url?.path, "/api/v2/product/12345678.json")
        XCTAssertEqual(request.url?.query, "fields=product_name,product_name_en")
    }
    func testHTTPFailuresOfferManualFallback() async throws {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        for code in [404, 429, 500] {
            StubURLProtocol.code = code; StubURLProtocol.payload = Data()
            do { _ = try await OpenFoodFactsLookup(session: session).lookup(barcode: "12345678"); XCTFail("HTTP error must not become a product") }
            catch { XCTAssertTrue(error.localizedDescription.contains("type the food name")) }
        }
    }
}
