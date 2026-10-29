import SwiftUI
import SwiftData
import LinkPresentation
import UniformTypeIdentifiers

struct PhotoDetailView: View {
    let id: UUID
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var entries: [PhotoEntry]
    @State private var editing = false
    @State private var deleting = false
    @State private var share: PhotoExport?
    @State private var error: String?
    private var entry: PhotoEntry? { entries.first { $0.id == id && !$0.pendingDeletion } }
    var body: some View {
        Group {
            if let entry {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        LocalJournalImage(entry: entry).frame(maxWidth: .infinity).frame(minHeight: 260, maxHeight: 480).background(Theme.sage, in: RoundedRectangle(cornerRadius: 17))
                        Text(entry.kind.rawValue).font(.system(.title2, design: .rounded, weight: .bold))
                        Text(entry.timestamp.formatted(date: .long, time: .shortened)).font(.subheadline).foregroundStyle(Theme.muted)
                        if !entry.notes.isEmpty { Text(entry.notes).font(.body).accessibilityIdentifier("photo-detail-notes") }
                        if entry.isSample { Text("Demo illustration. Not a patient photo.").font(.caption).foregroundStyle(Theme.forest) }
                        Text(PhotoContent.journalNote).font(.caption).foregroundStyle(Theme.muted)
                        if ReleaseScope.experimentalFeatures { NavigationLink { GuidanceView(photoID: entry.id) } label: { Label("Get guidance", systemImage: "text.bubble") }.buttonStyle(CareButtonStyle()).accessibilityIdentifier("get-photo-guidance") }
                        Button { prepareShare(entry) } label: { Label("Save or share photo", systemImage: "square.and.arrow.up") }.buttonStyle(CareButtonStyle()).accessibilityIdentifier("share-journal-photo")
                        Text(PhotoContent.shareNote).font(.caption).foregroundStyle(Theme.muted)
                        Button("Edit date, type & notes") { editing = true }.frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("edit-journal-photo")
                        Button("Delete photo", role: .destructive) { deleting = true }.frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("delete-journal-photo")
                        if let error { Text(error).font(.caption).foregroundStyle(.red).accessibilityIdentifier("photo-detail-error") }
                    }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
                }.background(Theme.paper)
                    .sheet(isPresented: $editing) { PhotoMetadataForm(entry: entry) }
                    .alert("Delete this photo?", isPresented: $deleting) {
                        Button("Keep photo", role: .cancel) {}
                        Button("Delete photo", role: .destructive) { remove(entry) }
                    } message: { Text("This removes the local photo, journal entry and its guidance records. Copies you previously saved or shared are separate.") }
            } else { ContentUnavailableView("Photo no longer in this journal", systemImage: "photo", description: Text("The entry may have been removed.")) }
        }.navigationTitle("Your photo").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $share, onDismiss: { closeShare() }) { export in
                PhotoActivitySheet(export: export) { completed, failed in
                    PhotoJournalService.shared.finishExport(export, completed: completed, failed: failed); share = nil
                }
            }
    }
    @MainActor private func prepareShare(_ entry: PhotoEntry) {
        do { share = try PhotoJournalService.shared.makeExport(entry) }
        catch { self.error = error.localizedDescription }
    }
    private func closeShare() {
        // The representable also cleans up on dismissal; cleanup is idempotent.
        if let share { PhotoJournalService.shared.finishExport(share); self.share = nil }
    }
    private func remove(_ entry: PhotoEntry) {
        do { try PhotoJournalService.shared.delete(entry, context: context); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
struct PhotoComparisonView: View {
    let ids: [UUID]
    let kind: PhotoKind
    @Query private var photos: [PhotoEntry]
    private var entries: [PhotoEntry] {
        guard let ordered = try? PhotoRules.comparison(ids: Set(ids), kind: kind, photos: photos.map(\.snapshot)) else { return [] }
        return ordered.compactMap { snapshot in photos.first { $0.id == snapshot.id } }
    }
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(PhotoContent.comparisonNote).font(.subheadline).foregroundStyle(Theme.muted)
                    if entries.count != 2 { ContentUnavailableView("Choose two photos again", systemImage: "photo.on.rectangle", description: Text("A selected photo was removed or moved to another timeline. Return to the journal to choose a new pair.")) }
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(entries) { entry in
                            NavigationLink { PhotoDetailView(id: entry.id) } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    LocalJournalImage(entry: entry, edge: 1000, allowsRetry: false).frame(maxWidth: .infinity).frame(height: 260).background(Theme.sage, in: RoundedRectangle(cornerRadius: 12))
                                    Text(entry.timestamp.formatted(date: .abbreviated, time: .shortened)).font(.caption.weight(.semibold))
                                    if !entry.notes.isEmpty { Text(entry.notes).font(.caption).foregroundStyle(Theme.muted).lineLimit(4) }
                                    Text("Open full photo").font(.caption).foregroundStyle(Theme.forest)
                                }.frame(maxWidth: .infinity, alignment: .topLeading)
                            }.buttonStyle(.plain).accessibilityIdentifier("comparison-photo-\(entry.id.uuidString)")
                        }
                    }
                    SourceLabel(source: PhotoContent.source)
                }.padding(20)
            }.background(Theme.paper).navigationTitle("Compare photos").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
private final class PhotoActivityItem: NSObject, UIActivityItemSource {
    let export: PhotoExport
    let image: UIImage
    init(export: PhotoExport, image: UIImage) { self.export = export; self.image = image }
    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { image }
    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { activityType == .saveToCameraRoll ? image : export.url }
    func activityViewController(_ activityViewController: UIActivityViewController, dataTypeIdentifierForActivityType activityType: UIActivity.ActivityType?) -> String { UTType.jpeg.identifier }
    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata(); metadata.title = "Photo"; metadata.imageProvider = NSItemProvider(object: image); return metadata
    }
}
struct PhotoActivitySheet: UIViewControllerRepresentable {
    let export: PhotoExport
    let onFinished: (Bool, Bool) -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let image = (try? Data(contentsOf: export.url)).flatMap(UIImage.init(data:)) ?? UIImage()
        let controller = UIActivityViewController(activityItems: [PhotoActivityItem(export: export, image: image)], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, error in onFinished(completed, error != nil) }
        if let popover = controller.popoverPresentationController { popover.sourceView = controller.view; popover.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.midY, width: 1, height: 1) }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: UIActivityViewController, coordinator: ()) {
        // SwiftUI can dismiss the sheet without invoking an activity completion handler.
        controller.completionWithItemsHandler?(nil, false, nil, nil)
    }
}
