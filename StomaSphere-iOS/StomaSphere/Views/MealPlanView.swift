import SwiftData
import SwiftUI

struct MealPlanView: View {
    let profileID: UUID
    @Environment(\.modelContext) private var context
    @Query private var rules: [MealPlanRule]
    @State private var editor: Editor?
    @State private var saveFailed = false

    init(profileID: UUID) {
        self.profileID = profileID
        _rules = Query(filter: #Predicate { $0.profileID == profileID }, sort: \MealPlanRule.food)
    }

    var body: some View {
        List {
            Section {
                Text("Record the food instructions your care team provided. StomaSphere compares meal details with these recorded rules.")
                    .foregroundStyle(Theme.muted)
            }
            Section("Food rules") {
                if rules.isEmpty { Text("No food rules recorded").foregroundStyle(Theme.muted) }
                ForEach(rules) { rule in
                    let details = rule.avoid ? "Avoid" : "\(rule.preparation) · up to \((rule.maximumGrams ?? 0).careFormatted) g"
                    Button {
                        editor = .edit(rule)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rule.food)
                            Text(details)
                                .font(.subheadline).foregroundStyle(Theme.muted)
                        }
                    }
                    .accessibilityLabel(rule.food)
                    .accessibilityValue(details)
                    .accessibilityIdentifier("meal-rule-row")
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            context.delete(rule)
                            do { try context.save() } catch { context.rollback(); saveFailed = true }
                        }
                    }
                }
                Button("Add food rule", systemImage: "plus") { editor = .add }
                    .accessibilityIdentifier("add-meal-rule")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle("Food care plan")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editor) { route in
            MealRuleEditor(profileID: profileID, existing: route.rule, rules: rules)
        }
        .alert("Couldn’t delete the rule", isPresented: $saveFailed) { Button("OK", role: .cancel) {} }
    }

    private enum Editor: Identifiable {
        case add
        case edit(MealPlanRule)

        var rule: MealPlanRule? { if case .edit(let rule) = self { rule } else { nil } }
        var id: String { rule?.id.uuidString ?? "new" }
    }
}

private struct MealRuleEditor: View {
    let profileID: UUID
    let existing: MealPlanRule?
    let rules: [MealPlanRule]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editingLimit: Bool
    @State private var food: String
    @State private var avoid: Bool
    @State private var preparation: String
    @State private var ingredients: String
    @State private var maximumGrams: Double?
    @State private var saveFailed = false

    init(profileID: UUID, existing: MealPlanRule?, rules: [MealPlanRule]) {
        self.profileID = profileID
        self.existing = existing
        self.rules = rules
        _food = State(initialValue: existing?.food ?? "")
        _avoid = State(initialValue: existing?.avoid ?? false)
        _preparation = State(initialValue: existing?.preparation ?? "")
        _ingredients = State(initialValue: existing?.ingredients ?? "")
        _maximumGrams = State(initialValue: existing?.maximumGrams)
    }

    private var duplicate: Bool {
        rules.contains { $0.id != existing?.id && MealPlan.key($0.food) == MealPlan.key(food) }
    }

    private var valid: Bool {
        MealPlan.validName(food) && !duplicate && (avoid || (
            MealPlan.validName(preparation) && !MealPlan.ingredientSet(ingredients).isEmpty
                && (maximumGrams.map { CareRules.validAmount($0, output: false) } ?? false)
        ))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Food name", text: $food).accessibilityIdentifier("meal-rule-food")
                    WholeFoodMenu { option in food = option.name }
                    Toggle("Care team says to avoid", isOn: $avoid)
                        .accessibilityIdentifier("meal-rule-avoid")
                    if !avoid {
                        TextField("Specified preparation", text: $preparation)
                        TextField("Ingredients, separated by commas", text: $ingredients, axis: .vertical)
                        TextField("Maximum per meal (g)", value: $maximumGrams, format: .number)
                            .keyboardType(.decimalPad).focused($editingLimit)
                    }
                } footer: {
                    Text("Use a separate rule for each food. A portion rule compares the preparation, full ingredient list and amount entered.")
                }
                if duplicate { Text("A rule already exists for this food.").foregroundStyle(.red) }
                if saveFailed { Text("Couldn’t save this rule. Try again.").foregroundStyle(.red) }
            }
            .navigationTitle(existing == nil ? "Add food rule" : "Edit food rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!valid).accessibilityIdentifier("save-meal-rule")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    if editingLimit {
                        Spacer()
                        Button("Done") { editingLimit = false }
                    }
                }
            }
        }
    }

    private func save() {
        guard valid else { return }
        let cleanName = MealPlan.clean(food)
        let method = avoid ? "" : MealPlan.clean(preparation)
        let list = avoid ? "" : MealPlan.clean(ingredients)
        let limit = avoid ? nil : maximumGrams
        if let existing {
            existing.food = cleanName
            existing.avoid = avoid
            existing.preparation = method
            existing.ingredients = list
            existing.maximumGrams = limit
        } else {
            context.insert(MealPlanRule(profileID: profileID, food: cleanName, avoid: avoid, preparation: method, ingredients: list, maximumGrams: limit))
        }
        do { try context.save(); dismiss() } catch { context.rollback(); saveFailed = true }
    }
}
