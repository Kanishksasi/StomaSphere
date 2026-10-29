import SwiftUI
import PDFKit
import SwiftData
import UniformTypeIdentifiers
import LinkPresentation

struct ReportView: View {
    let profileID: UUID
    @Environment(\.modelContext) private var context
    @State private var options = ReportOptions(includeSamples: AppRuntime.isolatedDemo)
    @State private var document: ReportDocument?
    @State private var creating = false
    @State private var error: String?
    var body: some View {
        Form {
            Section {
                Text("A quick care-team overview").font(.headline)
                Text("One page of logged trends, concerns, appliance changes and current supplies.").font(.subheadline)
                Text(ReportContent.privacy).font(.caption).foregroundStyle(Theme.muted)
            }
            Section("Report period") {
                Picker("Days", selection: $options.days) { Text("7 days").tag(7); Text("14 days").tag(14) }.pickerStyle(.segmented).accessibilityIdentifier("report-days")
                DatePicker("Ending", selection: $options.ending, in: ...Date(), displayedComponents: .date).accessibilityIdentifier("report-ending")
            }
            Section("What to include") {
                Toggle("Photo thumbnails", isOn: $options.includePhotos).accessibilityIdentifier("report-photos")
                Toggle("Nickname", isOn: $options.includeNickname).accessibilityIdentifier("report-nickname")
                Toggle("Fictional samples", isOn: $options.includeSamples).accessibilityIdentifier("report-samples")
                Text("Photos show the first and latest of each type in the period. Sample data is labeled. Supply status is current when you generate the report.").font(.caption).foregroundStyle(Theme.muted)
            }
            Section {
                Button { create() } label: { HStack { Spacer(); if creating { ProgressView() } else { Text("Preview report").fontWeight(.semibold) }; Spacer() }.frame(minHeight: 44) }.disabled(creating).accessibilityIdentifier("preview-report")
                if let error { Text(error).font(.caption).foregroundStyle(.red).accessibilityIdentifier("report-error") }
                if let status = ReportService.shared.status { Text(status).font(.caption).foregroundStyle(Theme.muted).accessibilityIdentifier("report-status") }
                if ReportService.shared.cleanupPending { Button("Retry temporary-file cleanup") { ReportService.shared.cleanup() }.frame(minHeight: 44) }
            }
            Section { Text(ReportContent.disclaimer).font(.caption); SourceLabel(source: ReportContent.source) }
        }.scrollContentBackground(.hidden).background(Theme.paper).navigationTitle("Care report").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $document) { ReportPreviewView(document: $0) }
            .onAppear { ReportService.shared.cleanup() }
    }
    private func create() {
        creating = true; defer { creating = false }; error = nil
        do { document = try ReportService.shared.create(profileID: profileID, options: options, context: context) }
        catch { self.error = (error as? ReportError)?.localizedDescription ?? ReportError.invalidData.localizedDescription }
    }
}
struct ReportPreviewView: View {
    let document: ReportDocument
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var share: ReportFile?
    @State private var error: String?
    @State private var stale = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                Text("Local preview - 1 page. Nothing is sent until you choose a share activity.").font(.caption).foregroundStyle(Theme.muted).padding(.horizontal)
                ReportPDFPreview(data: document.data).accessibilityIdentifier("report-pdf-preview")
                if let error { Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal).accessibilityIdentifier("report-preview-error") }
            }.background(Theme.paper).navigationTitle("Report preview").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("close-report-preview") }
                    ToolbarItem(placement: .confirmationAction) { Button("Share", systemImage: "square.and.arrow.up") { prepareShare() }.disabled(stale).accessibilityIdentifier("share-report") }
                }
                .sheet(item: $share) { file in ReportActivitySheet(file: file) { completed, failed in ReportService.shared.finishShare(file, completed: completed, failed: failed); share = nil } }
        }.onDisappear { ReportService.shared.release(document) }
    }
    private func prepareShare() {
        do { share = try ReportService.shared.makeShare(document, context: context) }
        catch { stale = true; self.error = (error as? ReportError)?.localizedDescription ?? ReportError.stale.localizedDescription }
    }
}
struct ReportPDFPreview: UIViewRepresentable {
    let data: Data
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView(); view.autoScales = true; view.displayMode = .singlePage; view.displayDirection = .vertical
        view.backgroundColor = .secondarySystemBackground; view.document = PDFDocument(data: data); return view
    }
    func updateUIView(_ view: PDFView, context: Context) {}
}
private final class ReportActivityItem: NSObject, UIActivityItemSource {
    let file: ReportFile
    init(file: ReportFile) { self.file = file }
    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { file.url }
    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? { file.url }
    func activityViewController(_ activityViewController: UIActivityViewController, dataTypeIdentifierForActivityType activityType: UIActivity.ActivityType?) -> String { UTType.pdf.identifier }
    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? { let value = LPLinkMetadata(); value.title = "Care report"; return value }
}
struct ReportActivitySheet: UIViewControllerRepresentable {
    let file: ReportFile
    let onFinished: (Bool, Bool) -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [ReportActivityItem(file: file)], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, error in onFinished(completed, error != nil) }
        if let popover = controller.popoverPresentationController { popover.sourceView = controller.view; popover.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.midY, width: 1, height: 1) }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: UIActivityViewController, coordinator: ()) { controller.completionWithItemsHandler?(nil, false, nil, nil) }
}
