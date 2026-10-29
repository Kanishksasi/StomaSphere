import SwiftUI

struct FoodGuideView: View {
    let profile: CareProfile
    @State private var search = ""
    @State private var route: EntryRoute?
    private var foods: [FoodReference] { ClinicalContent.foods.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.effect.localizedCaseInsensitiveContains(search) } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CareCard {
                    Label("A starting point, not a safe-food list", systemImage: "leaf").font(.headline)
                    Text(ClinicalContent.foodCaveat).font(.subheadline).foregroundStyle(Theme.muted)
                    SourceLabel(source: ClinicalContent.uoaa)
                }
                if foods.isEmpty { ContentUnavailableView.search(text: search) }
                ForEach(foods) { food in
                    CareCard {
                        HStack(alignment: .top, spacing: 16) {
                            Text(food.symbol).font(.largeTitle).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 6) { Text(food.name).font(.system(.title3, design: .rounded, weight: .bold)); Text(food.effect).font(.subheadline).foregroundStyle(food.caution ? Theme.apricot : Theme.forest) }
                        }
                        Text(food.reviewLabel).font(.caption).foregroundStyle(Theme.muted)
                        Button { route = .intake(kind: .food, entry: nil, name: food.name) } label: { Label("Add to food log", systemImage: "plus.circle").frame(minHeight: 32) }
                    }
                }
                LocalOnlyFooter()
            }.padding(20).frame(maxWidth: 650).frame(maxWidth: .infinity)
        }.background(Theme.paper).navigationTitle("Your food guide")
            .searchable(text: $search, prompt: "Search foods or effects")
            .sheet(item: $route) { EntrySheet(route: $0, profile: profile) }
    }
}
