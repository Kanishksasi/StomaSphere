import XCTest
import ImageIO
import Security
@testable import StomaSphere

private final class GuidanceURLProtocol: URLProtocol {
    static var code = 200
    static var data = Data()
    static var calls = 0
    static var captured: URLRequest?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.calls += 1; Self.captured = request
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.code, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.data); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
@MainActor final class GuidanceTransportTests: XCTestCase {
    private let config = GuidanceConfiguration(id: UUID(), apiKey: "TEST_KEY_NEVER_REAL", model: GuidanceContent.model)
    private func input() throws -> GuidanceRequest {
        .init(jpeg: try PhotoFixture.data(metadata: true), symptoms: .init(pain: .no, bleeding: .no, stoppedOutput: .no, fever: .no), context: .empty)
    }
    private func session() -> URLSession { let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [GuidanceURLProtocol.self]; GuidanceURLProtocol.calls = 0; return URLSession(configuration: c) }
    func testAllMockScenariosUseSameValidatorAndNoNetwork() async throws {
        for example in GuidanceExample.allCases {
            let data = try await MockGuidanceProvider(example: example).response(for: input())
            if example == .invalid { XCTAssertThrowsError(try GuidanceRules.parse(data)); continue }
            let response = try GuidanceRules.parse(data); XCTAssertEqual(response.tier, example.tier)
            if example == .uncertain { XCTAssertLessThan(response.confidence, GuidanceContent.minimumConfidence) }
        }
    }
    func testRequestMinimizesFieldsAndStripsMetadataAgain() throws {
        let request = try GroqVisionProvider(config: config).makeRequest(input())
        XCTAssertEqual(request.httpMethod, "POST"); XCTAssertEqual(request.url?.absoluteString, "https://api.groq.com/openai/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer TEST_KEY_NEVER_REAL")
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        let body = try XCTUnwrap(request.httpBody)
        let object = try JSONSerialization.jsonObject(with: body) as! [String: Any]
        XCTAssertEqual(object["model"] as? String, GuidanceContent.model); XCTAssertEqual(object["stream"] as? Bool, false)
        XCTAssertEqual(object["reasoning_effort"] as? String, "none")
        XCTAssertNil(object["tools"]); XCTAssertNil(object["user"])
        let messages = object["messages"] as! [[String: Any]]
        let content = messages[1]["content"] as! [[String: Any]]
        let image = content[1]["image_url"] as! [String: String]
        let raw = try XCTUnwrap(image["url"]?.components(separatedBy: ",").last.flatMap { Data(base64Encoded: $0) })
        XCTAssertNil(try PhotoFixture.props(raw)[kCGImagePropertyGPSDictionary]); XCTAssertNil(raw.range(of: Data("PRIVATE_SOURCE_COMMENT".utf8)))
        let text = content[0]["text"] as! String
        for forbidden in ["nickname", "notes", "timestamp", "photoID", "fileName", "createdAt", "apiKey"] { XCTAssertFalse(text.contains(forbidden)) }
        XCTAssertFalse(String(decoding: body, as: UTF8.self).contains(config.apiKey))
    }
    func testGroqEnvelopeDecodingThroughInterceptedTransport() async throws {
        let session = session(); defer { session.invalidateAndCancel() }
        let content = try await MockGuidanceProvider().response(for: input())
        GuidanceURLProtocol.code = 200
        GuidanceURLProtocol.data = try JSONSerialization.data(withJSONObject: ["choices": [["finish_reason": "stop", "message": ["content": String(decoding: content, as: UTF8.self)]]]])
        let actual = try await GroqVisionProvider(config: config, session: session, runtimeAllowsNetwork: true).response(for: input())
        XCTAssertEqual(try GuidanceRules.parse(actual).tier, .healthy); XCTAssertEqual(GuidanceURLProtocol.calls, 1)
        XCTAssertEqual(GuidanceURLProtocol.captured?.url?.host, "api.groq.com")
    }
    func testHTTPRateLimitRedirectAndServerErrorsNeverRetryOrLeakPayload() async throws {
        let session = session(); defer { session.invalidateAndCancel() }
        let provider = GroqVisionProvider(config: config, session: session, runtimeAllowsNetwork: true)
        for code in [301, 302, 400, 401, 403, 429, 500] {
            GuidanceURLProtocol.calls = 0; GuidanceURLProtocol.code = code; GuidanceURLProtocol.data = Data("PRIVATE_SERVER_ERROR_TEST_KEY_NEVER_REAL".utf8)
            do { _ = try await provider.response(for: input()); XCTFail("HTTP failure must fail closed") }
            catch { XCTAssertFalse(error.localizedDescription.contains("PRIVATE_SERVER")); XCTAssertFalse(error.localizedDescription.contains(config.apiKey)) }
            XCTAssertEqual(GuidanceURLProtocol.calls, 1)
        }
    }
    func testMalformedRefusedTruncatedAndOversizedEnvelopesFail() async throws {
        let session = session(); defer { session.invalidateAndCancel() }; GuidanceURLProtocol.code = 200
        let provider = GroqVisionProvider(config: config, session: session, runtimeAllowsNetwork: true)
        let candidates: [[String: Any]] = [
            ["choices": []], ["choices": [["finish_reason": "length", "message": ["content": "{}"]]]],
            ["choices": [["finish_reason": "stop", "message": ["content": "{}", "refusal": "refused"]]]],
            ["choices": [["finish_reason": "stop", "message": ["content": String(repeating: "a", count: 32_769)]]]]
        ]
        for data in try candidates.map({ try JSONSerialization.data(withJSONObject: $0) }) + [Data("bad".utf8), Data(repeating: 1, count: 65_537)] {
            GuidanceURLProtocol.data = data
            do { _ = try await provider.response(for: input()); XCTFail("Invalid envelope accepted") } catch { XCTAssertTrue(error is GuidanceServiceError) }
        }
    }
    func testDemoNetworkGateBlocksBeforeTransport() async throws {
        let session = session(); defer { session.invalidateAndCancel() }
        do { _ = try await GroqVisionProvider(config: config, session: session, runtimeAllowsNetwork: false).response(for: input()); XCTFail("Demo cannot network") } catch {}
        XCTAssertEqual(GuidanceURLProtocol.calls, 0)
    }
    func testRedirectDelegateRefusesCredentialForwarding() {
        let session = URLSession(configuration: .ephemeral); defer { session.invalidateAndCancel() }
        let response = HTTPURLResponse(url: GroqVisionProvider.endpoint, statusCode: 302, httpVersion: nil, headerFields: nil)!
        let task = session.dataTask(with: GroqVisionProvider.endpoint)
        var called = false
        GuidanceRedirectBlocker().urlSession(session, task: task, willPerformHTTPRedirection: response, newRequest: URLRequest(url: URL(string: "https://example.invalid")!)) { redirect in called = true; XCTAssertNil(redirect) }
        XCTAssertTrue(called)
    }
    func testLocalConfigurationRejectsMissingUnknownAndUnsafeValues() throws {
        let valid = Data("{\"apiKey\":\"NOT_A_REAL_KEY_123\",\"model\":\"\(GuidanceContent.model)\"}".utf8)
        let first = try GuidanceConfiguration.imported(valid), second = try GuidanceConfiguration.imported(valid)
        XCTAssertNotEqual(first.id, second.id); XCTAssertEqual(first.model, GuidanceContent.model)
        for value in ["{}", "[]", "{\"apiKey\":\"short\",\"model\":\"\(GuidanceContent.model)\"}", "{\"apiKey\":\"KEY_WITH_SPACES 123\",\"model\":\"\(GuidanceContent.model)\"}", "{\"apiKey\":\"NOT_A_REAL_KEY_123\",\"model\":\"unknown\"}", String(repeating: " ", count: 8193)] { XCTAssertThrowsError(try GuidanceConfiguration.imported(Data(value.utf8))) }
    }
    func testKeychainRoundTripUsesUniqueTestNamespaceAndDeviceOnlyProtection() throws {
        let service = "edu.stomasphere.prototype.tests." + UUID().uuidString
        let vault = KeychainGuidanceVault(service: service)
        defer { try? vault.setConfiguration(nil); for mode in GuidanceMode.allCases { try? vault.authorize(mode, binding: nil) } }
        XCTAssertNil(try vault.configuration()); try vault.setConfiguration(config); XCTAssertEqual(try vault.configuration(), config)
        let auth = GuidanceAuthorization(consentID: UUID(), configurationID: config.id, version: GuidanceContent.consentVersion)
        try vault.authorize(.groq, binding: auth); XCTAssertEqual(try KeychainGuidanceVault(service: service).authorization(.groq), auth)
        var attributes: CFTypeRef?
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "configuration", kSecReturnAttributes as String: true]
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &attributes), errSecSuccess)
        XCTAssertEqual((attributes as? [String: Any])?[kSecAttrAccessible as String] as? String, kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
        try vault.authorize(.groq, binding: nil); try vault.authorize(.groq, binding: nil); XCTAssertNil(try vault.authorization(.groq))
        try vault.setConfiguration(nil); XCTAssertNil(try vault.configuration())
    }
}
