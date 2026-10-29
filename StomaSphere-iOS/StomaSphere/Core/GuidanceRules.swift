import Foundation
import CoreFoundation

enum SymptomAnswer: String, Codable, CaseIterable, Identifiable { case unanswered = "Choose", no = "No", yes = "Yes"; var id: String { rawValue } }
struct GuidanceSymptoms: Codable, Equatable {
    var pain = SymptomAnswer.unanswered
    var bleeding = SymptomAnswer.unanswered
    var stoppedOutput = SymptomAnswer.unanswered
    var fever = SymptomAnswer.unanswered
    var answers: [SymptomAnswer] { [pain, bleeding, stoppedOutput, fever] }
    var concerning: Bool { answers.contains(.yes) }
    var complete: Bool { !answers.contains(.unanswered) }
}
struct GuidanceOutput: Codable, Equatable {
    let minutesAgo: Int
    let amountML: Double
    let consistency: String
    let color: String
    let flagIDs: [String]
}
struct GuidanceContext: Codable, Equatable {
    let windowHours: Int
    let loggedCount: Int
    let totalLoggedML: Double
    let recent: [GuidanceOutput]
    let flagIDs: [String]
    let urgentFlag: Bool
    static let empty = GuidanceContext(windowHours: 24, loggedCount: 0, totalLoggedML: 0, recent: [], flagIDs: [], urgentFlag: false)
}
struct GuidanceResponse: Codable, Equatable {
    let tier: GuidanceTier
    let observedFeatures: [GuidanceFeature]
    let recommendedAction: GuidanceAction
    let contactSteps: [GuidanceStep]
    let confidence: Double
}
enum GuidanceDisposition: String, Codable { case carePlan, contact, urgent, emergency }
enum GuidanceReason: String, Codable { case model, symptoms, loggedConcern, unanswered, skin, invalidResponse, lowConfidence, unavailable, offlinePhoto, missingConsent }
struct GuidanceOutcome: Codable, Equatable {
    let disposition: GuidanceDisposition
    let reason: GuidanceReason
    var features: [GuidanceFeature] = []
    var title: String {
        switch disposition {
        case .carePlan: return "Visual notes · unverified"
        case .contact: return "Contact your care team"
        case .urgent: return "Contact your care team now"
        case .emergency: return "Seek urgent medical help now"
        }
    }
    var detail: String {
        switch reason {
        case .symptoms: return "A reported symptom needs provider advice. A photo result cannot dismiss it."
        case .loggedConcern: return "Recent output logs include a concern. Share it with your care team; an image cannot clear it."
        case .unanswered: return "Answer each symptom question. If you are unsure about a symptom, contact your care team."
        case .skin: return "This prototype has no validated surrounding-skin rubric. Keep a visual record and ask your care team about changes."
        case .invalidResponse: return "No reliable structured result was available. Contact your provider if you need advice."
        case .lowConfidence: return "The response did not meet the prototype's uncertainty rule. Contact your provider; no health conclusion is available."
        case .unavailable: return "Guidance could not be completed. Your local photo is kept. Contact your care team if you need advice."
        case .offlinePhoto: return "Offline examples do not assess this photo. Use your care plan and ask your provider about any concern."
        case .missingConsent: return "Nothing was sent. Live guidance requires your explicit consent."
        case .model: return disposition == .carePlan ? "These visual notes cannot establish that the stoma is healthy. Follow your existing plan and ask your provider if unsure." : "A possible appearance change needs care-team review. This is not a diagnosis."
        }
    }
    var steps: [GuidanceStep] { disposition == .carePlan ? [.plan] : disposition == .contact ? [.call, .describe, .photo] : [.call, .describe, .urgent] }
}
enum GuidanceValidationError: Error { case invalid }
enum GuidanceRules {
    static func preflight(kind: PhotoKind, symptoms: GuidanceSymptoms, context: GuidanceContext) -> GuidanceOutcome? {
        if symptoms.concerning { return .init(disposition: .urgent, reason: .symptoms) }
        if !context.flagIDs.isEmpty { return .init(disposition: context.urgentFlag ? .urgent : .contact, reason: .loggedConcern) }
        if !symptoms.complete { return .init(disposition: .contact, reason: .unanswered) }
        if kind == .skin { return .init(disposition: .contact, reason: .skin) }
        return nil
    }
    static func parse(_ data: Data) throws -> GuidanceResponse {
        guard data.count <= GuidanceContent.maxResponseBytes,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys) == Set(["tier", "observedFeatures", "recommendedAction", "contactSteps", "confidence"]),
              let confidence = object["confidence"] as? NSNumber,
              CFGetTypeID(confidence) != CFBooleanGetTypeID(), uniqueTopLevelKeys(data) else { throw GuidanceValidationError.invalid }
        let value = try JSONDecoder().decode(GuidanceResponse.self, from: data)
        guard value.confidence.isFinite, (0...1).contains(value.confidence),
              (1...6).contains(value.observedFeatures.count), Set(value.observedFeatures).count == value.observedFeatures.count,
              (1...5).contains(value.contactSteps.count), Set(value.contactSteps).count == value.contactSteps.count else { throw GuidanceValidationError.invalid }
        let required = GuidanceContent.rubric.first { $0.tier == value.tier }!.action
        let rank: [GuidanceAction: Int] = [.monitor: 0, .assessment: 1, .immediate: 2]
        guard rank[value.recommendedAction]! >= rank[required]!,
              value.recommendedAction == .monitor || value.contactSteps.contains(.call),
              value.recommendedAction != .immediate || value.contactSteps.contains(.urgent) else { throw GuidanceValidationError.invalid }
        return value
    }
    static func evaluate(_ data: Data, kind: PhotoKind, symptoms: GuidanceSymptoms, context: GuidanceContext) -> GuidanceOutcome {
        if let guardrail = preflight(kind: kind, symptoms: symptoms, context: context) { return guardrail }
        // High-risk cues cannot be down-ranked by a contradictory tier or confidence value.
        if data.count <= GuidanceContent.maxResponseBytes, let hint = try? JSONDecoder().decode(GuidanceResponse.self, from: data) {
            if hint.tier == .emergency || hint.observedFeatures.contains(.veryDark) { return .init(disposition: .emergency, reason: .model) }
            if [.urgent, .possibleInfection].contains(hint.tier) || hint.observedFeatures.contains(.darkPurpleBlue) || hint.observedFeatures.contains(.greenLeakage) { return .init(disposition: .urgent, reason: .model) }
        }
        guard let value = try? parse(data) else { return .init(disposition: .contact, reason: .invalidResponse) }
        guard value.confidence >= GuidanceContent.minimumConfidence, !value.observedFeatures.contains(.unclear) else { return .init(disposition: .contact, reason: .lowConfidence) }
        // Pale tissue and brown changes are referred conservatively even if a tier says otherwise.
        if value.tier == .needsAssessment || value.tier == .monitor || value.recommendedAction != .monitor || value.observedFeatures.contains(.paleWhite) || value.observedFeatures.contains(.brownSpots) {
            return .init(disposition: value.recommendedAction == .immediate ? .urgent : .contact, reason: .model)
        }
        return .init(disposition: .carePlan, reason: .model, features: value.observedFeatures)
    }
    private static func uniqueTopLevelKeys(_ data: Data) -> Bool {
        let bytes = Array(data); var depth = 0; var quoted = false; var escaped = false; var start = 0; var keys = Set<String>()
        for index in bytes.indices {
            let byte = bytes[index]
            if quoted {
                if escaped { escaped = false; continue }
                if byte == 92 { escaped = true; continue }
                if byte == 34 {
                    quoted = false
                    var next = index + 1
                    while next < bytes.count && [9, 10, 13, 32].contains(bytes[next]) { next += 1 }
                    if depth == 1, next < bytes.count, bytes[next] == 58 {
                        guard let key = try? JSONDecoder().decode(String.self, from: Data(bytes[start...index])), keys.insert(key).inserted else { return false }
                    }
                }
            } else if byte == 34 { quoted = true; start = index }
            else if byte == 123 || byte == 91 { depth += 1 }
            else if byte == 125 || byte == 93 { depth -= 1 }
        }
        return true
    }
}
