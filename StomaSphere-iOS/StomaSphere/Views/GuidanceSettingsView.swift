import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct GuidanceSettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var consents: [AIConsent]
    @Query private var records: [GuidanceRecord]
    @State private var importing = false
    @State private var removing = false
    @State private var clearHistory = false
    @State private var status: String?
    private var service: GuidanceCoordinator { .shared }
    var body: some View {
        Form {
            Section("Your permissions") {
                Text("Offline examples never analyze a photo. Live Groq requests are optional and require consent for your approved setup.").font(.subheadline)
                Text(service.hasConsent(mode: .offline, context: context) ? "Offline example permission: allowed" : "Offline example permission: not allowed").font(.caption)
                Text(service.hasConsent(mode: .groq, context: context) ? "Groq test consent: allowed" : "Groq test consent: not allowed").font(.caption).accessibilityIdentifier("groq-consent-status")
                Button("Revoke all guidance consent", role: .destructive) { revoke() }.frame(minHeight: 44).accessibilityIdentifier("revoke-guidance-consent")
                Text("Revocation cancels pending requests and blocks future ones. It cannot recall data already sent. Local records are kept until you delete them.").font(.caption).foregroundStyle(Theme.muted)
            }
            Section("Optional Groq test configuration") {
                if AppRuntime.isolatedDemo { Text("Demo/test mode stays offline and does not load saved API credentials.").font(.caption) }
                else {
                    Text(service.configured ? "Local configuration installed · \(GuidanceContent.model)" : "No local configuration installed.").font(.caption)
                    Button("Import local JSON configuration") { importing = true }.frame(minHeight: 44).accessibilityIdentifier("import-guidance-configuration")
                    Button("Remove local configuration", role: .destructive) { removing = true }.disabled(!service.configured).frame(minHeight: 44)
                    Text("The key goes into device-only Keychain. It is never bundled, displayed, logged, or included in exports. Read the README for the ignored JSON template. Replacing configuration requires new consent.").font(.caption).foregroundStyle(Theme.muted)
                }
                Link("Groq data controls & retention", destination: URL(string: "https://console.groq.com/docs/your-data")!)
            }
            Section("Local guidance records") {
                Text("\(records.count) saved requests. No raw photos or raw server messages are stored in these records.").font(.caption)
                Button("Delete guidance history", role: .destructive) { clearHistory = true }.disabled(records.isEmpty).frame(minHeight: 44).accessibilityIdentifier("delete-guidance-history")
            }
            if let status { Section { Text(status).font(.caption).accessibilityIdentifier("guidance-settings-status") } }
            Section { Text(GuidanceContent.disclaimer).font(.caption); SourceLabel(source: GuidanceContent.source) }
        }.scrollContentBackground(.hidden).background(Theme.paper).navigationTitle("AI guidance & privacy").navigationBarTitleDisplayMode(.inline)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in importFile(result) }
            .alert("Remove local configuration?", isPresented: $removing) { Button("Keep", role: .cancel) {}; Button("Remove", role: .destructive) { revoke(remove: true) } } message: { Text("This also revokes consent. Your local photos are kept.") }
            .alert("Delete guidance history?", isPresented: $clearHistory) { Button("Keep", role: .cancel) {}; Button("Delete", role: .destructive) { do { try service.clearHistory(context: context); status = service.status } catch { status = error.localizedDescription } } } message: { Text("Photos and other tracking entries are kept.") }
    }
    private func revoke(remove: Bool = false) { do { try service.revoke(context: context, removeConfiguration: remove); status = service.status } catch { status = error.localizedDescription } }
    private func importFile(_ result: Result<URL, Error>) {
        do {
            let url = try result.get(); guard url.startAccessingSecurityScopedResource() else { throw GuidanceServiceError.configuration }
            defer { url.stopAccessingSecurityScopedResource() }
            guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 8193) <= 8192 else { throw GuidanceServiceError.configuration }
            try service.importConfiguration(Data(contentsOf: url), context: context); status = service.status
        } catch let error as GuidanceServiceError { status = error.localizedDescription }
        catch { status = GuidanceServiceError.configuration.localizedDescription }
    }
}
