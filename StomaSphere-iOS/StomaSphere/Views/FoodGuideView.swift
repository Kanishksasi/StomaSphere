import SwiftUI

struct FoodGuideView: View {
    let profile: CareProfile
    @State private var search = ""
    @State private var route: EntryRoute?

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        List {
            if query.isEmpty {
                Section {
                    Button("Log a meal photo", systemImage: "camera") { route = .mealPhoto }
                        .accessibilityIdentifier("open-meal-photo")
                    NavigationLink("Food care plan") { MealPlanView(profileID: profile.id) }
                        .accessibilityIdentifier("open-meal-plan")
                }
                Section {
                    Text("Follow your child’s care plan when choosing foods. Tap a food to start a log entry.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
                Section("Browse by food group") {
                    ForEach(WholeFoodCatalog.groups) { group in
                        NavigationLink { WholeFoodGroupView(group: group, profile: profile) } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(group.name).font(.headline)
                                    Text(group.foods.prefix(2).map(\.name).joined(separator: ", "))
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.muted)
                                }
                            } icon: {
                                Image(systemName: group.symbol)
                                    .foregroundStyle(Theme.forest)
                                    .accessibilityHidden(true)
                            }
                            .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("whole-food-group-\(group.id)")
                    }
                }
                Section("Ostomy nutrition resources") {
                    ForEach(WholeFoodCatalog.sources, id: \.id) { source in
                        SourceLabel(source: source)
                    }
                }
            } else {
                let matches = WholeFoodCatalog.groups.compactMap { group -> WholeFoodGroup? in
                    let foods = group.foods.filter { $0.matches(query) }
                    guard !foods.isEmpty else { return nil }
                    return WholeFoodGroup(id: group.id, name: group.name, symbol: group.symbol, foods: foods)
                }
                if matches.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
                ForEach(matches) { group in
                    Section(group.name) {
                        WholeFoodRows(foods: group.foods, route: $route)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle("Whole foods")
        .searchable(text: $search, prompt: "Search foods or preparations")
        .sheet(item: $route) { EntrySheet(route: $0, profile: profile) }
    }
}

private struct WholeFoodGroupView: View {
    let group: WholeFoodGroup
    let profile: CareProfile
    @State private var route: EntryRoute?

    var body: some View {
        List {
            WholeFoodRows(foods: group.foods, route: $route)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $route) { EntrySheet(route: $0, profile: profile) }
    }
}

private struct WholeFoodRows: View {
    let foods: [WholeFood]
    @Binding var route: EntryRoute?

    var body: some View {
        ForEach(foods) { food in
            Button {
                route = .intake(kind: .food, entry: nil, name: food.logName)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(food.name).font(.headline).foregroundStyle(Theme.ink)
                        Text(food.preparation).font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Image(systemName: "plus.circle").foregroundStyle(Theme.forest).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Log \(food.name)")
            .accessibilityHint(food.preparation)
            .accessibilityIdentifier("log-whole-food-\(food.id)")
        }
    }
}

struct WholeFoodMenu: View {
    let select: (WholeFood) -> Void

    var body: some View {
        Menu("Choose from Foods") {
            ForEach(WholeFoodCatalog.groups) { group in
                Menu(group.name) {
                    ForEach(group.foods) { food in
                        Button(food.name) { select(food) }
                    }
                }
            }
        }
    }
}
