import Foundation

enum OstomyType: String, CaseIterable, Codable, Identifiable {
    case ileostomy = "Ileostomy", colostomy = "Colostomy"
    var id: String { rawValue }
}
enum ApplianceSystem: String, CaseIterable, Codable, Identifiable {
    case twoPiece = "Two-piece", onePiece = "One-piece", closedEnd = "Closed-end pouch"
    var id: String { rawValue }
}
enum IntakeKind: String, CaseIterable, Codable, Identifiable {
    case food = "Food", fluid = "Fluid"
    var id: String { rawValue }
}
enum OutputColor: String, CaseIterable, Codable, Identifiable {
    case lightBrown = "Light brown", darkBrown = "Dark brown", green = "Green", yellow = "Yellow"
    case red = "Red", black = "Black", pale = "Pale / gray / clay"
    var id: String { rawValue }
}
enum OutputConsistency: String, CaseIterable, Codable, Identifiable {
    case watery = "Watery", liquid = "Liquid", porridge = "Porridge-like", semiFormed = "Semi-formed", formed = "Formed"
    var id: String { rawValue }
}
enum OutputFlow: String, CaseIterable, Codable, Identifiable {
    case usual = "Usual", reduced = "Reduced", fast = "Fast", forced = "Forced / spurting"
    var id: String { rawValue }
}
struct ContentSource: Hashable {
    let id: String
    let title: String
    let url: String?
    let review: String
}
struct OutputReference {
    let lower: Double
    let upper: Double
    let consistency: String
    let color: String
    let source: ContentSource
}
struct FoodReference: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let effect: String
    let caution: Bool
    let source: ContentSource
    var reviewLabel: String { "Placeholder · needs clinician review" }
}
struct RuleText {
    let title: String
    let detail: String
    let source: ContentSource
}
enum ClinicalContent {
    static let disclaimer = "StomaSphere is an educational prototype, not medical advice. It cannot diagnose or replace your child’s care team. If you are unsure or notice a change, contact your provider."
    static let pediatricCaveat = "These project reference values are not validated for children. Your child’s needs depend on their age, size, and surgery. Use the range provided by your care team."
    static let ordinaryObservation = "A saved observation cannot confirm that everything is healthy. Keep following your care plan and share changes with your provider."
    static let brief = ContentSource(id: "project-brief", title: "StomaSphere project brief and supplied PDF", url: nil, review: "Needs pediatric clinician review")
    static let uoaa = ContentSource(id: "uoaa-food-2022", title: "UOAA Food Reference Chart (2022)", url: "https://www.ostomy.org/wp-content/uploads/2022/02/Food_Reference_Chart_2022-02.pdf", review: "Placeholder selection; needs clinician review")
    static let nhs = ContentSource(id: "nhs-complications", title: "NHS: complications of an ileostomy", url: "https://www.nhs.uk/tests-and-treatments/ileostomy/complications/", review: "Needs pediatric/local care-team review")
    static let msk = ContentSource(id: "msk-blockage", title: "MSK: diet guidelines for an ileostomy", url: "https://www.mskcc.org/cancer-care/patient-education/diet-guidelines-people-ileostomy", review: "Adult educational reference; needs pediatric review")
    static func outputReference(for type: OstomyType) -> OutputReference {
        switch type {
        case .ileostomy: return OutputReference(lower: 600, upper: 1200, consistency: "More liquid", color: "Yellowish to green can occur with bile", source: brief)
        case .colostomy: return OutputReference(lower: 200, upper: 900, consistency: "Semi-formed", color: "Light brown to dark brown", source: brief)
        }
    }
    static let colors: [OutputColor: RuleText] = [
        .lightBrown: RuleText(title: "Brown output", detail: "Brown is a project reference color for colostomy output. Color alone does not confirm health.", source: brief),
        .darkBrown: RuleText(title: "Brown output", detail: "Brown is a project reference color for colostomy output. Color alone does not confirm health.", source: brief),
        .green: RuleText(title: "Green can occur", detail: "Bile or foods can affect output color. Green alone does not trigger a color flag; share other concerns with your provider.", source: brief),
        .yellow: RuleText(title: "Persistent yellow output", detail: "Yellow may occur with bile. If this change has persisted, share the pattern with your provider.", source: brief),
        .red: RuleText(title: "New red output that may be blood", detail: "Food or drink can change output color, but a new change that looks like blood should be discussed with your provider promptly.", source: brief),
        .black: RuleText(title: "Black output: contact your provider", detail: "Medicines and other causes can affect color. Do not assume the cause; report this change to your provider.", source: brief),
        .pale: RuleText(title: "Persistent pale, gray, or clay output", detail: "Share a prolonged change or pale output with other stoma concerns with your provider.", source: brief)
    ]
    static let forced = RuleText(title: "Contact your provider about forced output", detail: "A new forced or spurting flow can be a sign of narrowing or another change that needs assessment. This log cannot identify the cause.", source: brief)
    static let blockage = RuleText(title: "Possible blockage: seek urgent advice", detail: "Stopped output with cramps, pain, nausea, or vomiting needs urgent contact with your care team. Do not wait for another log. If your child is severely unwell, seek emergency care.", source: msk)
    static let urgent = RuleText(title: "Contact your provider urgently", detail: "Severe pain, vomiting, or heavy bleeding need prompt assessment. If your child is severely unwell, seek emergency care.", source: nhs)
    static let symptoms = RuleText(title: "Share these symptoms with your provider", detail: "New cramps, pain, or nausea deserve care-team advice. If output stops or symptoms become severe, seek urgent assessment.", source: nhs)
    static let stopped = RuleText(title: "Output stopped: contact your care team", detail: "A reported stop in output needs care-team advice, especially if this is a change. Cramps, pain, nausea, or vomiting require urgent assessment.", source: nhs)
    static let foods: [FoodReference] = [
        .init(id: "banana", name: "Banana", symbol: "🍌", effect: "May thicken output", caution: false, source: uoaa),
        .init(id: "applesauce", name: "Applesauce", symbol: "🍎", effect: "May thicken output", caution: false, source: uoaa),
        .init(id: "rice", name: "White rice", symbol: "🍚", effect: "May thicken output", caution: false, source: uoaa),
        .init(id: "potato", name: "Peeled potato", symbol: "🥔", effect: "May thicken output", caution: false, source: uoaa),
        .init(id: "toast", name: "White toast", symbol: "🍞", effect: "May thicken output", caution: false, source: uoaa),
        .init(id: "popcorn", name: "Popcorn", symbol: "🍿", effect: "Blockage caution", caution: true, source: uoaa),
        .init(id: "nuts", name: "Nuts and seeds", symbol: "🥜", effect: "Blockage caution", caution: true, source: uoaa),
        .init(id: "prune", name: "Prune juice", symbol: "🧃", effect: "May loosen output", caution: false, source: uoaa)
    ]
    static let foodCaveat = "No food is universally safe for every ostomy. This small placeholder set has not been clinically reviewed for children. Follow your child’s nutrition plan; try foods only as advised by your care team."
    static let persistenceQuestion = "Has this color change persisted longer than usual for your child?"
    static let persistenceNote = "The brief does not define a duration. Record your observation; ask your care team what to watch for."
    static let redQuestion = "Is this new and does it look like blood?"
    static let flowQuestion = "Forced / spurting flow is flagged for care-team review."
    static let sources = [brief, uoaa, nhs, msk]
}
