import Foundation

enum PouchGuideSystem: String, CaseIterable, Identifiable { case twoPiece = "Two-piece", onePiece = "One-piece"; var id: String { rawValue } }
struct PouchGuideStep: Identifiable {
    let id: String; let title: String; let text: String; let symbol: String; let sources: [ContentSource]
    let needsClinicianReview = true
}
enum PouchGuideContent {
    static let pediatric = ContentSource(id: "sickkids-pouch-guide", title: "SickKids: ostomy care instructions", url: "https://www.aboutkidshealth.ca/ostomy-care-instructions", review: "Adapted overview; needs pediatric clinician review")
    static let reference = ContentSource(id: "medline-pouch-guide", title: "MedlinePlus: changing your pouch", url: "https://medlineplus.gov/ency/patientinstructions/000072.htm", review: "General reference; follow the child's own care plan")
    static let introduction = "Practice with an adult and your ostomy nurse. This placeholder guide is educational, not a replacement for hands-on teaching or your product instructions."
    static let caution = "If there is leakage, skin irritation or a change that worries you, ask the care team. For current symptoms, follow the child's urgent care plan."
    static let supplies = "Have your prescribed pouch/barrier, measuring guide, soft cloth, water and disposal bag ready. Use extra skin products only as your care team directs."
    static let closedEnd = "Closed-end describes the pouch outlet, not whether the system has one or two pieces. Ask your care team which guide matches."
    static func steps(_ system: PouchGuideSystem) -> [PouchGuideStep] {
        let shared: [(String, String, String, String)] = [
            ("ready", "Get ready", "Wash your hands. Gather the supplies in your care plan and find a comfortable place.", "hands.sparkles"),
            ("remove", "Remove gently", "Support the skin while slowly lifting off the used system. Avoid pulling on the stoma.", "hand.raised"),
            ("clean", "Clean and look", "Use water and a soft cloth. Dry the surrounding skin. Note changes and ask your nurse if unsure.", "drop"),
            ("fit", "Prepare the fit", "Measure with your guide. Prepare the opening as your nurse and product instructions show; do not guess the fit.", "ruler")
        ]
        let apply = system == .twoPiece ? "Place the prepared barrier around the stoma. Attach the matching pouch using its product instructions." : "Place the prepared combined pouch and barrier around the stoma, following its product instructions."
        let all = shared + [("apply", system == .twoPiece ? "Barrier, then pouch" : "Apply the whole unit", apply, "rectangle.on.rectangle"), ("finish", "Close and check", "Secure the outlet if present. Support the seal as instructed. Dispose of used supplies and wash your hands.", "checkmark.circle")]
        return all.map { .init(id: system.rawValue + "-" + $0.0, title: $0.1, text: $0.2, symbol: $0.3, sources: [.init(id: pediatric.id, title: pediatric.title, url: pediatric.url, review: pediatric.review), reference]) }
    }
    static func initial(_ system: ApplianceSystem) -> PouchGuideSystem? {
        switch system { case .twoPiece: return .twoPiece; case .onePiece: return .onePiece; case .closedEnd: return nil }
    }
}
