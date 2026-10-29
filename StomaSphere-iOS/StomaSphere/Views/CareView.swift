import SwiftUI
import SwiftData

struct CareHomePanel: View {
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Query private var schedules: [ApplianceSchedule]
    @Query private var supplies: [SupplyItem]
    @Query private var counts: [SupplyCount]
    @Query private var changes: [ApplianceChange]
    @State private var busy = false
    @State private var status: String?
    var body: some View {
        CareCard {
            HStack { Text("Your appliance care").font(.headline); Spacer(); NavigationLink { CareView(profile: profile) } label: { Text("Manage").font(.subheadline) } }
            ForEach(ApplianceRules.rules(for: profile.system)) { rule in
                if let schedule = schedules.first(where: { $0.key == rule.id }) {
                    ScheduleSummary(schedule: schedule, changes: changes)
                    Button { record(rule) } label: { Label("I changed my \(rule.item.name.lowercased())", systemImage: "checkmark.circle").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
                        .disabled(busy).accessibilityIdentifier("home-change-\(rule.item.rawValue)")
                }
            }
            ForEach(supplies.filter { $0.system == profile.system && $0.stock(counts: counts, changes: changes).isLow }) { item in
                LowStockBanner(item: item, status: item.stock(counts: counts, changes: changes))
            }
            if let status { Text(status).font(.caption).foregroundStyle(Theme.forest).accessibilityIdentifier("home-care-status") }
        }
    }
    private func record(_ rule: ApplianceRule) {
        busy = true
        do {
            try CareStore.record(system: profile.system, item: rule.item, at: Date(), context: context)
            status = "\(rule.item.name) changed. One item used; next due updated."
            Task { await CareNotificationCoordinator.shared.refresh(profile: profile, context: context); busy = false }
        } catch { status = error.localizedDescription; busy = false }
    }
}
struct ScheduleSummary: View {
    let schedule: ApplianceSchedule
    let changes: [ApplianceChange]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(schedule.item.name).font(.subheadline.weight(.semibold))
            if let last = schedule.lastChange(changes) { Text("Last changed: \(last.at.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(Theme.muted) }
            else { Text("No change logged since setup.").font(.caption).foregroundStyle(Theme.muted) }
            if let due = try? schedule.nextDue(changes) {
                TimelineView(.periodic(from: Date(), by: 60)) { timeline in
                    Text("\(due <= timeline.date ? "Due now · was due" : "Next due:") \(due.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption.weight(.medium)).foregroundStyle(due <= timeline.date ? Theme.apricot : Theme.forest)
                }
            }
            if schedule.lastChange(changes) == nil { Text("Based on schedule setup: \(schedule.startedAt.formatted(date: .abbreviated, time: .shortened)).").font(.caption2).foregroundStyle(Theme.muted) }
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}
struct LowStockBanner: View {
    let item: SupplyItem
    let status: StockStatus
    var body: some View {
        Label((status.count ?? 0) < 0 ? "\(item.item.stockName): supply count needs correction. Log changes as needed and recount supplies." : "\(item.item.stockName): \(status.count ?? 0) left. Time to reorder (alert at \(status.threshold)).", systemImage: "shippingbox")
            .font(.subheadline).foregroundStyle(Theme.apricot).padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.apricot.opacity(0.09), in: RoundedRectangle(cornerRadius: 13)).accessibilityIdentifier("low-stock-\(item.item.rawValue)")
    }
}
struct CareView: View {
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Query private var schedules: [ApplianceSchedule]
    @Query private var supplies: [SupplyItem]
    @Query private var counts: [SupplyCount]
    @Query(sort: \ApplianceChange.timestamp, order: .reverse) private var changes: [ApplianceChange]
    @State private var scheduleSheet = false
    @State private var countItem: SupplyItem?
    @State private var busy = false
    @State private var status: String?
    private var active: [SupplyItem] { supplies.filter { $0.system == profile.system }.sorted { $0.item.rawValue < $1.item.rawValue } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("One less thing to keep in your head.").foregroundStyle(Theme.muted)
                if ReleaseScope.experimentalFeatures { NavigationLink { PouchGuideView(appliance: profile.system) } label: { Label("Pouch how-to", systemImage: "book.closed").frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(CareButtonStyle(secondary: true)).accessibilityIdentifier("care-guide") }
                CareCard {
                    HStack { Text("\(profile.system.rawValue) care").font(.headline); Spacer(); Button("Schedule") { scheduleSheet = true }.frame(minHeight: 44).accessibilityIdentifier("care-schedule") }
                    ForEach(ApplianceRules.rules(for: profile.system)) { rule in
                        if let schedule = schedules.first(where: { $0.key == rule.id }) {
                            ScheduleSummary(schedule: schedule, changes: changes)
                            Text(rule.intervalLabel(schedule.intervalValue)).font(.caption).foregroundStyle(Theme.muted)
                            Button { record(rule) } label: { Label("I changed my \(rule.item.name.lowercased())", systemImage: "checkmark.circle").frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(CareButtonStyle(secondary: true)).disabled(busy).accessibilityIdentifier("care-change-\(rule.item.rawValue)")
                        }
                    }
                    if let status { Text(status).font(.caption).foregroundStyle(Theme.forest).accessibilityIdentifier("care-status") }
                    NavigationLink("View & correct change history") { ChangeHistoryView(profile: profile) }.font(.subheadline).frame(minHeight: 44).accessibilityIdentifier("care-history")
                }
                ForEach(active) { item in
                    let stock = item.stock(counts: counts, changes: changes)
                    CareCard {
                        Label(item.item.stockName, systemImage: item.item.symbol).font(.headline)
                        Text(stock.count.map { $0 < 0 ? "Recount needed (\($0) discrepancy)" : "\($0) remaining" } ?? "Not counted yet").font(.system(.title2, design: .rounded, weight: .bold)).accessibilityIdentifier("stock-\(item.item.rawValue)")
                        Text("Reorder alert at \(item.lowThreshold)").font(.caption).foregroundStyle(Theme.muted)
                        if stock.isLow { LowStockBanner(item: item, status: stock) }
                        if let monthly = counts.filter({ $0.supplyKey == item.key && $0.kindRaw == StockCountKind.monthly.rawValue }).max(by: { $0.countedAt < $1.countedAt }) {
                            Text("Monthly count: \(monthly.count) on \(monthly.countedAt.formatted(date: .abbreviated, time: .shortened)).\(monthly.isSample ? " Fictional sample." : "")").font(.caption).foregroundStyle(Theme.muted)
                        } else { Text("No monthly count recorded yet.").font(.caption).foregroundStyle(Theme.muted) }
                        Button(stock.count == nil ? "Add monthly count" : "Update stock & threshold") { countItem = item }.buttonStyle(CareButtonStyle(secondary: true)).accessibilityIdentifier("count-\(item.item.rawValue)")
                    }
                }
                if !counts.filter({ active.map(\.key).contains($0.supplyKey) }).isEmpty {
                    DisclosureGroup("Supply count history") {
                        ForEach(counts.filter { active.map(\.key).contains($0.supplyKey) }.sorted { $0.countedAt > $1.countedAt }) { count in
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(active.first(where: { $0.key == count.supplyKey })?.item.stockName ?? "Supplies"): \(count.count)").font(.subheadline)
                                Text("\(count.kindRaw) · \(count.countedAt.formatted(date: .abbreviated, time: .shortened))\(count.isSample ? " · Sample" : "")").font(.caption).foregroundStyle(Theme.muted)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                        }
                    }.font(.subheadline)
                }
                CareCard {
                    Label("Local reminders", systemImage: "bell").font(.headline)
                    if AppRuntime.isolatedDemo { Text("Demo reminders are simulated. Device notifications are unchanged.").font(.caption).foregroundStyle(Theme.muted) }
                    if let message = CareNotificationCoordinator.shared.message { Text(message).font(.caption).foregroundStyle(Theme.muted) }
                    Button("Allow care notifications") { Task { await enableNotifications() } }.frame(minHeight: 44).disabled(busy)
                    Button("iOS notification settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.font(.caption).frame(minHeight: 44)
                    Text("Appliance and reorder reminders are separate from food/output reminders. Toggle them in Schedule. In-app due dates and low-stock banners work without notification permission.").font(.caption).foregroundStyle(Theme.muted)
                }
                Text("You can log a change even when supply counts are unknown or inaccurate. Recount supplies to correct discrepancies.").font(.caption).foregroundStyle(Theme.muted)
                Text(ApplianceContent.stockNote).font(.caption).foregroundStyle(Theme.muted)
                SourceLabel(source: ApplianceContent.source)
                LocalOnlyFooter()
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(Theme.paper).navigationTitle("Supplies & care")
            .sheet(isPresented: $scheduleSheet) { CareScheduleForm(profile: profile, schedules: schedules) }
            .sheet(item: $countItem) { SupplyCountForm(item: $0, profile: profile, currentCount: $0.stock(counts: counts, changes: changes).count) }
            .task { await refresh() }
    }
    private func record(_ rule: ApplianceRule) {
        busy = true
        do {
            try CareStore.record(system: profile.system, item: rule.item, at: Date(), context: context)
            status = "\(rule.item.name) changed. One item used; next due updated."
            Task { await CareNotificationCoordinator.shared.refresh(profile: profile, context: context); busy = false }
        } catch { status = error.localizedDescription; busy = false }
    }
    @MainActor private func enableNotifications() async {
        busy = true; defer { busy = false }
        do {
            let values = Dictionary(uniqueKeysWithValues: ApplianceRules.rules(for: profile.system).map { rule in (rule.id, schedules.first(where: { $0.key == rule.id })?.intervalValue ?? rule.defaultValue) })
            try CareStore.saveSchedule(profile: profile, values: values, enabled: true, context: context)
            await CareNotificationCoordinator.shared.refresh(profile: profile, context: context, requestPermission: true)
        } catch { status = error.localizedDescription }
    }
    private func refresh() async {
        do { try CareStore.bootstrap(profile: profile, context: context); await CareNotificationCoordinator.shared.refresh(profile: profile, context: context) }
        catch { status = "Care setup couldn’t be saved. Try opening Care again." }
    }
}
