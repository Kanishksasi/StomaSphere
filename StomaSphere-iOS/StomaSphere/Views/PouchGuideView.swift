import SwiftUI

struct PouchGuideView: View {
    let appliance: ApplianceSystem
    var body: some View {
        List {
            Section { Text(PouchGuideContent.introduction); Text("Placeholder illustrations · needs clinician review").font(.caption).foregroundStyle(Theme.muted) }
            if appliance == .closedEnd { Section { Text(PouchGuideContent.closedEnd).font(.subheadline) } }
            Section("Choose your construction") {
                ForEach(PouchGuideSystem.allCases) { system in
                    NavigationLink { PouchGuideSteps(system: system) } label: { HStack { Label(system.rawValue, systemImage: system == .twoPiece ? "rectangle.on.rectangle" : "rectangle"); if system == PouchGuideContent.initial(appliance) { Spacer(); Text("Your system").font(.caption).foregroundStyle(Theme.muted) } }.frame(minHeight: 44) }.accessibilityIdentifier("guide-" + system.rawValue)
                }
            }
            Section { Text(PouchGuideContent.caution).font(.subheadline) }
            Section("Sources") { SourceLabel(source: PouchGuideContent.pediatric); SourceLabel(source: PouchGuideContent.reference) }
        }.scrollContentBackground(.hidden).background(Theme.paper).navigationTitle("Pouch how-to").navigationBarTitleDisplayMode(.inline)
    }
}
struct PouchGuideSteps: View {
    let system: PouchGuideSystem
    @State private var index = 0
    private var steps: [PouchGuideStep] { PouchGuideContent.steps(system) }
    var body: some View {
        let step = steps[index]
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Step \(index + 1) of \(steps.count)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.forest).accessibilityIdentifier("guide-progress")
                VStack(spacing: 14) {
                    Image(systemName: step.symbol).font(.system(size: 64, weight: .light)).foregroundStyle(Theme.forest).accessibilityHidden(true)
                    Text("Placeholder illustration").font(.caption.weight(.semibold))
                    Text("Not a patient photo or a fitting diagram").font(.caption2).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, minHeight: 185).background(Theme.sage, in: RoundedRectangle(cornerRadius: 20))
                Text(step.title).font(.title2.bold()).accessibilityIdentifier("guide-step-title")
                Text(step.text).font(.body)
                if index == 0 { Text(PouchGuideContent.supplies).font(.subheadline).foregroundStyle(Theme.muted) }
                HStack(spacing: 16) {
                    Button("Back") { index -= 1 }.buttonStyle(CareButtonStyle(secondary: true)).disabled(index == 0).accessibilityIdentifier("guide-back")
                    if index < steps.count - 1 { Button("Next") { index += 1 }.buttonStyle(CareButtonStyle()).accessibilityIdentifier("guide-next") }
                    else { Text("Steps complete").font(.headline).foregroundStyle(Theme.forest).frame(maxWidth: .infinity).accessibilityIdentifier("guide-complete") }
                }
                Text("Reading the guide does not log an appliance change or use supplies. Record an actual change in Care.").font(.caption).foregroundStyle(Theme.muted)
                Text(PouchGuideContent.caution).font(.caption)
                ForEach(step.sources, id: \.id) { SourceLabel(source: $0) }
            }.padding(24).frame(maxWidth: 600).frame(maxWidth: .infinity)
        }.background(Theme.paper).navigationTitle(system.rawValue + " guide").navigationBarTitleDisplayMode(.inline)
    }
}
