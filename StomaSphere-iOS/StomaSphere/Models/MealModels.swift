import Foundation
import SwiftData

@Model final class MealPhoto {
    @Attribute(.unique) var id: UUID
    var jpeg: Data

    init(jpeg: Data) {
        id = UUID()
        self.jpeg = jpeg
    }
}

struct MealFoodDraft: Identifiable {
    static let units = ["serving", "g", "cup", "piece", "plate"]

    let id = UUID()
    var name = ""
    var preparation = ""
    var ingredients = ""
    var amount: Double?
    var unit = "g"

    var grams: Double? { unit == "g" ? amount : nil }

    var canLog: Bool {
        MealPlan.validName(name) && Self.units.contains(unit)
            && (amount.map { CareRules.validAmount($0, output: false) } ?? false)
    }
}

@Model final class MealPlanRule {
    @Attribute(.unique) var id: UUID
    var profileID: UUID
    var food: String
    var avoid: Bool
    var preparation: String
    var ingredients: String
    var maximumGrams: Double?

    init(profileID: UUID, food: String, avoid: Bool, preparation: String, ingredients: String, maximumGrams: Double?) {
        id = UUID()
        self.profileID = profileID
        self.food = food
        self.avoid = avoid
        self.preparation = preparation
        self.ingredients = ingredients
        self.maximumGrams = maximumGrams
    }
}

enum MealPlan {
    enum Result: Equatable {
        case matches, differs, needsDetails, noRule

        var message: String {
            switch self {
            case .matches: "Matches this recorded food rule"
            case .differs: "Differs from the recorded rule"
            case .needsDetails: "Confirm preparation, all ingredients and portion in grams"
            case .noRule: "No care-team rule for this food"
            }
        }
    }

    static func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func key(_ text: String) -> String {
        clean(text).split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    static func validName(_ text: String) -> Bool { (1...150).contains(clean(text).count) }

    static func ingredientSet(_ text: String) -> Set<String> {
        Set(text.split(whereSeparator: { $0 == "," || $0.isNewline }).map { key(String($0)) }.filter { !$0.isEmpty })
    }

    static func check(_ food: MealFoodDraft, against rules: [MealPlanRule]) -> Result {
        let applicable = rules.filter { key($0.food) == key(food.name) }
        let ingredients = ingredientSet(food.ingredients)
        if rules.contains(where: { $0.avoid && (key($0.food) == key(food.name) || ingredients.contains(key($0.food))) }) {
            return .differs
        }
        guard applicable.count == 1, let rule = applicable.first else { return .noRule }
        guard validName(food.preparation), !ingredients.isEmpty, let grams = food.grams,
              CareRules.validAmount(grams, output: false), let limit = rule.maximumGrams else { return .needsDetails }
        guard key(food.preparation) == key(rule.preparation),
              ingredients == ingredientSet(rule.ingredients), grams <= limit else { return .differs }
        return .matches
    }

    // Check the total when the same food is split across two rows.
    static func check(_ food: MealFoodDraft, in meal: [MealFoodDraft], against rules: [MealPlanRule]) -> Result {
        let portions = meal.filter { key($0.name) == key(food.name) }
        var total = food
        let grams = portions.compactMap(\.grams)
        total.amount = grams.count == portions.count && portions.allSatisfy(\.canLog) ? grams.reduce(0, +) : nil
        return check(total, against: rules)
    }
}

@MainActor enum MealJournal {
    static func save(_ photo: PreparedPhoto, foods: [MealFoodDraft], timestamp: Date, context: ModelContext) throws {
        guard !foods.isEmpty, foods.allSatisfy(\.canLog),
              timestamp.timeIntervalSince1970.isFinite, timestamp <= Date() else { throw MealError.incomplete }
        let meal = MealPhoto(jpeg: photo.data)
        context.insert(meal)
        for food in foods {
            let entry = IntakeEntry(kind: .food, name: MealPlan.clean(food.name), amount: food.amount ?? 0, unit: food.unit, timestamp: timestamp)
            entry.mealPhotoID = meal.id
            entry.mealPreparation = MealPlan.clean(food.preparation)
            entry.mealIngredients = MealPlan.clean(food.ingredients)
            context.insert(entry)
        }
        do { try context.save() } catch { context.rollback(); throw error }
    }

    static func photo(for id: UUID, context: ModelContext) throws -> MealPhoto? {
        var descriptor = FetchDescriptor<MealPhoto>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    static func remove(_ entry: IntakeEntry, context: ModelContext) throws {
        if let id = entry.mealPhotoID {
            let entryID = entry.id
            let others = FetchDescriptor<IntakeEntry>(predicate: #Predicate {
                $0.mealPhotoID == id && $0.id != entryID
            })
            if try context.fetchCount(others) == 0, let photo = try photo(for: id, context: context) {
                context.delete(photo)
            }
        }
        context.delete(entry)
    }

    enum MealError: Error { case incomplete }
}
