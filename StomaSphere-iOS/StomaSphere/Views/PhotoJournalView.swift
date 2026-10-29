import SwiftUI
import SwiftData

struct PhotoRoute: Identifiable, Hashable { let id: UUID }
struct PhotoComparisonRoute: Identifiable { let id = UUID(); let ids: [UUID]; let kind: PhotoKind }
struct PhotoJournalView: View {
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Query private var entries: [PhotoEntry]
    @State private var kind = PhotoKind.stoma
    @State private var adding = false
    @State private var selecting = false
    @State private var selected = Set<UUID>()
    @State private var detail: PhotoRoute?
    @State private var comparison: PhotoComparisonRoute?
    @State private var error: String?
    private var timeline: [PhotoEntry] { PhotoRules.timeline(kind: kind, photos: entries.map(\.snapshot)).compactMap { s in entries.first { $0.id == s.id } } }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                CareCard {
                    Label("Your visual journal", systemImage: "camera").font(.headline)
                    Text(PhotoContent.journalNote).font(.subheadline).foregroundStyle(Theme.muted)
                    if AppRuntime.isolatedDemo { Text("Seeded demo images are abstract illustrations. This temporary photo vault resets on each demo launch.").font(.caption).foregroundStyle(Theme.forest) }
                }
                Picker("Photo timeline", selection: $kind) { ForEach(PhotoKind.allCases) { Text($0.shortTitle).tag($0) } }.pickerStyle(.segmented).accessibilityIdentifier("photo-timeline-kind")
                HStack {
                    Text("\(kind.rawValue) photos").font(.headline); Spacer()
                    Button(selecting ? "Cancel selection" : "Compare") { selecting.toggle(); selected = []; error = nil }.frame(minHeight: 44).disabled(timeline.count < 2 && !selecting).accessibilityIdentifier("select-photos-to-compare")
                }
                if let message = PhotoJournalService.shared.message { Text(message).font(.caption).foregroundStyle(Theme.muted).accessibilityIdentifier("photo-journal-status") }
                if PhotoJournalService.shared.cleanupPending { Button("Retry cleanup") { PhotoJournalService.shared.reconcile(context: context) }.frame(minHeight: 44).accessibilityIdentifier("retry-photo-cleanup") }
                if let error { Text(error).font(.caption).foregroundStyle(Theme.apricot) }
                if timeline.isEmpty {
                    ContentUnavailableView("A picture of your progress", systemImage: "photo", description: Text("Add a dated photo and optional notes. Nothing is analyzed or sent automatically."))
                    Button("Add a photo") { adding = true }.buttonStyle(CareButtonStyle()).disabled(!PhotoJournalService.shared.available).accessibilityIdentifier("first-journal-photo")
                }
                ForEach(timeline) { entry in
                    Button { tapped(entry) } label: {
                        CareCard {
                            LocalJournalImage(entry: entry, edge: 600, allowsRetry: false).frame(maxWidth: .infinity).frame(height: 210).background(Theme.sage, in: RoundedRectangle(cornerRadius: 12))
                            HStack {
                                Text(entry.timestamp.formatted(date: .abbreviated, time: .shortened)).font(.subheadline.weight(.semibold))
                                Spacer()
                                if selecting { Image(systemName: selected.contains(entry.id) ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(Theme.forest) }
                            }
                            if !entry.notes.isEmpty { Text(entry.notes).font(.caption).foregroundStyle(Theme.muted).lineLimit(3) }
                            if entry.isSample { Text("Demo illustration · not a patient photo").font(.caption2).foregroundStyle(Theme.forest) }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("photo-row-\(entry.id.uuidString)").accessibilityLabel("\(entry.kind.rawValue) photo, \(entry.timestamp.formatted(date: .abbreviated, time: .shortened))\(selecting ? selected.contains(entry.id) ? ", selected" : ", not selected" : "")")
                }
                SourceLabel(source: PhotoContent.source)
                LocalOnlyFooter()
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(Theme.paper).navigationTitle("Stoma & skin")
            .toolbar { ToolbarItem(placement: .primaryAction) { Button { adding = true } label: { Image(systemName: "plus.circle.fill").font(.title2).frame(minWidth: 44, minHeight: 44) }.disabled(!PhotoJournalService.shared.available).accessibilityLabel("Add photo check-in").accessibilityIdentifier("add-journal-photo") } }
            .sheet(isPresented: $adding) { PhotoCaptureForm(profile: profile, kind: kind) { kind = $0 } }
            .sheet(item: $comparison) { PhotoComparisonView(ids: $0.ids, kind: $0.kind) }
            .navigationDestination(item: $detail) { PhotoDetailView(id: $0.id) }
            .safeAreaInset(edge: .bottom) {
                if selecting { Button("Compare \(selected.count) of 2 photos") { compare() }.buttonStyle(CareButtonStyle()).disabled(selected.count != 2).padding(16).background(.regularMaterial).accessibilityIdentifier("compare-selected-photos") }
            }
            .onChange(of: entries.map(\.snapshot)) { _, snapshots in selected.formIntersection(Set(PhotoRules.timeline(kind: kind, photos: snapshots).map(\.id))) }
            .onChange(of: kind) { _, _ in selected = []; selecting = false; error = nil }
            .task { PhotoJournalService.shared.reconcile(context: context) }
    }
    private func tapped(_ entry: PhotoEntry) {
        if selecting { do { selected = try PhotoRules.toggled(id: entry.id, selected: selected, kind: kind, photos: entries.map(\.snapshot)) } catch { self.error = error.localizedDescription } }
        else { detail = PhotoRoute(id: entry.id) }
    }
    private func compare() {
        do {
            let ordered = try PhotoRules.comparison(ids: selected, kind: kind, photos: entries.map(\.snapshot))
            comparison = PhotoComparisonRoute(ids: ordered.map(\.id), kind: kind)
        } catch { self.error = error.localizedDescription }
    }
}
struct LocalJournalImage: View {
    let entry: PhotoEntry
    var edge = 2048
    var allowsRetry = true
    @State private var image: UIImage?
    @State private var failed = false
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("\(entry.kind.rawValue) photo from \(entry.timestamp.formatted(date: .abbreviated, time: .omitted))") }
            else if failed { VStack(spacing: 8) { Image(systemName: "photo.badge.exclamationmark"); Text("Photo unavailable. Try again after unlocking.").font(.caption); if allowsRetry { Button("Retry photo") { load() }.font(.caption).frame(minHeight: 44) } }.foregroundStyle(Theme.muted) }
            else { ProgressView("Loading local photo") }
        }.task(id: entry.fileName) { load() }
    }
    @MainActor private func load() { do { image = try PhotoJournalService.shared.image(entry, edge: edge); failed = false } catch { failed = true } }
}
