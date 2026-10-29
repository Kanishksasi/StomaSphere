import SwiftUI
import SwiftData

struct SettingsView: View {
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Query private var intakes: [IntakeEntry]
    @Query private var outputs: [OutputEntry]
    @State private var nickname = ""
    @State private var ostomy = OstomyType.ileostomy
    @State private var system = ApplianceSystem.twoPiece
    @State private var usePersonalRange = false
    @State private var lower: Double?
    @State private var upper: Double?
    @State private var reminders = false
    @State private var minutes: [Int] = []
    @State private var saving = false
    @State private var status: String?
    @State private var permissionDenied = false
    @State private var demoAction: String?
    @State private var loaded = false
    var body: some View {
        Form {
            Section("Your care space") {
                TextField("Nickname (optional)", text: $nickname)
                Picker("Ostomy type", selection: $ostomy) { ForEach(OstomyType.allCases) { Text($0.rawValue).tag($0) } }
                Picker("Appliance system", selection: $system) { ForEach(ApplianceSystem.allCases) { Text($0.rawValue).tag($0) } }.accessibilityIdentifier("settings-system")
                Text("Changing system starts its care schedules from now. Previous change history and stock are kept.").font(.caption).foregroundStyle(Theme.muted)
            }
            Section {
                Toggle("Use a range from your care team", isOn: $usePersonalRange)
                if usePersonalRange {
                    HStack { Text("Lower (mL / day)"); Spacer(); TextField("Lower", value: $lower, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    HStack { Text("Upper (mL / day)"); Spacer(); TextField("Upper", value: $upper, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                }
            } header: { Text("A personal plan") } footer: { Text(ClinicalContent.pediatricCaveat) }
            Section {
                Toggle("Daily logging reminders", isOn: $reminders)
                if reminders {
                    ForEach(minutes.indices, id: \.self) { index in
                        DatePicker("Check-in \(index + 1)", selection: timeBinding(index), displayedComponents: .hourAndMinute)
                    }.onDelete { minutes.remove(atOffsets: $0) }
                    if minutes.count < 8 { Button("Add a time", systemImage: "plus.circle") { let next = (minutes.last ?? 480) + 60; minutes.append(next % 1440) }.frame(minHeight: 32) }
                    Text("Swipe a time to remove it. Save to apply.").font(.caption).foregroundStyle(Theme.muted)
                }
                if permissionDenied { Button("Open iOS notification settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } } }
            } header: { Text("A little nudge") } footer: { Text("Reminders are local notifications at your selected times, even when the app is closed. Notification text contains no health details. iOS notification permissions and Focus settings affect delivery.") }
            Section {
                Button { Task { await save() } } label: { HStack { Spacer(); if saving { ProgressView() } else { Text("Save preferences").fontWeight(.semibold) }; Spacer() }.frame(minHeight: 44) }.disabled(saving).accessibilityIdentifier("save-settings")
                if let status { Text(status).font(.caption).foregroundStyle(permissionDenied ? Theme.apricot : Theme.forest).accessibilityIdentifier("settings-status") }
            }
            if ReleaseScope.experimentalFeatures { Section { NavigationLink("AI guidance & privacy") { GuidanceSettingsView() }.accessibilityIdentifier("guidance-settings") } }
            Section("Production scope") { Text(ReleaseScope.aiDisclosure).font(.subheadline) }
            Section("Family extras") {
                NavigationLink("Little wins & play timer") { RewardsView(profile: profile) }.accessibilityIdentifier("settings-rewards")
                if ReleaseScope.experimentalFeatures { NavigationLink("Pouch how-to") { PouchGuideView(appliance: profile.system) }.accessibilityIdentifier("settings-guide") }
            }
            Section("Prototype & sample data") {
                Text(profile.isDemo ? "Sample data is included in your care space." : "Your care space has no automatically added samples.").font(.caption).foregroundStyle(Theme.muted)
                Button("Load fictional sample entries") { demoAction = "load" }.disabled(saving || intakes.contains(where: \.isSample) || outputs.contains(where: \.isSample))
                Button("Remove fictional sample entries", role: .destructive) { demoAction = "remove" }.disabled(saving || (!intakes.contains(where: \.isSample) && !outputs.contains(where: \.isSample)))
                Text("Sample controls affect only labeled samples. Your own entries are kept.").font(.caption).foregroundStyle(Theme.muted)
            }
            Section { NavigationLink("Privacy, recovery & deletion") { PrivacyView() }.accessibilityIdentifier("privacy-settings") }
            Section("About your notebook") {
                Text(ClinicalContent.disclaimer).font(.subheadline)
                Label("On-device SwiftData. CloudKit disabled.", systemImage: "lock.shield").font(.caption)
                Text("No accounts, analytics, or cloud sync. The app’s store is excluded from device backups. Device access controls still matter; use fictional data for student demos.").font(.caption).foregroundStyle(Theme.muted)
                Text("Phase 6 of 6 · Optional family rewards, parent controls and educational pouch guides.").font(.caption).foregroundStyle(Theme.muted)
                ForEach(ClinicalContent.sources, id: \.id) { SourceLabel(source: $0) }
            }
        }.scrollContentBackground(.hidden).background(Theme.paper).navigationTitle("Make it yours")
            .onAppear { if !loaded { load(); loaded = true } }
            .confirmationDialog(demoAction == "load" ? "Add fictional sample entries?" : "Remove all labeled sample entries?", isPresented: Binding(get: { demoAction != nil }, set: { if !$0 { demoAction = nil } }), titleVisibility: .visible) {
                Button(demoAction == "load" ? "Add samples" : "Remove samples", role: demoAction == "remove" ? .destructive : nil) { [action = demoAction] in manageDemo(action) }
                Button("Cancel", role: .cancel) { demoAction = nil }
            } message: { Text("Your own entries will be kept. Samples are included in totals and charts until removed.") }
    }
    private func load() { nickname = profile.nickname; ostomy = profile.ostomy; system = profile.system; usePersonalRange = profile.personalLower != nil; lower = profile.personalLower; upper = profile.personalUpper; reminders = profile.remindersEnabled; minutes = profile.reminderMinutes }
    private func timeBinding(_ index: Int) -> Binding<Date> {
        Binding(get: { guard minutes.indices.contains(index) else { return Date() }; return Calendar.current.date(bySettingHour: minutes[index] / 60, minute: minutes[index] % 60, second: 0, of: Date()) ?? Date() }, set: { date in guard minutes.indices.contains(index) else { return }; let c = Calendar.current.dateComponents([.hour, .minute], from: date); minutes[index] = (c.hour ?? 0) * 60 + (c.minute ?? 0) })
    }
    @MainActor private func save() async {
        status = nil; permissionDenied = false
        guard !usePersonalRange || (lower != nil && upper != nil && CareRules.validPersonalRange(lower: lower, upper: upper)) else { status = "Enter a valid provider-set range: a lower value of zero or more and an upper value greater than the lower (up to 100,000)."; return }
        let times = CareRules.normalizedReminders(minutes.compactMap { ReminderTime(hour: $0 / 60, minute: $0 % 60) })
        guard !reminders || !times.isEmpty else { status = "Add at least one reminder time, or turn reminders off."; return }
        saving = true
        defer { saving = false; Task { await CareNotificationCoordinator.shared.refresh(profile: profile, context: context) } }
        profile.nickname = String(nickname.prefix(30)); profile.ostomy = ostomy; profile.system = system
        profile.personalLower = usePersonalRange ? lower : nil; profile.personalUpper = usePersonalRange ? upper : nil
        profile.reminderMinutes = times.map(\.minuteOfDay); profile.remindersEnabled = reminders
        do { try CareStore.prepare(profile: profile, context: context); try context.save() } catch { context.rollback(); status = "Preferences couldn’t be saved. Please try again."; return }
        do {
            let allowed = try await ReminderService.shared.apply(enabled: reminders, times: times)
            if !allowed {
                _ = try await ReminderService.shared.apply(enabled: false, times: [])
                profile.remindersEnabled = false; try context.save(); reminders = false; permissionDenied = true
                status = "Care details saved. Notifications are not allowed; enable them in iOS Settings, then turn reminders on again."
            } else { minutes = times.map(\.minuteOfDay); status = AppRuntime.isolatedDemo ? "Saved. Demo reminders are simulated; device notifications are unchanged." : reminders ? "Saved. Your daily reminders are scheduled." : "Saved. Logging reminders are off." }
        } catch {
            profile.remindersEnabled = false; reminders = false
            do { try context.save(); status = "Care details saved, but reminders couldn’t be scheduled. Try enabling them again." }
            catch { context.rollback(); status = "Reminder setup failed. Check iOS notification settings and try saving again." }
        }
    }
    private func manageDemo(_ action: String?) {
        guard let action else { return }
        defer { demoAction = nil }
        if action == "load" { DemoData.insert(into: context); profile.isDemo = true }
        else { intakes.filter(\.isSample).forEach(context.delete); outputs.filter(\.isSample).forEach(context.delete); profile.isDemo = false }
        do { try context.save(); status = "Sample data updated. Your own entries were kept." } catch { context.rollback(); status = "Sample data couldn’t be updated. Try again." }
    }
}
