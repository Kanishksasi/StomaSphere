import Foundation

struct WholeFood: Identifiable {
    let name: String
    let preparation: String

    var id: String { name }
    var logName: String { "\(name) (\(preparation))" }

    func matches(_ query: String) -> Bool {
        logName.localizedStandardContains(query)
    }
}

struct WholeFoodGroup: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let foods: [WholeFood]
}

enum WholeFoodCatalog {
    // Preparation labels describe the food to log. The linked handouts provide dietary context.
    static let groups: [WholeFoodGroup] = [
        .init(id: "fruit", name: "Fruit", symbol: "basket.fill", foods: [
            .init(name: "Banana", preparation: "ripe and peeled"),
            .init(name: "Apple", preparation: "peeled and stewed"),
            .init(name: "Pear", preparation: "peeled and poached"),
            .init(name: "Peach", preparation: "peeled and pitted")
        ]),
        .init(id: "vegetables", name: "Vegetables", symbol: "carrot.fill", foods: [
            .init(name: "Potato", preparation: "peeled and mashed"),
            .init(name: "Sweet potato", preparation: "peeled and mashed"),
            .init(name: "Carrot", preparation: "peeled and cooked"),
            .init(name: "Butternut squash", preparation: "peeled, seeded, and cooked")
        ]),
        .init(id: "grains", name: "Grains", symbol: "leaf.fill", foods: [
            .init(name: "White rice", preparation: "steamed"),
            .init(name: "Oatmeal", preparation: "plain and cooked"),
            .init(name: "Grits", preparation: "plain and cooked")
        ]),
        .init(id: "proteins", name: "Protein foods", symbol: "fish.fill", foods: [
            .init(name: "Egg", preparation: "scrambled"),
            .init(name: "Chicken", preparation: "cooked and shredded"),
            .init(name: "White fish", preparation: "cooked and boneless"),
            .init(name: "Lean ground beef", preparation: "cooked")
        ]),
        .init(id: "dairy", name: "Plain dairy", symbol: "refrigerator.fill", foods: [
            .init(name: "Yogurt", preparation: "unsweetened"),
            .init(name: "Cheddar", preparation: "plain"),
            .init(name: "Mozzarella", preparation: "plain")
        ])
    ]

    static let sources = [
        ContentSource(
            id: "childrens-wisconsin-ostomy-diet",
            title: "Children’s Wisconsin: Colostomy/Ileostomy Diet",
            url: "https://childrenswi.org/teaching-sheet/clinical-nutrition/colostomy-ileostomy-diet",
            review: "Pediatric patient education · January 2024"
        ),
        ContentSource(
            id: "sickkids-ileostomy-diet",
            title: "SickKids: Ileostomy Dietary Guidelines",
            url: "https://www.aboutkidshealth.ca/healthaz/gastrointestinal/ileostomy-dietary-guidelines-to-help-with-stool-consistency/?language=en",
            review: "Pediatric patient education · December 2023"
        )
    ]
}
