import SwiftUI
import SwiftData

struct PrivacyView: View {
    @Environment(\.modelContext) private var context
    @State private var confirm = false
    var body: some View {
        Form {
            Section("On this device") {
                Text("Care records and sanitized photos are stored locally. Cloud sync, caregiver accounts and automatic backups are not included. Anyone who can unlock this device may be able to open the notebook; the parent PIN protects reward controls only.")
                Text("The app never resets an unreadable store automatically. If the device is lost, the app is deleted, or storage fails, records cannot currently be restored. PDF reports and exported photos are copies, not a restorable notebook backup.")
            }
            Section("Sharing and network access") {
                Text("Report previews stay local until you choose a sharing destination. Nickname and tissue-photo thumbnails are optional. Output-photo attachments, notes, barcodes, AI results and credentials are excluded from PDF reports.")
                Text("Barcode lookup sends the barcode to Open Food Facts when requested. The service also receives network information such as your IP address. No care records or photos are sent with barcode lookups.")
                Text(ReleaseScope.aiDisclosure)
                if ReleaseScope.experimentalFeatures { Text("Developer builds include experimental Groq guidance with separate consent. Previously transmitted data cannot be recalled by deleting this notebook. Contact the recipient service about its stored copies.") }
            }
            Section("Delete this notebook") {
                Text("Removes local records, photos, temporary exports, saved AI configuration, consent and parent PIN; cancels this app’s notifications. Previously exported or sent copies remain with their recipients. Uninstalling alone may leave Keychain credentials behind.")
                Button("Delete all local data", role: .destructive) { confirm = true }.frame(minHeight: 44).accessibilityIdentifier("delete-notebook")
            }
        }.navigationTitle("Privacy & deletion")
            .confirmationDialog("Permanently delete this notebook?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Delete all local data", role: .destructive) { NotebookDeletion.shared.erase(context: context) }
                Button("Keep notebook", role: .cancel) {}
            } message: { Text("This cannot be undone. There is no restore backup. Copies you exported must be deleted separately.") }
    }
}
struct DeletionRecoveryView: View {
    @Environment(\.modelContext) private var context
    var body: some View {
        ContentUnavailableView {
            Label("Finish deleting local data", systemImage: "trash")
        } description: {
            Text(NotebookDeletion.shared.error ?? "A previous deletion was interrupted. Unlock this device and retry to finish removing local records, photos, temporary exports and credentials.")
        } actions: {
            Button("Retry deletion") { NotebookDeletion.shared.erase(context: context) }.disabled(NotebookDeletion.shared.busy).buttonStyle(.borderedProminent)
        }
    }
}
