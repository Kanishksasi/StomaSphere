import Foundation

struct GuidanceRequest {
    let jpeg: Data
    let symptoms: GuidanceSymptoms
    let context: GuidanceContext
}
@MainActor protocol GuidanceProvider {
    func response(for request: GuidanceRequest) async throws -> Data
}
enum GuidanceExample: String, CaseIterable, Identifiable {
    case visual = "Visual notes", monitor = "Brown spots", assessment = "Pale appearance", urgent = "Dark red / purple / blue", emergency = "Very dark appearance", infection = "Greenish appearance / leakage", uncertain = "Uncertain response", invalid = "Invalid response"
    var id: String { rawValue }
    var tier: GuidanceTier {
        switch self {
        case .visual: return .healthy
        case .monitor: return .monitor
        case .assessment, .uncertain, .invalid: return .needsAssessment
        case .urgent: return .urgent
        case .emergency: return .emergency
        case .infection: return .possibleInfection
        }
    }
}
struct MockGuidanceProvider: GuidanceProvider {
    var example = GuidanceExample.visual
    func response(for request: GuidanceRequest) async throws -> Data {
        if example == .invalid { return Data("{\"tier\":\"Unknown\"}".utf8) }
        let rubric = GuidanceContent.rubric.first { $0.tier == example.tier }!
        let steps: [GuidanceStep] = rubric.action == .monitor ? [.plan] : rubric.action == .assessment ? [.call, .describe, .photo] : [.call, .describe, .urgent]
        return try JSONEncoder().encode(GuidanceResponse(tier: rubric.tier, observedFeatures: rubric.cues, recommendedAction: rubric.action, contactSteps: steps, confidence: example == .uncertain ? 0.2 : 0.95))
    }
}
final class GuidanceRedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
final class GroqVisionProvider: GuidanceProvider {
    static let endpoint = URL(string: "https://api.groq.com/openai/v1/chat/completions")!
    private let config: GuidanceConfiguration
    private let session: URLSession
    private let runtimeAllowsNetwork: Bool
    init(config: GuidanceConfiguration, session: URLSession? = nil, runtimeAllowsNetwork: Bool = !AppRuntime.isolatedDemo) {
        self.config = config; self.runtimeAllowsNetwork = runtimeAllowsNetwork
        if let session { self.session = session }
        else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil; configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.httpCookieStorage = nil; configuration.httpShouldSetCookies = false; configuration.urlCredentialStorage = nil
            configuration.timeoutIntervalForRequest = 30; configuration.timeoutIntervalForResource = 45
            self.session = URLSession(configuration: configuration, delegate: GuidanceRedirectBlocker(), delegateQueue: nil)
        }
    }
    func makeRequest(_ input: GuidanceRequest) throws -> URLRequest {
        guard config.model == GuidanceContent.model else { throw GuidanceServiceError.configuration }
        // This second sanitization is intentional: callers cannot bypass metadata removal.
        let photo = try PhotoImageProcessor.prepare(data: input.jpeg)
        struct Context: Encodable { let symptoms: GuidanceSymptoms; let output: GuidanceContext }
        let context = try JSONEncoder().encode(Context(symptoms: input.symptoms, output: input.context))
        guard let text = String(data: context, encoding: .utf8) else { throw GuidanceServiceError.configuration }
        let body: [String: Any] = [
            "model": config.model, "temperature": 0.1, "reasoning_effort": "none", "max_completion_tokens": 2048, "stream": false,
            "response_format": ["type": "json_object"],
            "messages": [
                ["role": "system", "content": GuidanceContent.prompt],
                ["role": "user", "content": [
                    ["type": "text", "text": "Stoma prototype request. Logged totals are partial, not complete output. Context: " + text],
                    ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + photo.data.base64EncodedString()]]
                ]]
            ]
        ]
        var request = URLRequest(url: Self.endpoint); request.httpMethod = "POST"
        request.timeoutInterval = 30; request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer " + config.apiKey, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }
    func response(for request: GuidanceRequest) async throws -> Data {
        guard ReleaseScope.experimentalFeatures, runtimeAllowsNetwork else { throw GuidanceServiceError.unavailable }
        try Task.checkCancellation()
        do {
            let (data, response) = try await session.data(for: makeRequest(request))
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count <= 65_536 else { throw GuidanceServiceError.transport }
            struct Envelope: Decodable {
                struct Choice: Decodable { struct Message: Decodable { let content: String?; let refusal: String? }; let message: Message; let finish_reason: String }
                let choices: [Choice]
            }
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            guard envelope.choices.count == 1, let choice = envelope.choices.first, choice.finish_reason == "stop", choice.message.refusal == nil,
                  let content = choice.message.content, content.utf8.count <= GuidanceContent.maxResponseBytes else { throw GuidanceServiceError.transport }
            return Data(content.utf8)
        } catch is CancellationError { throw CancellationError() }
        catch { throw GuidanceServiceError.transport } // Never expose server payloads or key-bearing diagnostics.
    }
}
