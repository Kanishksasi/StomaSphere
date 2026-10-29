import SwiftUI
import SwiftData

struct RootView: View {
    @Query private var profiles: [CareProfile]
    var body: some View {
        Group {
            if NotebookDeletion.shared.pending { DeletionRecoveryView() }
            else if let profile = profiles.first, profile.completedOnboarding { MainTabs(profile: profile) }
            else { OnboardingView() }
        }.preferredColorScheme(.light)
    }
}
struct MainTabs: View {
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var careError: String?
    var body: some View {
        TabView {
            NavigationStack { TodayView(profile: profile) }.tabItem { Label("Today", systemImage: "sun.max") }
            NavigationStack { JournalView(profile: profile) }.tabItem { Label("Journal", systemImage: "list.bullet.rectangle") }
            NavigationStack { CareView(profile: profile) }.tabItem { Label("Care", systemImage: "shippingbox") }
            if ReleaseScope.experimentalFeatures { NavigationStack { FoodGuideView(profile: profile) }.tabItem { Label("Food guide", systemImage: "carrot") } }
            NavigationStack { SettingsView(profile: profile) }.tabItem { Label("Settings", systemImage: "slider.horizontal.3") }
        }.task(id: profile.systemRaw) { await refreshCare() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refreshCare() } } }
            .onChange(of: scenePhase) { _, phase in if phase != .active { ParentGate.shared.lock() } }
            .alert("Care setup couldn’t be saved", isPresented: Binding(get: { careError != nil }, set: { if !$0 { careError = nil } })) { Button("OK") { careError = nil } } message: { Text(careError ?? "") }
    }
    @MainActor private func refreshCare() async {
        do { try CareStore.bootstrap(profile: profile, context: context); PhotoJournalService.shared.reconcile(context: context); ReportService.shared.cleanup(); await CareNotificationCoordinator.shared.refresh(profile: profile, context: context); await GameTimerNotifications.shared.refresh(profile: profile.id, context: context) }
        catch { careError = "Food and output tracking are still available. Open Care to retry setup." }
    }
}
struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [CareProfile]
    @State private var step = 0
    @State private var nickname = ""
    @State private var ostomy = OstomyType.ileostomy
    @State private var system = ApplianceSystem.twoPiece
    @State private var acknowledged = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    BrandMark().padding(.top, 20)
                    if step == 0 {

                        Text("A little support.\nEvery day.").font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                        Text("A calm space for your family to track food, fluids, and ostomy output. One small check-in at a time.").foregroundStyle(Theme.muted)
                        CareCard {
                            Label("Before we begin", systemImage: "heart.text.clipboard").font(.headline)
                            Text(ClinicalContent.disclaimer).font(.subheadline).foregroundStyle(Theme.muted)
                            Text("Photos stay local unless you choose to export them. Barcode lookup sends the product code to Open Food Facts only when you request it. No cloud backup or caregiver sync is included.").font(.caption).foregroundStyle(Theme.muted)
                        }
                        Toggle("I understand this is an educational prototype.", isOn: $acknowledged).font(.subheadline).accessibilityIdentifier("onboarding-consent")
                        Button("Let’s begin") { step = 1 }.buttonStyle(CareButtonStyle()).disabled(!acknowledged).accessibilityIdentifier("onboarding-begin")
                    } else {
                        Text("Make it your space.").font(.system(.largeTitle, design: .rounded, weight: .bold))
                        Text("You can change these details later.").foregroundStyle(Theme.muted)
                        CareCard {
                            TextField("Nickname (optional)", text: $nickname).textContentType(.nickname).textInputAutocapitalization(.words).accessibilityIdentifier("onboarding-name")
                            Divider()
                            Text("Ostomy type").font(.headline)
                            Picker("Ostomy type", selection: $ostomy) { ForEach(OstomyType.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                            Text("Appliance system").font(.headline).padding(.top, 8)
                            ForEach(ApplianceSystem.allCases) { item in
                                Button { system = item } label: { HStack { Text(item.rawValue); Spacer(); Image(systemName: system == item ? "checkmark.circle.fill" : "circle") }.padding(.vertical, 12) }.foregroundStyle(system == item ? Theme.forest : Theme.muted)
                            }
                        }
                        Text("A pediatric care plan is individual. The app’s reference ranges are not goals for your child.").font(.caption).foregroundStyle(Theme.muted)
                        if let error { Text(error).foregroundStyle(.red).font(.caption) }
                        Button("Open my care space") { finish(demo: false) }.buttonStyle(CareButtonStyle()).accessibilityIdentifier("onboarding-finish")
                        Button("Explore with sample data") { finish(demo: true) }.buttonStyle(CareButtonStyle(secondary: true)).accessibilityIdentifier("onboarding-demo")
                        Button("Back") { step = 0 }.frame(maxWidth: .infinity, minHeight: 44)
                    }
                    LocalOnlyFooter()
                }.padding(24).frame(maxWidth: 540).frame(maxWidth: .infinity)
            }.background(Theme.paper).toolbar(.hidden, for: .navigationBar)
        }
    }
    private func finish(demo: Bool) {
        let profile = profiles.first ?? CareProfile()
        if profiles.isEmpty { context.insert(profile) }
        profile.nickname = String(nickname.prefix(30)); profile.ostomy = ostomy; profile.system = system
        profile.isDemo = demo; profile.completedOnboarding = true
        if demo { DemoData.insert(into: context) }
        do { try context.save() } catch { context.rollback(); self.error = "Your setup couldn’t be saved. Please try again." }
    }
}
