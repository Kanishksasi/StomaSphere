import SwiftUI
import SwiftData

struct CareScheduleForm: View {
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var preferences: [CarePreferences]
    @State private var values: [String: Int]
    @State private var enabled = true
    @State private var saving = false
    @State private var error: String?
    init(profile: CareProfile, schedules: [ApplianceSchedule]) {
        self.profile = profile
        _values = State(initialValue: Dictionary(uniqueKeysWithValues: schedules.map { ($0.key, $0.intervalValue) }))
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("\(profile.system.rawValue) system") {
                    ForEach(ApplianceRules.rules(for: profile.system)) { rule in
                        Picker(rule.item.name, selection: Binding(get: { values[rule.id] ?? rule.defaultValue }, set: { values[rule.id] = $0 })) {
                            ForEach(Array(rule.allowed), id: \.self) { Text(rule.intervalLabel($0)).tag($0) }
                        }.accessibilityIdentifier("interval-\(rule.item.rawValue)")
                        Text("Allowed: \(rule.rangeLabel). Needs clinician review.").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                Section { Toggle("Appliance & reorder reminders", isOn: $enabled).accessibilityIdentifier("care-reminders-enabled") } footer: { Text("Requires iOS permission. A logged change resets its next reminder. Missed changes remain due; notification delivery never records a change for you.") }
                Section { Text(ApplianceContent.scheduleNote).font(.subheadline); SourceLabel(source: ApplianceContent.source) }
                if let error { Section { Text(error).foregroundStyle(.red) } }
                Section { Button { Task { await save() } } label: { HStack { Spacer(); if saving { ProgressView() } else { Text("Save schedule").fontWeight(.semibold) }; Spacer() }.frame(minHeight: 44) }.disabled(saving).accessibilityIdentifier("save-care-schedule") }
            }.navigationTitle("Your change schedule").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) } }
                .onAppear { enabled = preferences.first?.notificationsEnabled ?? true; for rule in ApplianceRules.rules(for: profile.system) where values[rule.id] == nil { values[rule.id] = rule.defaultValue } }
                .interactiveDismissDisabled(saving)
        }
    }
    @MainActor private func save() async {
        saving = true; defer { saving = false }
        do { try CareStore.saveSchedule(profile: profile, values: values, enabled: enabled, context: context); await CareNotificationCoordinator.shared.refresh(profile: profile, context: context, requestPermission: enabled); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
struct SupplyCountForm: View {
    private enum Field: Hashable { case count, threshold }
    let item: SupplyItem
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var count: Int?
    @State private var threshold: Int?
    @State private var countedAt = Date()
    @State private var kind = StockCountKind.monthly
    @State private var error: String?
    @State private var saving = false
    @FocusState private var focusedField: Field?
    init(item: SupplyItem, profile: CareProfile, currentCount: Int?) { self.item = item; self.profile = profile; _count = State(initialValue: currentCount); _threshold = State(initialValue: item.lowThreshold) }
    var body: some View {
        NavigationStack {
            Form {
                Section(item.item.stockName) {
                    Picker("Entry type", selection: $kind) { ForEach(StockCountKind.allCases) { Text($0.rawValue).tag($0) } }
                    HStack { Text("On hand"); Spacer(); TextField("Count", value: $count, format: .number).keyboardType(.numberPad).focused($focusedField, equals: .count).multilineTextAlignment(.trailing).accessibilityIdentifier("supply-count") }
                    HStack { Text("Reorder alert at"); Spacer(); TextField("Threshold", value: $threshold, format: .number).keyboardType(.numberPad).focused($focusedField, equals: .threshold).multilineTextAlignment(.trailing).accessibilityIdentifier("supply-threshold") }
                    DatePicker("Counted at", selection: $countedAt, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                }
                Section { Text(ApplianceContent.stockNote).font(.subheadline); Text("At or below your threshold, an in-app banner appears and one local reorder reminder is queued when care notifications are enabled and permitted.").font(.caption).foregroundStyle(Theme.muted) }
                if let error { Section { Text(error).foregroundStyle(.red).accessibilityIdentifier("supply-error") } }
                Section { Button { Task { await save() } } label: { HStack { Spacer(); if saving { ProgressView() } else { Text("Save stock count").fontWeight(.semibold) }; Spacer() }.frame(minHeight: 44) }.disabled(saving).accessibilityIdentifier("save-supply-count") }
            }.navigationTitle("Count your supplies").navigationBarTitleDisplayMode(.inline)
                .scrollDismissesKeyboard(.interactively)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { focusedField = nil }.accessibilityIdentifier("dismiss-supply-keyboard")
                    }
                }.interactiveDismissDisabled(saving)
        }
    }
    @MainActor private func save() async {
        guard let count, let threshold else { error = "Enter an on-hand count and reorder threshold."; return }
        saving = true; defer { saving = false }
        do { try CareStore.count(item: item, count: count, threshold: threshold, at: countedAt, kind: kind, context: context); await CareNotificationCoordinator.shared.refresh(profile: profile, context: context); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
struct ChangeHistoryView: View {
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Query(sort: \ApplianceChange.timestamp, order: .reverse) private var changes: [ApplianceChange]
    @State private var editing: ApplianceChange?
    @State private var deleting: ApplianceChange?
    @State private var error: String?
    var body: some View {
        List {
            if changes.isEmpty { ContentUnavailableView("Your care history starts here", systemImage: "clock", description: Text("A logged change will appear here.")) }
            ForEach(changes) { entry in
                Button { editing = entry } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("\(entry.item.name) changed").font(.headline)
                        Text("\(entry.timestamp.formatted(date: .abbreviated, time: .shortened)) · \(entry.system.rawValue)").font(.caption).foregroundStyle(Theme.muted)
                        if entry.isSample { Text("Fictional sample").font(.caption2).foregroundStyle(Theme.forest) }
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).padding(.vertical, 6)
                }.buttonStyle(.plain).swipeActions { Button("Delete", role: .destructive) { deleting = entry } }
            }
            Section { Text("Tap to correct the item or time. Swipe to delete. Stock and next-due reminders are recalculated; newer on-hand counts remain authoritative.").font(.caption).foregroundStyle(Theme.muted) }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
        }.navigationTitle("Change history").background(Theme.paper)
            .sheet(item: $editing) { EditChangeForm(entry: $0, profile: profile) }
            .alert("Remove this change?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { entry in
                Button("Keep entry", role: .cancel) { deleting = nil }
                Button("Remove change", role: .destructive) { remove(entry) }
            } message: { _ in Text("Stock and next due will be recalculated from the remaining history.") }
    }
    private func remove(_ entry: ApplianceChange) {
        do { try CareStore.delete(entry, context: context); Task { await CareNotificationCoordinator.shared.refresh(profile: profile, context: context) } }
        catch { self.error = error.localizedDescription }
    }
}
struct EditChangeForm: View {
    let entry: ApplianceChange
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var item: CareItem
    @State private var timestamp: Date
    @State private var saving = false
    @State private var error: String?
    init(entry: ApplianceChange, profile: CareProfile) { self.entry = entry; self.profile = profile; _item = State(initialValue: entry.item); _timestamp = State(initialValue: entry.timestamp) }
    var body: some View {
        NavigationStack {
            Form {
                Section(entry.system.rawValue) {
                    Picker("Changed item", selection: $item) { ForEach(ApplianceRules.rules(for: entry.system)) { Text($0.item.name).tag($0.item) } }.accessibilityIdentifier("edit-care-item")
                    DatePicker("Changed at", selection: $timestamp, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                }
                Section { Text("Corrections update stock and the next reminder. For an incorrect appliance system, remove this entry and record it under the correct system.").font(.caption).foregroundStyle(Theme.muted) }
                if let error { Text(error).foregroundStyle(.red) }
                Button { Task { await save() } } label: { HStack { Spacer(); if saving { ProgressView() } else { Text("Save correction") }; Spacer() }.frame(minHeight: 44) }.disabled(saving).accessibilityIdentifier("save-change-correction")
            }.navigationTitle("Correct a change").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) } }.interactiveDismissDisabled(saving)
        }
    }
    @MainActor private func save() async {
        saving = true; defer { saving = false }
        do { try CareStore.edit(entry, item: item, at: timestamp, context: context); await CareNotificationCoordinator.shared.refresh(profile: profile, context: context); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
