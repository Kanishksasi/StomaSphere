import SwiftUI
import SwiftData

enum JournalItem: Identifiable {
    case intake(IntakeEntry), output(OutputEntry)
    var id: UUID { switch self { case .intake(let e): return e.id; case .output(let e): return e.id } }
    var timestamp: Date { switch self { case .intake(let e): return e.timestamp; case .output(let e): return e.timestamp } }
}
struct JournalView: View {
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Query(sort: \IntakeEntry.timestamp, order: .reverse) private var intakes: [IntakeEntry]
    @Query(sort: \OutputEntry.timestamp, order: .reverse) private var outputs: [OutputEntry]
    @State private var date = Date()
    @State private var filter = "All"
    @State private var route: EntryRoute?
    @State private var deleting: JournalItem?
    @State private var error: String?
    private var items: [JournalItem] {
        let i = intakes.filter { Calendar.current.isDate($0.timestamp, inSameDayAs: date) && (filter == "All" || filter == $0.kind.rawValue) }.map(JournalItem.intake)
        let o = outputs.filter { Calendar.current.isDate($0.timestamp, inSameDayAs: date) && (filter == "All" || filter == "Output") }.map(JournalItem.output)
        return (i + o).sorted { $0.timestamp > $1.timestamp }
    }
    var body: some View {
        List {
            Section {
                DatePicker("Your day", selection: $date, in: ...Date(), displayedComponents: .date)
                Picker("Entry type", selection: $filter) { ForEach(["All", "Food", "Fluid", "Output"], id: \.self) { Text($0) } }.pickerStyle(.segmented)
            }
            if items.isEmpty { Section { ContentUnavailableView("A fresh space for your day", systemImage: "list.bullet.clipboard", description: Text("Add a small check-in to start your record.")) } }
            ForEach(items) { item in
                Section {
                    Button { edit(item) } label: { row(item).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain)
                        .swipeActions { Button("Delete", role: .destructive) { deleting = item } }
                }
            }
            Section { Text("Tap an entry to edit. Swipe left to delete. Sample entries are included in totals.").font(.caption).foregroundStyle(Theme.muted) }
            Section { NavigationLink("Create a care report") { ReportView(profileID: profile.id) }.accessibilityIdentifier("journal-report") }
        }.scrollContentBackground(.hidden).background(Theme.paper).navigationTitle("Your daily log")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { PhotoJournalView(profile: profile) } label: { Image(systemName: "camera").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel("Stoma and skin photo journal").accessibilityIdentifier("journal-photos")
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Food", systemImage: "fork.knife") { route = .intake(kind: .food, entry: nil, name: "") }
                        Button("Meal photo", systemImage: "camera") { route = .mealPhoto }
                        Button("Fluid", systemImage: "drop") { route = .intake(kind: .fluid, entry: nil, name: "") }
                        Button("Output", systemImage: "list.clipboard") { route = .output(nil) }
                    } label: {
                        Image(systemName: "plus.circle.fill").font(.title2).frame(minWidth: 44, minHeight: 44)
                    }.accessibilityLabel("Add an entry")
                }
            }
            .sheet(item: $route) { EntrySheet(route: $0, profile: profile) }
            .alert("Delete this entry?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
                Button("Keep entry", role: .cancel) { deleting = nil }
                Button("Delete", role: .destructive) { [item = deleting] in if let item { remove(item) } }
            } message: {
                if case .intake(let entry) = deleting, entry.mealPhotoID != nil {
                    Text("Removing the last food from a meal also removes its photo.")
                } else {
                    Text("This removes it from this device and updates the daily totals.")
                }
            }
            .alert("Couldn’t save the change", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }
    @ViewBuilder private func row(_ item: JournalItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            switch item {
            case .intake(let e):
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: e.kind == .food ? "fork.knife" : "drop.fill").foregroundStyle(e.kind == .food ? Theme.forest : Theme.blue).frame(width: 24)
                    VStack(alignment: .leading, spacing: 6) { Text(e.name).font(.headline); Text("\(e.amount.careFormatted) \(e.unit) · \(e.timestamp.formatted(date: .omitted, time: .shortened))").font(.subheadline).foregroundStyle(Theme.muted) }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                if e.mealPhotoID != nil { Label("Meal photo", systemImage: "photo").font(.caption).foregroundStyle(Theme.muted) }
                if e.isSample { sampleBadge }
            case .output(let e):
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "list.clipboard").foregroundStyle(Theme.apricot).frame(width: 24)
                    VStack(alignment: .leading, spacing: 6) { Text("\(e.amountML.careFormatted) mL output").font(.headline); Text("\(e.consistency.rawValue) · \(e.colorRaw)").font(.subheadline).foregroundStyle(Theme.muted); Text("\(e.flowRaw) · \(e.timestamp.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(Theme.muted) }
                    Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                ForEach(e.flags) { flag in Label(flag.content.title, systemImage: "exclamationmark.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(flag.severity == .urgent ? .red : Theme.apricot) }
                Text(e.emptyingCount.map { "\($0) pouch emptyings" } ?? "Emptying frequency not recorded").font(.caption).foregroundStyle(Theme.muted)
                if !e.notes.isEmpty { Text(e.notes).font(.caption).foregroundStyle(Theme.muted) }
                if e.isSample { sampleBadge }
            }
        }.padding(.vertical, 8).accessibilityElement(children: .combine)
    }
    private var sampleBadge: some View { Text("Fictional sample").font(.caption2).foregroundStyle(Theme.forest).padding(.horizontal, 8).padding(.vertical, 4).background(Theme.sage, in: Capsule()) }
    private func edit(_ item: JournalItem) { switch item { case .intake(let e): route = .intake(kind: e.kind, entry: e, name: e.name); case .output(let e): route = .output(e) } }
    private func remove(_ item: JournalItem) {
        switch item { case .intake(let e):
            do { try MealJournal.remove(e, context: context) } catch {
                context.rollback(); self.error = "The entry was not deleted. Try again."; self.deleting = nil; return
            }
        case .output(let e):
            do { try PhotoJournalService.shared.deleteOutput(e, context: context) } catch { self.error = "The output was not deleted. Try again." }; self.deleting = nil; return
        }
        do { try context.save() } catch { context.rollback(); self.error = "The entry was not deleted. Try again." }
        self.deleting = nil
    }
}
